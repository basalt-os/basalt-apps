// SPDX-License-Identifier: Apache-2.0
pragma Singleton

import QtQuick

// Locale-aware formatting of numbers, dates and durations.
QtObject {
    function num(n) { return Number(n || 0).toLocaleString(Qt.locale(), "f", 0); }

    function parse(iso) {
        if (!iso)
            return null;
        const d = new Date(iso);
        return isNaN(d.getTime()) ? null : d;
    }

    function dateTime(iso) {
        const d = parse(iso);
        return d ? d.toLocaleString(Qt.locale(), Locale.ShortFormat) : "";
    }

    function date(iso) {
        const d = parse(iso);
        return d ? d.toLocaleDateString(Qt.locale(), Locale.ShortFormat) : "";
    }

    function longDate(d) {
        return d.toLocaleDateString(Qt.locale(), Locale.LongFormat);
    }

    function time(iso) {
        const d = parse(iso);
        return d ? d.toLocaleTimeString(Qt.locale(), Locale.ShortFormat) : "";
    }

    // Local calendar day key (yyyy-mm-dd) for grouping.
    function dayKey(iso) {
        const d = parse(iso);
        if (!d)
            return "";
        const p = n => (n < 10 ? "0" : "") + n;
        return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
    }

    function dayTitle(key) {
        if (!key)
            return "";
        const today = dayKey(new Date().toISOString());
        const y = new Date();
        y.setDate(y.getDate() - 1);
        if (key === today)
            //: Heading over the records of the current day.
            return qsTr("Today");
        if (key === dayKey(y.toISOString()))
            //: Heading over the records of the previous day.
            return qsTr("Yesterday");
        const parts = key.split("-");
        return longDate(new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2])));
    }

    // "5 minutes ago", "3 days ago" (plural forms through the catalog).
    function ago(iso) {
        const d = parse(iso);
        if (!d)
            return "";
        const s = Math.max(0, (Date.now() - d.getTime()) / 1000);
        if (s < 60)
            //: A moment that was less than a minute ago.
            return qsTr("just now");
        if (s < 3600)
            return qsTr("%n minute(s) ago", "", Math.floor(s / 60));
        if (s < 86400)
            return qsTr("%n hour(s) ago", "", Math.floor(s / 3600));
        return qsTr("%n day(s) ago", "", Math.floor(s / 86400));
    }

    function daysSince(iso) {
        const d = parse(iso);
        return d ? Math.floor((Date.now() - d.getTime()) / 86400000) : -1;
    }

    // A duration in seconds, as hours, minutes and seconds.
    function duration(sec) {
        sec = Math.round(Number(sec || 0));
        if (sec < 60)
            return qsTr("%n second(s)", "", sec);
        if (sec < 3600)
            return qsTr("%n minute(s)", "", Math.round(sec / 60));
        return qsTr("%n hour(s)", "", Math.round(sec / 3600));
    }

    function yesNo(b) {
        return b ? qsTr("Yes") : qsTr("No");
    }
}
