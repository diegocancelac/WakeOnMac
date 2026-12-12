#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks that every user-facing string in the app has a Spanish translation.

The app uses the English text as localization keys. This script collects
string literals passed to Text, Button, TextField, MenuRowButton, the editor's
fieldRow, sectionHeader and footnote helpers, help,
String(localized:) and returned as messages, turns interpolations into %@,
and compares them with es.lproj/Localizable.strings. It also reports
translations that are no longer used.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Sources" / "WakeOnMac"
STRINGS = ROOT / "Resources" / "es.lproj" / "Localizable.strings"

LITERAL = re.compile(
    r'\b(?:Text|Button|TextField|MenuRowButton|fieldRow|sectionHeader|footnote|help|localized:|return)\s*\(?\s*'
    r'"((?:[^"\\]|\\\((?:[^()]|\([^()]*\))*\)|\\.)*)"'
)
INTERPOLATION = re.compile(r'\\\((?:[^()]|\([^()]*\))*\)')
ENTRY = re.compile(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"(?:[^"\\]|\\.)*";\s*$', re.MULTILINE)


def used_keys():
    keys = set()
    for path in SOURCES.rglob("*.swift"):
        for match in LITERAL.finditer(path.read_text(encoding="utf-8")):
            keys.add(INTERPOLATION.sub("%@", match.group(1)))
    return keys


def translated_keys():
    return set(ENTRY.findall(STRINGS.read_text(encoding="utf-8")))


def main():
    used, translated = used_keys(), translated_keys()
    missing, unused = sorted(used - translated), sorted(translated - used)
    for key in missing:
        print(f"missing Spanish translation: {key!r}")
    for key in unused:
        print(f"unused Spanish translation: {key!r}")
    if missing or unused:
        return 1
    print(f"{len(used)} strings, all translated.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
