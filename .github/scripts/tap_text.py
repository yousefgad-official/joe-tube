#!/usr/bin/env python3
"""Tap a widget by its visible text or content description on an Android device.

The screen walk uses this instead of fixed coordinates: a label is what a person
actually sees, and it survives a layout change that would move a hardcoded tap
onto the wrong button.

Usage:  tap_text.py "<text>" [--index N] [--dump-only]
Exit:   0 found and tapped, 3 not found (the dump is printed so the log says why).
"""
import re
import subprocess
import sys
import xml.etree.ElementTree as ET


def adb(*args: str) -> str:
    return subprocess.run(["adb", *args], capture_output=True, text=True, check=False).stdout


def dump() -> str:
    adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
    return adb("shell", "cat", "/sdcard/ui.xml")


def find(xml: str, label: str, index: int = 0):
    matches = []
    try:
        root = ET.fromstring(xml)
    except ET.ParseError:
        return None
    for node in root.iter("node"):
        text = node.get("text", "")
        desc = node.get("content-desc", "")
        if label == text or label == desc or label in text or label in desc:
            bounds = node.get("bounds", "")
            m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds)
            if m:
                x = (int(m.group(1)) + int(m.group(3))) // 2
                y = (int(m.group(2)) + int(m.group(4))) // 2
                matches.append((x, y))
    if len(matches) <= index:
        return None
    return matches[index]


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: tap_text.py <text> [--index N] [--dump-only]")
        return 2
    label = sys.argv[1]
    index = 0
    if "--index" in sys.argv:
        index = int(sys.argv[sys.argv.index("--index") + 1])
    xml = dump()
    if "--dump-only" in sys.argv:
        print(xml)
        return 0
    point = find(xml, label, index)
    if point is None:
        print(f"NOT FOUND: {label}")
        print(xml[:4000])
        return 3
    adb("shell", "input", "tap", str(point[0]), str(point[1]))
    print(f"tapped {label} at {point[0]},{point[1]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
