# Security and Activity

`basalt-security-activity` shows, in plain language, how this computer is
protected, and what AI agents, the assistant, administrators and the
system did on it. It is the first Basalt desktop app (see
[design.md](design.md) for what all apps share).

## Security

One card per item, problems first. Each card has a status (Good, Note,
Needs attention, Problem, Unknown), one sentence, and "What does this
mean?", which opens the explanation: what it is, why it matters, the facts
right now, what to do, and technical details for administrators and
support.

| Item | Read from | Good when |
|---|---|---|
| App protection (SELinux) | the kernel (`/sys/fs/selinux/enforce`), `/etc/selinux/config` | enforcing now and after a restart |
| Secure Boot | EFI variables: SecureBoot, SetupMode, PK, KEK, db, shim's MokListRT; kernel lockdown and module signature enforcement | on (setup mode and off are problems); the trusted signers are named: Microsoft's CA (the usual PC setting), Basalt keys only, or the owner's own keys |
| Security chip (TPM) | `/sys/class/tpm`, the LUKS2 header of the root volume (a `systemd-tpm2` token and its PCRs, or a Clevis binding) | present and unlocking the disk |
| Disk encryption | the mounts of `/` and `/home`, the device-mapper stack, the LUKS2 header | the system and the person's files on encrypted volumes |
| Updates | the list of waiting updates (below), the package metadata time, the rpm database time | nothing waiting, checked in the last 7 days |
| Security audit | the newest `results.json` of the [AI audit suite](https://github.com/basalt-os/ai-audit-suite) under `/var/lib/basalt-audit/<run>/` | the last run passed and is less than 90 days old |
| Snapshots | snapper's snapshot descriptions (`/.snapshots/N/info.xml`) | set up, with snapshots |
| Activity record | basalt-ledger's `status` (and the last integrity check) | recording, exports signed by the TPM key, the chain intact |

What to do: where the shell can help, a button proposes a typed action to
the shell (today: opening the command bar to ask the assistant, with the
words to type); the shell asks the person to confirm. Actions that change
the system (installing updates, for example) appear once the shell offers
a typed action for them; the app shows only actions the running shell
lists.

To keep a run of the audit suite for this page, run it with
`--out /var/lib/basalt-audit/<date>` as an administrator.

## Activity

The ledger's records of the person's account, newest first and grouped by
day: who (an agent session, the assistant, an administrator, the system),
what (the ledger's own plain-English sentence, or the app's translated
sentence for the same record), when, and the result when something was
refused or failed. Filters: who, the period (today, 7 days, 30 days,
everything), "Refused or failed", "Warnings only", one agent session, and
a search over the sentences, agents, projects and sessions. Selecting a
record shows everything about it, with the raw fields for experts.

- Check integrity asks the ledger to verify its chain (every record linked
  to the previous one, every sealed file against its seal) and says
  plainly whether the record is intact or where it was changed.
- Export saves the records of the chosen period and importance to
  `~/basalt-exports/ledger-<time>.json` with `basalt-ledger export` (the
  ledger signs it: with the TPM key when there is one), then checks the
  file with `basalt-ledger verify-export --key
  /var/log/basalt-ledger/keys/export.pub` and shows the result.

The ledger answers each person with the records of their own account.
Records of other accounts and of system services (the assistant runs as a
system service) need administrator authentication (`basalt-ledger --all`);
the app does not ask for it in this version.

## basalt-security-status

Some of the above can only be read by root: the LUKS header, `/.snapshots`.
`basalt-security-status` is a small Go service that reads it and answers
on `/run/basalt-security-status/status.sock` (JSON lines, like the
ledger):

```
{"op":"status"}     the status document (collected at most every 30 s)
{"op":"refresh"}    collect again (at most every 5 s)
```

It changes nothing. It runs as root with no capabilities
(`CapabilityBoundingSet=` empty), no network (`PrivateNetwork=yes`), a
read-only view of the system, and in its own SELinux domain
(`basalt_secstatus_t`) that may read only what it reports; it reads only
the first megabytes of the encrypted volume (the LUKS2 header and its
metadata). Every local user may ask; administrators (root and members of
wheel) also get the lists: the names of waiting updates and of failed
audit cases. `basalt-security-status show` prints the same document.

The list of waiting updates comes from
`basalt-security-status-updates.service` (a timer, a few minutes after
start and every 3 hours): it runs `dnf5 --cacheonly --quiet check-upgrade`
in dnf's own domain, with the metadata dnf-makecache already downloaded,
and writes the output to `/var/lib/basalt-security-status/`. The status
service never runs the package manager.

## Confinement

| Domain | May | May not |
|---|---|---|
| `basalt_app_secact_t` (the app) | the Wayland socket and its D-Bus proxies; connect to the sockets of basalt-ledger, basalt-security-status and the shell daemon; read the ledger's published export keys; run `basalt-ledger` (in the app domain, for exports and their check); create and write `~/basalt-exports` | the network; any other file of the home directory; write to the ledger; confirm anything in the shell; become, trace or connect to the shell UI |
| `basalt_secstatus_t` (the status service) | read EFI variables, SELinux state and configuration, sysfs, the encrypted volume's header (raw read of fixed disks), snapper's descriptions, the audit results, its own state directory; listen on its socket | the network; any capability; write anything but its socket |

The app's module requires the shell's (`basalt_shell_request`) and the
ledger's (`basalt_ledger_stream_connect`, `basalt_ledger_read_files`)
interfaces. Its programs: `/usr/bin/basalt-security-activity` (the
command; it starts the app through basalt-app-launch) and
`/usr/libexec/basalt-apps/basalt-security-activity` (the app, the entry
point of `basalt_app_secact_t`).

## Testing

`make test` runs the Go tests of the status service (fixtures for a
standard Basalt OS install, weak systems, separate encrypted `/home` with
Clevis, own Secure Boot keys, the socket protocol and the caches) and
qmllint on the QML. The lab run behind the screenshots: a Basalt OS
desktop VM with Secure Boot, an emulated TPM and the default encrypted
install, real agent sessions (basalt-agent, a confined shell and Claude
Code), sudo and pkexec escalations, an assistant diagnosis and an audit
suite run, with no SELinux denial from the app or its service.
