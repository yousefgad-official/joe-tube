#!/usr/bin/env python3
"""Tap the first video row on the feed.

A row is the node whose content-desc carries the title and the channel on two
lines. Tapping by label finds it; tapping by position kept landing on the tab
strip above it.
"""
import re
import subprocess
import sys
import xml.etree.ElementTree as ET


def adb(*args: str) -> str:
    return subprocess.run(["adb", *args], capture_output=True, text=True, check=False).stdout


def main() -> int:
    adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
    xml = adb("shell", "cat", "/sdcard/ui.xml")
    try:
        root = ET.fromstring(xml)
    except ET.ParseError:
        print("NOT FOUND: the ui dump did not parse")
        return 3
    for node in root.iter("node"):
        desc = (node.get("content-desc") or "").strip()
        if "\n" not in desc:
            continue
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", ""))
        if not m:
            continue
        x = (int(m.group(1)) + int(m.group(3))) // 2
        y = (int(m.group(2)) + int(m.group(4))) // 2
        if y < 600:
            continue
        print(f"tapping a row at {x},{y}: {desc.splitlines()[0][:60]}")
        adb("shell", "input", "tap", str(x), str(y))
        return 0
    print("NOT FOUND: no row with a title on screen")
    return 3


if __name__ == "__main__":
    sys.exit(main())
