# basalt-apps: Qt 6 QML apps (CMake), Go helpers, SELinux modules.
#
#   make build        the apps (build/qt) and the helpers (build/bin)
#   make test         Go tests, qmllint on the QML modules
#   make i18n         refresh the translation catalogs (lupdate)
#   make selinux      the SELinux modules (needs selinux-policy-devel and
#                     the interface files of basalt_shell and basalt_ledger)
#   make install      DESTDIR= PREFIX=/usr
#   make rpm          the RPMs, in a Fedora container (scripts/build-rpm.sh)
PREFIX ?= /usr
LIBEXECDIR ?= $(PREFIX)/libexec
UNITDIR ?= $(PREFIX)/lib/systemd/system
PRESETDIR ?= $(PREFIX)/lib/systemd/system-preset
DESTDIR ?=
VERSION := $(shell cat VERSION)
GO ?= go
GOFLAGS ?= -trimpath
# Static by default; the RPM build links dynamically (PIE, like the other
# Basalt OS Go packages). User lookups stay in Go either way (osusergo):
# the status service reads /etc/passwd and /etc/group, nothing else.
CGO_ENABLED ?= 0
GOLDFLAGS ?=
BUILD := build
CMAKE ?= cmake
QMLLINT ?= $(shell command -v qmllint-qt6 || echo /usr/lib64/qt6/bin/qmllint)
# Interface files of the modules the app policy builds against, when
# their -selinux packages are not installed (see scripts/build-selinux.sh).
SELINUX_EXTRA_IF ?=

HELPER := apps/security-activity/helper
SA := apps/security-activity

.PHONY: all build qt helpers test go-test qmllint layout-check i18n selinux install rpm clean help

all: build

help:
	@sed -n 2,10p Makefile

build: qt helpers

qt:
	$(CMAKE) -S . -B $(BUILD)/qt -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX=$(PREFIX)
	$(CMAKE) --build $(BUILD)/qt

helpers:
	mkdir -p $(BUILD)/bin
	cd $(HELPER) && CGO_ENABLED=$(CGO_ENABLED) $(GO) build $(GOFLAGS) -tags osusergo,netgo -ldflags "$(GOLDFLAGS) -X main.version=$(VERSION)" \
		-o $(abspath $(BUILD))/bin/basalt-security-status ./cmd/basalt-security-status

test: go-test qmllint layout-check

go-test:
	cd $(HELPER) && $(GO) vet ./... && $(GO) test ./...
	@test -z "$$(gofmt -l $(HELPER))" || { gofmt -l $(HELPER); echo "gofmt: files above need formatting"; exit 1; }

# Lint the module copies in the build tree (they carry the qmldir files).
qmllint: qt
	cd $(BUILD)/qt/qml && $(QMLLINT) --max-warnings 0 -I . Basalt/Ui/*.qml BasaltSecurityActivity/qml/*.qml

# A layout's maximum size comes from its children: a child bound to the
# layout's own size locks both at 0 (no clicks). See the script.
layout-check:
	python3 scripts/check-layout-loops.py apps/*/qml/*.qml shared/ui/*.qml

i18n:
	$(CMAKE) -S . -B $(BUILD)/qt
	$(CMAKE) --build $(BUILD)/qt --target update_translations

selinux:
	rm -rf $(BUILD)/selinux && mkdir -p $(BUILD)/selinux
	cp shared/selinux/* $(SA)/selinux/* $(BUILD)/selinux/
	$(if $(SELINUX_EXTRA_IF),cp $(SELINUX_EXTRA_IF) $(BUILD)/selinux/)
	$(MAKE) -C $(BUILD)/selinux -f /usr/share/selinux/devel/Makefile basalt_app_base.pp basalt_security_activity.pp

install:
	DESTDIR=$(DESTDIR) $(CMAKE) --install $(BUILD)/qt
	install -Dm755 $(BUILD)/bin/basalt-security-status $(DESTDIR)$(LIBEXECDIR)/basalt-apps/basalt-security-status
	install -Dm644 $(SA)/data/systemd/basalt-security-status.service $(DESTDIR)$(UNITDIR)/basalt-security-status.service
	install -Dm644 $(SA)/data/systemd/basalt-security-status-updates.service $(DESTDIR)$(UNITDIR)/basalt-security-status-updates.service
	install -Dm644 $(SA)/data/systemd/basalt-security-status-updates.timer $(DESTDIR)$(UNITDIR)/basalt-security-status-updates.timer
	install -Dm644 $(SA)/data/systemd/80-basalt-security-status.preset $(DESTDIR)$(PRESETDIR)/80-basalt-security-status.preset
	install -Dm644 $(SA)/data/systemd/50-basalt-security-status.conf $(DESTDIR)$(UNITDIR)/basalt-updates-check.service.d/50-basalt-security-status.conf

rpm:
	scripts/build-rpm.sh

clean:
	rm -rf $(BUILD)
