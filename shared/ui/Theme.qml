// SPDX-License-Identifier: Apache-2.0
pragma Singleton

import QtQuick
import Basalt.Ui

// The shell's design tokens for Basalt apps. The values come from the
// Basalt shell daemon (the same resolved tokens the shell draws with:
// theme, light or dark mode, the person's overrides), asked for over its
// socket and refreshed every few seconds, so an app follows a theme change
// live. Without the shell (another desktop, a test) the built-in Basalt
// theme is used, in the system's light or dark mode.
QtObject {
    id: t

    // Resolved tokens from the shell ({} until it answers).
    property var tk: ({})
    // The shell answered at least once.
    property bool fromShell: false

    // qmllint disable missing-property
    readonly property bool systemDark: Qt.styleHints.colorScheme !== Qt.ColorScheme.Light
    // qmllint enable missing-property
    readonly property string mode: fromShell ? str("mode", "dark") : (systemDark ? "dark" : "light")
    readonly property bool dark: mode === "dark"

    function str(k, d) { const v = t.tk[k]; return (v === undefined || v === null || v === "") ? d : v; }
    function num(k, d) { const v = t.tk[k]; return (typeof v === "number") ? v : d; }
    // Tokens store colors as #RRGGBB or #RRGGBBAA; QML reads 8 digits as
    // #AARRGGBB, so the alpha moves to the front.
    function col(k, light, dark) {
        const v = fromShell ? str(k, "") : "";
        if (v === "")
            return t.dark ? dark : light;
        return (typeof v === "string" && v.length === 9) ? "#" + v.substr(7, 2) + v.substr(1, 6) : v;
    }

    // Colors: the Basalt theme's light and dark values as fallbacks.
    readonly property color bg: col("color.bg", "#fbf9f6", "#111418")
    readonly property color surface: col("color.surface", "#f2eee9", "#181c21")
    readonly property color surfaceAlt: col("color.surfaceAlt", "#ffffff", "#22272e")
    readonly property color border: col("color.border", "#ddd5cc", "#343b44")
    readonly property color text: col("color.text", "#2b2f36", "#ece7e1")
    readonly property color textMuted: col("color.textMuted", "#676c74", "#a0a6ae")
    readonly property color accent: col("color.accent", "#a3472e", "#b5502f")
    readonly property color accentText: col("color.accentText", "#ffffff", "#ffffff")
    readonly property color success: col("color.success", "#2e7d4f", "#5fae7b")
    readonly property color warning: col("color.warning", "#a86b00", "#d9a23a")
    readonly property color danger: col("color.danger", "#b3261e", "#e0605a")
    // A warning the owner accepted: calm, apart from the warning color.
    readonly property color accepted: col("color.accepted", "#4f6b86", "#8fa9c4")
    readonly property color scrim: col("color.scrim", "#662b2f36", "#b30a0c0f")
    readonly property color hover: Qt.rgba(text.r, text.g, text.b, 0.07)
    readonly property color pressed: Qt.rgba(text.r, text.g, text.b, 0.13)
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, 0.14)
    readonly property color focus: accent

    // Typography (points).
    readonly property string fontFamily: str("font.family", "Inter")
    readonly property string fontMono: str("font.mono", "JetBrains Mono")
    readonly property real fontSize: num("font.size", 11)
    readonly property real scale: num("font.scale", 1.2)
    readonly property real fontSmall: Math.round(fontSize / scale * 10) / 10
    readonly property real fontLarge: Math.round(fontSize * scale * 10) / 10
    readonly property real fontTitle: Math.round(fontSize * scale * scale * 10) / 10
    readonly property real fontDisplay: Math.round(fontSize * scale * scale * scale * 10) / 10

    // Shape and space.
    readonly property real radiusSm: num("radius.sm", 6)
    readonly property real radiusMd: num("radius.md", 10)
    readonly property real radiusLg: num("radius.lg", 16)
    readonly property real unit: num("spacing.unit", 4)
    readonly property real s1: unit
    readonly property real s2: unit * 2
    readonly property real s3: unit * 3
    readonly property real s4: unit * 4
    readonly property real s6: unit * 6
    readonly property real s8: unit * 8

    // Motion: 0 when the person (or weak hardware) reduced it.
    readonly property bool animate: str("motion", "full") === "full"
    readonly property int fast: animate ? num("motion.fast", 120) : 0
    readonly property int normal: animate ? num("motion.normal", 200) : 0
    readonly property int easing: {
        switch (str("motion.easing", "OutCubic")) {
        case "OutQuart": return Easing.OutQuart;
        case "InOutQuad": return Easing.InOutQuad;
        case "OutBack": return Easing.OutBack;
        case "Linear": return Easing.Linear;
        default: return Easing.OutCubic;
        }
    }

    // Status colors by level (good, info, attention, problem, accepted, unknown).
    function levelColor(level) {
        switch (level) {
        case "good": return success;
        case "attention": return warning;
        case "problem": return danger;
        case "info": return accent;
        case "accepted": return accepted;
        default: return textMuted;
        }
    }

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }

    // The shell link: an agent-role client of the shell daemon. It only
    // reads the theme here; what an app asks for goes through the shell
    // (its command bar, its confirmation sheet, the approval gate; see
    // ShellActions).
    property LineSocket shell: LineSocket {
        path: AppInfo.shellSocket
        useIds: true
        greeting: [{ op: "hello", args: { role: "agent", client: Qt.application.name } }]
    }

    function refresh() {
        shell.call({ op: "theme" }, function (r) {
            if (r.ok && r.result && r.result.tokens) {
                t.tk = r.result.tokens;
                t.fromShell = true;
            }
        });
    }

    property Timer poll: Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: t.refresh()
    }
}
