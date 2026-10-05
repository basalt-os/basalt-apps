# Contributing to the Basalt desktop apps

Thank you for helping. This repository holds the desktop apps of
[Basalt OS](https://basalt-os.org); the shell is in
[basalt-os/basalt-shell](https://github.com/basalt-os/basalt-shell) and the
distribution (packages, installer, assistant, ledger, agent confinement)
in [basalt-os/basalt-os](https://github.com/basalt-os/basalt-os).

Security problems: do not open an issue, follow [SECURITY.md](SECURITY.md).

## Before you start

- Bugs, translations and small fixes: open a pull request directly, or an
  issue first if you are not sure it is a bug.
- A new app, a new helper, a new dependency, or a change to what an app may
  read, write or ask the shell to do (its SELinux module, the D-Bus filters
  of basalt-app-launch): open an issue first to agree on the design. The
  rules in [docs/design.md](docs/design.md) come first: apps read through
  the services' local APIs, run confined without network, and never change
  the system themselves.
- Looks: colors, sizes, radii and durations come from the shell's tokens
  (`shared/ui/Theme.qml`); QML does not hard-code them.
- Text: every string a person reads goes through `qsTr` (QML) or
  `QCoreApplication::translate` (C++), with `%n` for counts and `%1`
  placeholders instead of joined sentences; add a translator comment
  (`//:`) when the meaning is not obvious. Machine-readable output stays in
  English.

## Development setup

See "Build" in [README.md](README.md). `make test` runs the Go tests and
qmllint; `make i18n` refreshes the catalogs after a string changes (then
translate the new entries in `*_pt_BR.ts`, or leave them for a
translator). The `scripts/` directory builds the RPMs in a container.

## Pull requests

- Keep them focused; one topic per pull request.
- `make test` passes and `gofmt -l .` prints nothing. Add or update tests
  with the change.
- A change that a person sees comes with a screenshot in the pull request,
  in light and dark mode when colors change.
- Code comments, documentation and commit messages in English.
- Do not commit secrets, real host names or addresses, not even in tests:
  use documentation addresses (192.0.2.0/24, `example.com`).
- Commit messages: a short summary line, then what changed and why.

By submitting a contribution you agree that it is licensed under the
Apache License, Version 2.0, this repository's license (see [LICENSE](LICENSE)
and [NOTICE](NOTICE)), as section 5 of that license provides.

## Code of conduct

Be respectful and constructive. The OpenBasalt code of conduct
([CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)) applies to this repository.
