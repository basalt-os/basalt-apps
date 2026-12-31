// SPDX-License-Identifier: Apache-2.0
import QtQuick
import Basalt.Ui

// Line icons drawn as SVG with the theme color baked in (the shell's icon
// set plus the ones the apps need), so they follow light and dark mode
// without shader effects. Decorative: screen readers skip them; the
// control around an icon carries the accessible name.
Item {
    id: root
    property string name: "info"
    property color color: Theme.text
    property real size: 18
    property real stroke: 1.8
    implicitWidth: size
    implicitHeight: size
    Accessible.ignored: true

    readonly property var paths: ({
        "shield": '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/>',
        "shield-check": '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/><path d="M8.5 12.2l2.4 2.4 4.6-4.8"/>',
        "lock": '<rect x="5" y="10.5" width="14" height="10" rx="2"/><path d="M8 10.5V7.5a4 4 0 0 1 8 0v3"/>',
        "chip": '<rect x="6.5" y="6.5" width="11" height="11" rx="1.5"/><rect x="9.5" y="9.5" width="5" height="5" rx="0.5"/><path d="M9.5 3v3.5M14.5 3v3.5M9.5 17.5V21M14.5 17.5V21M3 9.5h3.5M3 14.5h3.5M17.5 9.5H21M17.5 14.5H21"/>',
        "boot": '<path d="M12 3v7"/><path d="M7 6.5a7 7 0 1 0 10 0"/><path d="M9.5 15.5l1.7 1.7 3.3-3.4"/>',
        "disk": '<rect x="3.5" y="5" width="17" height="14" rx="2.5"/><path d="M3.5 14h17"/><circle cx="16.5" cy="16.5" r="0.9"/><rect x="9" y="8" width="6" height="3.5" rx="1"/>',
        "download": '<path d="M12 4v11M7.5 10.5L12 15l4.5-4.5"/><path d="M4.5 19.5h15"/>',
        "audit": '<rect x="5" y="3.5" width="14" height="17" rx="2"/><path d="M9 3.5h6v3H9z"/><path d="M8.5 13l2.3 2.3 4.7-4.8"/>',
        "history": '<path d="M4 12a8 8 0 1 0 2.4-5.7"/><path d="M4 4v4h4"/><path d="M12 8v4.5l3 1.8"/>',
        "activity": '<path d="M3 12h4l2.5-6 5 12 2.5-6h4"/>',
        "robot": '<rect x="5" y="8" width="14" height="11" rx="3"/><path d="M12 4.5V8"/><circle cx="12" cy="3.8" r="0.9"/><circle cx="9.3" cy="13" r="1.1"/><circle cx="14.7" cy="13" r="1.1"/><path d="M9.5 16.5h5M3 12.5v2.5M21 12.5v2.5"/>',
        "spark": '<path d="M12 3l1.8 7.2L21 12l-7.2 1.8L12 21l-1.8-7.2L3 12l7.2-1.8z"/>',
        "key": '<circle cx="8" cy="14" r="4"/><path d="M11 11.2L19.5 3M16 6.5l2.5 2.5M14 8.5l2 2"/>',
        "gear": '<circle cx="12" cy="12" r="3"/><path d="M12 2.8v2.4M12 18.8v2.4M2.8 12h2.4M18.8 12h2.4M5.5 5.5l1.7 1.7M16.8 16.8l1.7 1.7M5.5 18.5l1.7-1.7M16.8 7.2l1.7-1.7"/>',
        "user": '<circle cx="12" cy="8.5" r="3.8"/><path d="M4.5 20.5a7.5 7.5 0 0 1 15 0"/>',
        "search": '<circle cx="11" cy="11" r="6.5"/><path d="M20 20l-4.3-4.3"/>',
        "filter": '<path d="M4 5.5h16l-6.2 7.3v5.4l-3.6 1.8v-7.2z"/>',
        "refresh": '<path d="M20 12a8 8 0 1 1-2.4-5.7"/><path d="M20 4v4h-4"/>',
        "export": '<path d="M12 15V4M7.5 8.5L12 4l4.5 4.5"/><path d="M5 13v5.5A1.5 1.5 0 0 0 6.5 20h11a1.5 1.5 0 0 0 1.5-1.5V13"/>',
        "seal": '<circle cx="12" cy="10" r="6"/><path d="M9.6 10l1.7 1.7 3.2-3.3"/><path d="M8.5 15l-1.5 6 5-2.5 5 2.5-1.5-6"/>',
        "back": '<path d="M19 12H5M11 6l-6 6 6 6"/>',
        "close": '<path d="M6 6l12 12M18 6L6 18"/>',
        "check": '<path d="M5 12.5l4.5 4.5L19 7"/>',
        "chevron": '<path d="M9 6l6 6-6 6"/>',
        "chevron-down": '<path d="M6 9l6 6 6-6"/>',
        "warning": '<path d="M12 4l9 16H3z"/><path d="M12 10v4"/><circle cx="12" cy="17" r="0.8"/>',
        "problem": '<circle cx="12" cy="12" r="9"/><path d="M12 7.5v5.5"/><circle cx="12" cy="16.5" r="0.8"/>',
        "info": '<circle cx="12" cy="12" r="9"/><path d="M12 11v5"/><circle cx="12" cy="8" r="0.8"/>',
        "accepted": '<circle cx="12" cy="12" r="9"/><path d="M8.5 12.2l2.4 2.4 4.6-4.8"/>',
        "help": '<circle cx="12" cy="12" r="9"/><path d="M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.6.3-1 .9-1 1.6v.6"/><circle cx="12" cy="17" r="0.8"/>',
        "unknown": '<circle cx="12" cy="12" r="9"/><path d="M8 12h8"/>',
        "copy": '<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/>',
        "terminal": '<path d="M4 17l6-5-6-5M12 19h8"/>',
        "logo": '<path d="M20.9 6.7L21.6 16.1L13.4 22.1L3.4 17.8L2.6 7.7L12.5 2.2" stroke-width="2.6"/><path d="M12 8.4L15.4 11L14.2 15.1L9.6 14.9L8.6 10.8Z" fill="ACCENT" stroke="none"/>'
    })

    readonly property string svg: {
        const c = "" + root.color;
        const body = (paths[name] || paths["info"]).replace(/ACCENT/g, "" + Theme.accent);
        return '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="' + c +
               '" stroke-width="' + root.stroke + '" stroke-linecap="round" stroke-linejoin="round">' + body + '</svg>';
    }

    Image {
        anchors.fill: parent
        sourceSize.width: Math.ceil(root.size * 2)
        sourceSize.height: Math.ceil(root.size * 2)
        // Percent-encoded, not base64: Qt.btoa(string) is deprecated
        // and logs a warning for every icon it encodes.
        source: "data:image/svg+xml;charset=utf-8," + encodeURIComponent(root.svg)
        smooth: true
        mipmap: true
    }
}
