#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Find QML layout size loops that collapse a layout to zero.

A Qt Quick layout (ColumnLayout, RowLayout, GridLayout) takes its own
maximum size from its children. A child whose Layout.maximumWidth (or
Height) is bound to that same layout's width (or height) therefore locks
the layout, and the child, at the size the layout had when the binding
first ran: 0. The child still draws its contents, but it has no area to
take clicks or focus. Security and Activity 0.2.0 shipped every action
button that way.

    check-layout-loops.py FILE.qml...

Exits 1 and prints file:line for each child bound to an enclosing
layout's size.
"""
import re
import sys

LAYOUT = re.compile(r"^\s*(?:\w+\.)?(ColumnLayout|RowLayout|GridLayout)\s*\{")
ID = re.compile(r"^\s*id:\s*(\w+)\s*$")
BOUND = re.compile(r"Layout\.maximum(Width|Height)\s*:\s*(\w+)\.(width|height)\b")


def layout_ids(lines):
    """Ids declared directly in a layout's block (the line after its opening brace)."""
    ids = set()
    for i, line in enumerate(lines):
        if LAYOUT.match(line):
            for nxt in lines[i + 1 : i + 4]:
                m = ID.match(nxt)
                if m:
                    ids.add(m.group(1))
                    break
    return ids


def check(path):
    with open(path, encoding="utf-8") as f:
        lines = f.read().splitlines()
    ids = layout_ids(lines)
    bad = []
    for n, line in enumerate(lines, 1):
        m = BOUND.search(line)
        if m and m.group(2) in ids:
            bad.append(f"{path}:{n}: Layout.maximum{m.group(1)} bound to layout {m.group(2)}'s {m.group(3)} (locks it at 0)")
    return bad


def main(paths):
    bad = [b for p in paths for b in check(p)]
    for b in bad:
        print(b)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
