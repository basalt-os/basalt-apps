# How the Basalt desktop apps are built

Basalt OS gives its own tools desktop apps so that people who have never
used Linux can see and understand them without a terminal. This page
describes what all apps share. Each app has its own page (for example
[security-activity.md](security-activity.md)).

## Rules

1. Friendly first. Plain language, a "what does this mean" for anything
   technical, and a clear "what to do". Errors say what to do next.
2. Translatable from day one. Every string a person reads is in a
   catalog; counts use plural forms; sentences are never built by joining
   pieces. English is the reference; Brazilian Portuguese is the first
   translation. Logs and machine-readable output stay in English.
3. One source of truth. An app reads the services' local APIs (the ledger
   socket, the shell socket, a helper's socket) and does not repeat their
   logic. Where a needed local API is missing, a small Go helper provides
   it, read only.
4. Confined. Each app runs in its own SELinux domain: no network, no
   access to the person's files or credentials, only the sockets it reads.
5. Never acts alone. An action an app offers is a typed action proposed to
   the Basalt shell; the shell shows its confirmation sheet, the person
   decides, the shell carries it out and records it. Only the shell UI's
   domain can confirm.

## The shared module (shared/ui)

`Basalt.Ui` is a QML module (static, linked into each app):

| Part | What |
|---|---|
| `Theme` | the shell's design tokens, asked from the shell daemon (`theme` on its socket) every few seconds, so an app follows a theme or mode change live; without the shell, the built-in Basalt theme in the system's light or dark mode |
| `ShellActions` | the shell's typed action catalog, `propose` and `wait`: the app shows the proposal's outcome (applied, declined, expired) |
| `LineSocket` (C++) | a client for the JSON line APIs of the Basalt services (one request per line, one reply per line); a callback always runs once, with `unreachable` set when the service is not there |
| `AppInfo` (C++) | the language in use, the shell socket path, clipboard |
| controls | `Txt`, `Btn`, `Card`, `Chip`, `StatusBadge`, `SearchField`, `Sheet`, `FactRow`, `Banner`, `NavItem`, `Icon` |

Layout is mobile first: an app works from 320 pixels wide (a phone-sized
or a narrow tiled window) with tabs and full-window sheets, and uses a
side rail, more columns and side panels when there is room.

Keyboard and screen readers: every control is reachable with Tab and
works with Enter and Space; cards and list rows are single focusable
controls with an accessible name (the title and the status) and
description; headings carry the heading role; status is never shown by
color alone (a word and an icon say the same).

## Translations

Qt Linguist catalogs, compiled into the app (`:/i18n`). Each module has
`<catalog>_pt_BR.ts` and `<catalog>_en.ts`, which holds only the English
plural forms ("1 record", "2 records"). `Basalt::installTranslations`
loads the catalogs for the first language of the person's locale
(`LANGUAGE`, `LC_ALL`, `LC_MESSAGES`, `LANG`) that has one. Dates, times
and numbers follow the locale.

Text that comes from a service stays as the service wrote it (English).
Where the app shows such text to people, it uses its own translated
template when it knows the record type; in English it shows the service's
own sentence, which is the reference.

## Confinement

### The family module (basalt_app_base)

Like the agent family's `basalt_agent_base`, the app family has one base
module with an attribute, interfaces and the rules no member may break:

- `basalt_app_domain_type(domain)`: process basics, system libraries,
  locale, fonts, configuration, its own shared memory, the journal;
- `basalt_app_wayland_client(domain)`: the Wayland socket, the GPU, and
  read-only toolkit caches and settings in the home directory (writes to
  them are denied silently: the apps run without caches);
- `basalt_app_run_from_session(domain, exec_type)`: the person's session
  enters the app domain when it runs the app's program;
- neverallow: IP sockets, credentials (SSH and GnuPG keys, certificates,
  the password database), writing the person's files, capabilities that
  bypass permissions, sudo, loading policy or switching SELinux mode, and
  any socket of the person's runtime directory but the two below.

App domains are named `basalt_app_<name>_t`. basalt-ledger refuses records
from them: apps read the activity record, they never write it.

### Sockets in the runtime directory

Everything of the person's session listens in `$XDG_RUNTIME_DIR` with the
same label (`user_tmp_t`): the Wayland socket, but also the user's systemd
manager, the keyring and PipeWire. A confined app that could connect to
those could act as the person. So the family module gives two runtime
sockets their own types when they are created:

- the compositor's `wayland-N` socket: `basalt_app_wayland_sock_t`;
- `$XDG_RUNTIME_DIR/basalt-apps/`, where basalt-app-launch puts the app's
  D-Bus proxies: `basalt_app_runtime_t`.

App domains may connect to these and to no other socket there. (After the
module is installed, the session must be restarted once so that the
compositor creates its socket with the new type.)

### D-Bus through filtering proxies

An app does not talk to the person's session bus: the services there (the
user's systemd manager above all) would let it run anything as the person.
`basalt-app-launch` starts the app with two filtering proxies
(xdg-dbus-proxy, the filter Flatpak uses), in the person's own domain:

| Proxy | Allows |
|---|---|
| `bus` | the session bus, reduced to reading the desktop settings portal (`org.freedesktop.portal.Settings` on `/org/freedesktop/portal/desktop`, and its change signal): light or dark mode for window decorations |
| `a11y` | the accessibility bus, reduced to what an accessible app needs (embed in the registry, event listener queries): screen readers such as Orca work |

Without xdg-dbus-proxy the launcher starts the app with no D-Bus at all.

## Known limits

- Window decorations: Qt draws them in the app (the Adwaita decoration
  plugin); it learns light or dark mode through the settings portal proxy.
- The QML engine runs without JIT in app domains (no writable and
  executable memory); this is fast enough for these apps.
- `execmem` stays allowed for Mesa's software renderer (llvmpipe) on
  machines without a GPU.
- Wayland itself gives every client the same compositor protocol; what a
  client may do there is the compositor's decision, not SELinux's.
