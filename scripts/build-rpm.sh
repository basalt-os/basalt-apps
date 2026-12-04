#!/bin/bash
# Build the basalt-apps RPMs (source and binary) in a Fedora container from
# the current commit (git archive: committed files only).
#
#   scripts/build-rpm.sh [OUT_DIR] [FEDORA_RELEASE]     default build/rpms, 44
#
# IMAGE=NAME uses another Fedora-based image (one with the build
# dependencies already installed builds faster).
#
# The SELinux modules build against the interface files of basalt_shell
# (basalt-shell-selinux) and basalt_ledger (basalt-ledger-selinux). They are
# taken from checkouts next to this repository (basalt-shell, and
# basalt-os or basalt-os-image for the ledger), or from BASALT_SHELL_IF and
# BASALT_LEDGER_IF, and installed where those packages put them; the build
# then runs with --nodeps for those two build dependencies only.
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-build/rpms}
rel=${2:-44}
podman=${PODMAN:-podman}
image=${IMAGE:-registry.fedoraproject.org/fedora:$rel}

find_if() {
  local name=$1 env=$2; shift 2
  if [[ -n "${!env:-}" ]]; then echo "${!env}"; return; fi
  for p in "$@"; do [[ -f "$p" ]] && { echo "$p"; return; }; done
  echo "$name not found; set $env" >&2; exit 1
}
shell_if=$(find_if basalt_shell.if BASALT_SHELL_IF ../basalt-shell/selinux/basalt_shell.if)
ledger_if=$(find_if basalt_ledger.if BASALT_LEDGER_IF ../basalt-os/packages/basalt-ledger/selinux/basalt_ledger.if \
  ../basalt-os-image/packages/basalt-ledger/selinux/basalt_ledger.if)

ver=$(tr -d '[:space:]' <VERSION)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/SOURCES" "$work/SPECS" "$out"
git archive --format=tar.gz --prefix="basalt-apps-$ver/" -o "$work/SOURCES/basalt-apps-$ver.tar.gz" HEAD
git show HEAD:packaging/basalt-apps.spec >"$work/SPECS/basalt-apps.spec"
cp "$shell_if" "$ledger_if" "$work/"

$podman run --rm --network host -v "$work:/rpmbuild:Z" -e VER="$ver" "$image" bash -euc '
  dnf -q -y install rpm-build systemd-rpm-macros cmake gcc-c++ make golang qt6-qtbase-devel qt6-qtdeclarative-devel \
    qt6-qttools-devel qt6-linguist desktop-file-utils libappstream-glib appstream selinux-policy-devel bzip2 >/dev/null 2>&1 ||
    { echo "dnf install failed" >&2; exit 1; }
  # Stand in for the basalt-shell-selinux and basalt-ledger-selinux build
  # dependencies (the same files those packages install).
  install -Dpm 0644 /rpmbuild/basalt_shell.if /usr/share/selinux/devel/include/distributed/basalt_shell.if
  install -Dpm 0644 /rpmbuild/basalt_ledger.if /usr/share/selinux/devel/include/distributed/basalt_ledger.if
  rpmbuild --define "_topdir /rpmbuild" --define "basalt_version $VER" --nodeps -ba /rpmbuild/SPECS/basalt-apps.spec \
    >/rpmbuild/build.log 2>&1 || { tail -80 /rpmbuild/build.log; exit 1; }
'
find "$work/RPMS" "$work/SRPMS" -name "*.rpm" -exec cp {} "$out/" \;
find "$out" -name "*.rpm" -printf "%P  %s bytes\n" | sort
