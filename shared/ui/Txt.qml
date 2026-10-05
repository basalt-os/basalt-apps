// SPDX-License-Identifier: Apache-2.0
import QtQuick
import Basalt.Ui

// Text in the theme's typography. Wraps by default: translations are
// often longer than English, and narrow windows must not cut sentences.
Text {
    property string role: "body" // body, small, large, title, display, mono, label
    property bool muted: false
    color: muted ? Theme.textMuted : Theme.text
    font.family: role === "mono" ? Theme.fontMono : Theme.fontFamily
    font.pointSize: {
        switch (role) {
        case "small": return Theme.fontSmall;
        case "label": return Theme.fontSmall;
        case "large": return Theme.fontLarge;
        case "title": return Theme.fontTitle;
        case "display": return Theme.fontDisplay;
        case "mono": return Theme.fontSmall;
        default: return Theme.fontSize;
        }
    }
    font.weight: role === "title" || role === "display" ? Font.DemiBold : (role === "label" ? Font.Medium : Font.Normal)
    font.letterSpacing: role === "label" ? 0.4 : 0
    wrapMode: Text.Wrap
    textFormat: Text.PlainText
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    Behavior on color { ColorAnimation { duration: Theme.normal; easing.type: Theme.easing } }
}
