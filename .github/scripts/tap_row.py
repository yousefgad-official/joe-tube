#!/usr/bin/env python3
"""Tap a clickable row on the screen, by position rather than by a label.

A result row's title changes with the feed, so a label cannot be the handle.
This taps the Nth clickable node in a vertical band - the rows themselves -
and prints what it tapped so the log says which row was used.
"""
import re
import subprocess
import sys
import xml.etree.ElementTree as ET


def adb(*args: str) -> str:
    return subprocess.run(["adb", *args], capture_output=True, text=True, check=False).stdout


def main() -> int:
    index = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    min_y = int(sys.argv[2]) if len(sys.argv) > 2 else 420
    max_y = int(sys.argv[3]) if len(sys.argv) > 3 else 1600
    adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
    xml = adb("shell", "cat", "/sdcard/ui.xml")
    try:
        root = ET.fromstring(xml)
    except ET.ParseError:
        print("NOT FOUND: the ui dump did not parse")
        return 3
    rows = []
    for node in root.iter("node"):
        if node.get("clickable") != "true":
            continue
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", ""))
        if not m:
            continue
        x = (int(m.group(1)) + int(m.group(3))) // 2
        y = (int(m.group(2)) + int(m.group(4))) // 2
        if not (min_y <= y <= max_y):
            continue
        text = (node.get("text") or node.get("content-desc") or "").strip()
        rows.append((y, x, text))
    rows.sort()
    if len(rows) <= index:
        print(f"NOT FOUND: {len(rows)} clickable rows in the band, needed index {index}")
        return 3
    y, x, text = rows[index]
    adb("shell", "input", "tap", str(x), str(y))
    print(f"tapped row {index} at {x},{y}: {text[:60]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
