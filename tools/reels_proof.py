#!/usr/bin/env python3
"""Reels proof: installs nothing, drives the installed app straight to the Reels
tab and records what is on screen.

Run after `adb install` of the delivery APK. Every file is named after the commit
the build came from, so a screenshot can never be attributed to another build.
"""
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

OUT = os.environ.get('OUT', 'reels-out')
PKG = os.environ.get('PKG', 'com.joetube.joetube')
TAG = (os.environ.get('BUILD_TAG') or 'local')[:8]
os.makedirs(OUT, exist_ok=True)


def adb(*args, binary=False):
    result = subprocess.run(['adb'] + list(args), capture_output=True)
    return result.stdout if binary else (result.stdout + result.stderr).decode('utf-8', 'replace')


def shot(name):
    data = adb('exec-out', 'screencap', '-p', binary=True)
    path = os.path.join(OUT, f'{name}__{TAG}.png')
    with open(path, 'wb') as handle:
        handle.write(data)
    print(f'[shot] {name}__{TAG}.png {len(data)} bytes')


def nodes(name):
    adb('shell', 'uiautomator', 'dump', '/sdcard/ui.xml')
    path = os.path.join(OUT, f'{name}__{TAG}.xml')
    adb('pull', '/sdcard/ui.xml', path)
    rows = []
    try:
        tree = ET.parse(path)
    except Exception as exc:
        print(f'[dump] {name}: {exc}')
        return rows
    for node in tree.iter('node'):
        rows.append({
            'class': node.get('class') or '',
            'text': node.get('text') or '',
            'desc': node.get('content-desc') or '',
            'bounds': node.get('bounds') or '',
        })
    for row in rows:
        if row['text'] or row['desc']:
            print(f"   {row['class'].split('.')[-1]:<12} {row['text'][:40]!r} desc={row['desc'][:30]!r} {row['bounds']}")
    return rows


def center(bounds):
    match = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', bounds or '')
    if not match:
        return None
    x1, y1, x2, y2 = (int(v) for v in match.groups())
    return ((x1 + x2) // 2, (y1 + y2) // 2)


def tap(bounds):
    point = center(bounds)
    if point:
        adb('shell', 'input', 'tap', str(point[0]), str(point[1]))


def main():
    adb('shell', 'am', 'force-stop', PKG)
    adb('shell', 'monkey', '-p', PKG, '-c', 'android.intent.category.LAUNCHER', '1')
    print('[step] waiting for the app to come up')
    time.sleep(45)

    rows = nodes('reels_00_launch')
    for row in rows:
        label = ((row['text'] or '') + ' ' + (row['desc'] or ''))
        if 'Allow' in label and 'Button' in row['class']:
            tap(row['bounds'])
            time.sleep(2)
            rows = nodes('reels_00b_permission')
            break

    target = None
    for row in rows:
        label = (row['desc'] or '') + ' ' + (row['text'] or '')
        if label.strip().startswith('ريلز'):
            target = row
            break
    if target is None:
        print('[step] reels tab not found, tapping its slot on the bottom bar')
        adb('shell', 'input', 'tap', '224', '600')
    else:
        print('[step] opening the Reels tab')
        tap(target['bounds'])
    time.sleep(35)
    shot('reels_01')
    nodes('reels_01')

    print('[step] swiping to the next reel')
    adb('shell', 'input', 'swipe', '160', '480', '160', '140', '300')
    time.sleep(8)
    shot('reels_02')
    nodes('reels_02')

    adb('shell', 'am', 'force-stop', PKG)
    print('[step] done')


if __name__ == '__main__':
    sys.exit(main())
