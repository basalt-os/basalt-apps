# Basalt OS desktop apps. One source package; each app is its own binary
# package with its -selinux subpackage, on the shared app family module
# (basalt-apps-selinux).
%global debug_package %{nil}
%global selinuxtype targeted

Name:           basalt-apps
Version:        %{basalt_version}
Release:        1%{?dist}
Summary:        Basalt OS desktop apps
License:        Apache-2.0
URL:            https://github.com/basalt-os/basalt-apps
Source0:        basalt-apps-%{version}.tar.gz

BuildRequires:  cmake >= 3.21
BuildRequires:  gcc-c++
BuildRequires:  make
BuildRequires:  golang >= 1.25
BuildRequires:  qt6-qtbase-devel >= 6.8
BuildRequires:  qt6-qtdeclarative-devel
BuildRequires:  qt6-qttools-devel
BuildRequires:  qt6-linguist
BuildRequires:  desktop-file-utils
BuildRequires:  libappstream-glib
BuildRequires:  appstream
BuildRequires:  systemd-rpm-macros
BuildRequires:  selinux-policy-devel
BuildRequires:  bzip2
# Interface files of the shell and ledger modules the app policy uses.
BuildRequires:  basalt-shell-selinux
BuildRequires:  basalt-ledger-selinux

%description
Desktop apps of Basalt OS for its own tools, in Qt 6 QML with the shell's
design tokens.

%package selinux
Summary:        SELinux base module of the Basalt desktop apps
BuildArch:      noarch
Requires:       selinux-policy-%{selinuxtype}
Requires(post): selinux-policy-%{selinuxtype}
%{?selinux_requires}

%description selinux
The basalt_app_base module: the attribute every Basalt desktop app domain
carries, the baseline of a confined graphical client (Wayland, GPU,
session bus, fonts) and the rules no app domain may ever be given (no
network, no credentials, no writes to the person's files, no privilege).

%package -n basalt-security-activity
Summary:        Security and Activity: how this computer is protected, and what agents did
Requires:       basalt-ledger
Requires:       qt6-qtdeclarative
Requires:       qt6-qtsvg
Requires:       qt6-qtwayland
# Filtered D-Bus for the confined app (desktop settings, accessibility).
Requires:       xdg-dbus-proxy
Requires:       /usr/bin/busctl
Requires:       (basalt-security-activity-selinux = %{version}-%{release} if selinux-policy-%{selinuxtype})
Recommends:     basalt-shell
Recommends:     basalt-snapshots
%{?systemd_requires}

%description -n basalt-security-activity
A desktop app that shows the security state of a Basalt OS computer in
plain language (SELinux, Secure Boot and its keys, the security chip and
disk unlock, disk encryption, updates, the latest AI audit suite run,
snapshots), each with what it means and what to do, and the activity
record of basalt-ledger: what AI agents, the assistant, administrators
and the system did, with filters, search, an integrity check and signed
exports. It reads only; anything that would change the system is
proposed to the Basalt shell, which asks the person to confirm.
Includes basalt-security-status, the read-only system service that
reports what only root can read (the LUKS header, the snapshot list).

%package -n basalt-security-activity-selinux
Summary:        SELinux policy for Security and Activity
BuildArch:      noarch
Requires:       selinux-policy-%{selinuxtype}
Requires(post): selinux-policy-%{selinuxtype}
Requires:       %{name}-selinux = %{version}-%{release}
Requires(post): %{name}-selinux = %{version}-%{release}
Requires:       basalt-shell-selinux
Requires(post): basalt-shell-selinux
Requires:       basalt-ledger-selinux
Requires(post): basalt-ledger-selinux
%{?selinux_requires}

%description -n basalt-security-activity-selinux
SELinux module basalt_security_activity: the app's domain
basalt_app_secact_t (a Basalt app domain: no network, reads through the
ledger, status and shell sockets, writes only ~/basalt-exports) and the
status service's domain basalt_secstatus_t (read only, no network).

%prep
%autosetup

%build
export GOFLAGS="-trimpath -mod=readonly -buildmode=pie" GOTOOLCHAIN=local GOPROXY=off
%cmake -DCMAKE_BUILD_TYPE=RelWithDebInfo
%cmake_build
make helpers VERSION=%{version} GOFLAGS="$GOFLAGS" CGO_ENABLED=1 GOLDFLAGS="-linkmode=external"
make selinux

%install
%cmake_install
install -Dm755 build/bin/basalt-security-status %{buildroot}%{_libexecdir}/basalt-apps/basalt-security-status
for f in basalt-security-status.service basalt-security-status-updates.service basalt-security-status-updates.timer; do
    install -Dpm 0644 apps/security-activity/data/systemd/$f %{buildroot}%{_unitdir}/$f
done
install -Dpm 0644 apps/security-activity/data/systemd/80-basalt-security-status.preset %{buildroot}%{_presetdir}/80-basalt-security-status.preset
install -Dpm 0644 apps/security-activity/data/systemd/50-basalt-security-status.conf %{buildroot}%{_unitdir}/basalt-updates-check.service.d/50-basalt-security-status.conf
install -d -m 0755 %{buildroot}%{_sharedstatedir}/basalt-security-status
for m in basalt_app_base basalt_security_activity; do
    bzip2 -9 -c build/selinux/$m.pp >$m.pp.bz2
    install -Dpm 0644 $m.pp.bz2 %{buildroot}%{_datadir}/selinux/packages/%{selinuxtype}/$m.pp.bz2
done
install -Dpm 0644 shared/selinux/basalt_app_base.if %{buildroot}%{_datadir}/selinux/devel/include/distributed/basalt_app_base.if
install -Dpm 0644 apps/security-activity/selinux/basalt_security_activity.if %{buildroot}%{_datadir}/selinux/devel/include/distributed/basalt_security_activity.if

%check
export GOFLAGS="-mod=readonly" GOTOOLCHAIN=local GOPROXY=off
(cd apps/security-activity/helper && go test ./...)
desktop-file-validate %{buildroot}%{_datadir}/applications/org.basalt_os.SecurityActivity.desktop
appstream-util validate-relax --nonet %{buildroot}%{_metainfodir}/org.basalt_os.SecurityActivity.metainfo.xml
appstreamcli validate --no-net %{buildroot}%{_metainfodir}/org.basalt_os.SecurityActivity.metainfo.xml

%post -n basalt-security-activity
%systemd_post basalt-security-status.service basalt-security-status-updates.timer

%preun -n basalt-security-activity
%systemd_preun basalt-security-status.service basalt-security-status-updates.timer basalt-security-status-updates.service

%postun -n basalt-security-activity
%systemd_postun_with_restart basalt-security-status.service

%pre selinux
%selinux_relabel_pre -s %{selinuxtype}

%post selinux
%selinux_modules_install -s %{selinuxtype} %{_datadir}/selinux/packages/%{selinuxtype}/basalt_app_base.pp.bz2

%postun selinux
if [ $1 -eq 0 ]; then
    %selinux_modules_uninstall -s %{selinuxtype} basalt_app_base
fi

%posttrans selinux
%selinux_relabel_post -s %{selinuxtype}

%pre -n basalt-security-activity-selinux
%selinux_relabel_pre -s %{selinuxtype}

%post -n basalt-security-activity-selinux
%selinux_modules_install -s %{selinuxtype} %{_datadir}/selinux/packages/%{selinuxtype}/basalt_security_activity.pp.bz2

%postun -n basalt-security-activity-selinux
if [ $1 -eq 0 ]; then
    %selinux_modules_uninstall -s %{selinuxtype} basalt_security_activity
fi

%posttrans -n basalt-security-activity-selinux
%selinux_relabel_post -s %{selinuxtype}

%files selinux
%license LICENSE NOTICE
%{_datadir}/selinux/packages/%{selinuxtype}/basalt_app_base.pp.bz2
%{_datadir}/selinux/devel/include/distributed/basalt_app_base.if

%files -n basalt-security-activity
%license LICENSE NOTICE
%doc README.md docs/security-activity.md
%{_bindir}/basalt-security-activity
%dir %{_libexecdir}/basalt-apps
%{_libexecdir}/basalt-apps/basalt-app-launch
%{_libexecdir}/basalt-apps/basalt-security-activity
%{_libexecdir}/basalt-apps/basalt-security-status
%{_unitdir}/basalt-security-status.service
%{_unitdir}/basalt-security-status-updates.service
%{_unitdir}/basalt-security-status-updates.timer
%dir %{_unitdir}/basalt-updates-check.service.d
%{_unitdir}/basalt-updates-check.service.d/50-basalt-security-status.conf
%{_presetdir}/80-basalt-security-status.preset
%dir %{_sharedstatedir}/basalt-security-status
%{_datadir}/applications/org.basalt_os.SecurityActivity.desktop
%{_datadir}/icons/hicolor/scalable/apps/org.basalt_os.SecurityActivity.svg
%{_metainfodir}/org.basalt_os.SecurityActivity.metainfo.xml

%files -n basalt-security-activity-selinux
%{_datadir}/selinux/packages/%{selinuxtype}/basalt_security_activity.pp.bz2
%{_datadir}/selinux/devel/include/distributed/basalt_security_activity.if

%changelog
* Thu Dec 31 2026 Basalt OS developers - 0.2.5-1
- Security and Activity counts waiting updates the way the system
  assistant and Settings, Updates do: newer versions of installed
  packages only. The "Obsoleting packages" block of dnf check-upgrade
  (openh264 from Fedora's Cisco repository replacing the installed
  noopenh264 placeholder on a new desktop installation) is no longer
  counted, so an up to date system no longer shows "2 updates waiting".
- With no package metadata downloaded yet, the Updates card says the
  updates are not known yet, without "the last check failed" or a "last
  checked" time (nothing was checked).
- SELinux: the app domains no longer log a denial when Mesa's software
  renderer tries /dev/udmabuf (dontaudit; the renderer then uses shared
  memory buffers, which work). basalt_security_activity 0.1.4.
- Icons are passed to the image as percent-encoded SVG data instead of
  Qt.btoa, which is deprecated and logged a warning for every icon.

* Wed Dec 30 2026 Basalt OS developers - 0.2.4-1
- basalt-security-status-updates.service no longer fails on a new
  installation before any package metadata was downloaded (its timer
  runs before dnf-makecache's first run): a condition finds no metadata
  in dnf's cache, writes "Not known yet" to the error file next to an
  empty list and skips the run, so the Updates card says the updates are
  not known yet and nothing reports a failed unit. dnf still runs
  straight from the unit, in its own domain; any other error of dnf
  still fails the unit.

* Wed Dec 30 2026 Basalt OS developers - 0.2.3-1
- Security and Activity: the Updates card follows the system assistant's
  last check for updates, repository by repository, and says "Basalt OS
  is up to date" only when every repository was checked in the last 48
  hours. Other outcomes use the words of Settings, Updates (checking now,
  the last check did not finish, not fully checked, could not be fully
  checked, not checked for N days, not checked yet). Basalt's and
  Fedora's repositories that could not be checked are named; other
  sources are counted. Without the assistant's check the card says what
  the package list says, dated by the package metadata it was made from.
  English and Brazilian Portuguese.
- SELinux: the security status service may search
  /var/lib/basalt-assistant-published and read the check outcome the
  assistant publishes there (basalt_assistant_published_t, optional
  policy), and nothing of the assistant's own state (module
  basalt_security_activity 0.1.3).

* Fri Dec 04 2026 Basalt OS developers - 0.2.2-2
- Security and Activity: fuller AppStream metadata (Portuguese
  description, the pre-release notice, bug tracker and source links,
  screenshots), validated with appstreamcli too.
- SELinux: the security status service may read its cgroup's CPU limit
  (cpu.max), which the Go runtime reads at start to size GOMAXPROCS;
  every start logged a denial (module basalt_security_activity 0.1.2).

* Thu Oct 08 2026 Basalt OS developers - 0.2.2-1
- Security and Activity: the Updates card shows the last successful
  metadata refresh. It read the time of repomd.xml only, which libdnf5
  leaves untouched when a refresh finds the repository unchanged (it
  touches the cached primary file instead), so the time stayed at the
  last change of the repository after dnf makecache --refresh.

* Thu Oct 08 2026 Basalt OS developers - 0.2.1-1
- Security and Activity: every action button works again (Ask the
  assistant, I accept this risk, Run audit, Check now, Review again).
  In 0.2.0 each button's maximum width was bound to its own layout's
  width, which locked both at 0 px: the label drew, but no click or key
  reached the button. make test now checks the QML for such loops.
- The status service may list dnf's repository cache directories
  (rpm_var_cache_t) to find the newest metadata; it was denied and
  reported itself as an SELinux note.

* Thu Oct 08 2026 Basalt OS developers - 0.2.0-1
- Security and Activity acts through the assistant and the approval gate:
  Run audit (installs the AI audit suite when missing), Check now for
  updates, Ask the assistant opening the command bar with the question
  (no confirmation, no "Then type"), on each card and in its explanation.
- I accept this risk and Review again: an accepted warning has its own
  state and color, with the date and who, and is not counted.
- Snapshots in plain words, a change's pre and post snapshots as one entry.
- The updates list refreshes right after a check for updates.
- SELinux: the tty check on the journal stream is no longer logged as a
  denial (dontaudit).

* Mon Oct 05 2026 Basalt OS developers - 0.1.0-1
- Security and Activity, the first Basalt desktop app: the security
  overview in plain language and the activity record timeline with
  filters, search, integrity check and signed exports; English and
  Brazilian Portuguese.
