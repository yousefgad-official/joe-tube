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
import time
import xml.etree.ElementTree as ET


def adb(*args: str) -> str:
    return subprocess.run(["adb", *args], capture_output=True, text=True, check=False).stdout


def dump() -> str:
    adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
    return adb("shell", "cat", "/sdcard/ui.xml")


def find(xml: str, label: str, index: int = 0, exact: bool = False,
         min_y: int = 0, max_y: int = 100000, last: bool = False):
    matches = []
    try:
        root = ET.fromstring(xml)
    except ET.ParseError:
        return None
    for node in root.iter("node"):
        text = node.get("text", "")
        desc = node.get("content-desc", "")
        if exact:
            hit = label == text or label == desc
        else:
            hit = label == text or label == desc or label in text or label in desc
        if hit:
            bounds = node.get("bounds", "")
            m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds)
            if m:
                x = (int(m.group(1)) + int(m.group(3))) // 2
                y = (int(m.group(2)) + int(m.group(4))) // 2
                if min_y <= y <= max_y:
                    matches.append((x, y))
    if last and matches:
        # A dialog repeats its action word in the title: the button is the one
        # furthest down the screen.
        return max(matches, key=lambda point: point[1])
    if len(matches) <= index:
        return None
    return matches[index]


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: tap_text.py <text> [--index N] [--exact] [--min-y N] [--max-y N] [--dump-only]")
        return 2
    label = sys.argv[1]
    index = 0
    if "--index" in sys.argv:
        index = int(sys.argv[sys.argv.index("--index") + 1])
    exact = "--exact" in sys.argv
    last = "--last" in sys.argv
    min_y = 0
    max_y = 100000
    if "--min-y" in sys.argv:
        min_y = int(sys.argv[sys.argv.index("--min-y") + 1])
    if "--max-y" in sys.argv:
        max_y = int(sys.argv[sys.argv.index("--max-y") + 1])
    if "--dump-only" in sys.argv:
        print(dump())
        return 0
    point = None
    xml = ""
    for attempt in range(8):
        xml = dump()
        point = find(xml, label, index, exact, min_y, max_y, last)
        if point is not None:
            break
        time.sleep(1.5)
    if point is None:
        print(f"NOT FOUND: {label}")
        print(xml[:4000])
        return 3
    adb("shell", "input", "tap", str(point[0]), str(point[1]))
    print(f"tapped {label} at {point[0]},{point[1]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
