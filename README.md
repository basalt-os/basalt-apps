# basalt-apps

> Pre-release (0.1.0). Part of [Basalt OS](https://basalt-os.org), a Linux
> distribution built as a Fedora remix; not affiliated with or endorsed by
> the Fedora Project or Red Hat.

Desktop apps for the tools of Basalt OS, so that nobody needs a terminal
to see how their computer is protected or what the AI agents on it did.
Every app:

- shares the design tokens of the [Basalt shell](https://github.com/basalt-os/basalt-shell)
  (theme, light and dark mode, sizes, motion), read live from the shell;
- is translatable from day one: every string goes through a catalog, with
  plural forms; English is the reference language and Brazilian Portuguese
  the first translation;
- reads its data from the existing Basalt services through their local
  APIs, without repeating their logic;
- runs confined in its own SELinux domain, with no network;
- never changes the system itself: an action it offers is proposed to the
  shell, which asks the person to confirm on its confirmation sheet.

![Security and Activity: the security overview](media/security-activity/overview-dark.webp)

| | |
|---|---|
| ![The activity record, agents only, a record beside the list](media/security-activity/activity-light.webp) | ![What a security item means, in Brazilian Portuguese](media/security-activity/detail-pt-dark.webp) |
| The activity record: what agents did, with the record beside the list | "What does this mean?", here in Brazilian Portuguese |
| ![A signed export, checked](media/security-activity/export-signed.webp) | ![The shell asks the person to confirm what the app proposed](media/security-activity/shell-confirmation.webp) |
| A signed export of the records, checked against the host's TPM key | An action the app offers waits for the person in the shell |
| ![Narrow window, Brazilian Portuguese, light](media/security-activity/narrow-pt-light.webp) | ![Narrow window, activity, dark](media/security-activity/narrow-activity-dark.webp) |
| A phone-sized window | The timeline in a narrow window |

## Apps

| App | What |
|---|---|
| [Security and Activity](docs/security-activity.md) (`basalt-security-activity`) | The security state of the computer in plain language: SELinux, Secure Boot and its keys, the security chip (TPM) and disk unlock, disk encryption, updates, the latest [AI audit suite](https://github.com/basalt-os/ai-audit-suite) run, snapshots. Each with what it means and what to do. And the activity record of basalt-ledger: what agents, the assistant, administrators and the system did, with filters, search, an integrity check and signed exports. |

Planned next: Agents, Snapshots and Updates, Assistant and Models, Feedback.

## Layout

```
shared/ui/          the Basalt.Ui QML module: theme tokens from the shell, controls,
                    the local socket client, translation loading (C++ and QML)
shared/selinux/     basalt_app_base: the SELinux family of app domains
shared/launch/      basalt-app-launch: starts an app with filtered D-Bus
apps/<app>/         one app: qml/, src/ (C++ host), i18n/, selinux/, data/,
                    and a Go helper when a local API is missing
packaging/          the RPM spec (one source package, one binary package per app)
docs/               how the apps are built and confined, one page per app
```

## Build

You need CMake 3.21 or newer, a C++17 compiler, Qt 6.8 or newer (Base,
Declarative, Tools for the translations), Go 1.25 or newer, and for the
SELinux modules `selinux-policy-devel` with the interface files of
`basalt_shell` (basalt-shell-selinux) and `basalt_ledger`
(basalt-ledger-selinux).

```sh
make build          # the apps (build/qt) and the Go helpers (build/bin)
make test           # Go tests and qmllint
make i18n           # refresh the translation catalogs
make selinux        # the SELinux modules
make rpm            # the RPMs, in a Fedora container (scripts/build-rpm.sh)
```

On Basalt OS the apps come from the basalt-testing repository while they
are pre-release: `sudo dnf install --enablerepo=basalt-testing
basalt-security-activity`.

## Translations

Catalogs are Qt Linguist files in each module's `i18n/` directory:
`<catalog>_pt_BR.ts` (Brazilian Portuguese) and `<catalog>_en.ts` (the
English plural forms). To add a language, add it to
`I18N_TRANSLATED_LANGUAGES` in `CMakeLists.txt`, run `make i18n` and
translate the new files. See [docs/design.md](docs/design.md#translations).

## License

Apache License 2.0, see [LICENSE](LICENSE) and [NOTICE](NOTICE).
Security problems: see [SECURITY.md](SECURITY.md).
