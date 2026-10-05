# Security policy

The Basalt desktop apps show people how their computer is protected and
what the AI agents on it did. They run confined: no network, read only,
and every change they offer goes through the Basalt shell's confirmation.
A way for an app to change the system without that confirmation, to reach
the network or the person's files, to write to the activity record, or to
show a false security state is a security problem. Please report it
privately and give us time to fix it before it is disclosed.

## Reporting a vulnerability

Use GitHub's private vulnerability reporting for this repository:
<https://github.com/basalt-os/basalt-apps/security/advisories/new>
(the "Report a vulnerability" button under the Security tab). If you cannot
use GitHub, write to security@basalt-os.org.

Do not open a public issue, pull request or discussion for a security
problem. If the problem is in another part of Basalt OS (the shell,
basalt-ledger, basalt-agent, the assistant), report it in
[basalt-os/basalt-os](https://github.com/basalt-os/basalt-os) or
[basalt-os/basalt-shell](https://github.com/basalt-os/basalt-shell), or
here if you are not sure: we move reports between repositories.

Please include what you can of:

- the app and its version (the package version), and the distribution;
- whether the SELinux modules (`basalt_app_base` and the app's module)
  were installed and enforcing;
- steps to reproduce, and what an attacker gains (who the attacker is: an
  agent, another process of the same user, a local user, content shown by
  the app);
- whether you want to be credited, and how.

We aim to acknowledge a report within 7 days and to agree on a disclosure
date with you, normally within 90 days of the report or when a fix is
released, whichever comes first. Fixes are published as a new release with
a GitHub security advisory (and a CVE when it applies).

## Supported versions

The apps are pre-release. Until 1.0, only the latest release receives
security fixes.

## Scope

In scope: the apps' C++ and QML code, the shared Basalt.Ui module, the Go
helpers (basalt-security-status), basalt-app-launch, the SELinux modules,
the systemd units and the packaging in this repository.

Out of scope, report upstream: Qt, xdg-dbus-proxy, the compositor and the
services the apps read from (report those in their own repositories, as
above). Known limits documented in [docs/design.md](docs/design.md) are
not vulnerabilities by themselves, but a way to cross a boundary that
document says holds is.

## Verifying releases

Packages in the Basalt OS repositories (<https://obpkg.org>) are signed
with the OpenBasalt release key, published at
<https://obpkg.org/keys/openbasalt-release-key.asc>. Check its fingerprint
before trusting it:

- primary key `3601 7348 42BD 4E48 2D19  DE4A E4EE D5EC A395 B302`
- packages signing subkey `3024 61D2 6520 E077 D07F  FCA9 AA27 C62C 36CC FC4B`
