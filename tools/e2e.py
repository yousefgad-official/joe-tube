#!/usr/bin/env python3
"""Drive Joe Tube end to end on a running emulator: feed -> player -> download.

Every step saves a screenshot and a uiautomator dump, and the yt-dlp logcat is
kept, so the result can be inspected without trusting the script's own claims.
"""
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

OUT = os.environ.get('OUT', 'e2e-out')
PKG = 'com.joetube.joetube'
os.makedirs(OUT, exist_ok=True)


def adb(*args, binary=False):
    result = subprocess.run(['adb'] + list(args), capture_output=True)
    return result.stdout if binary else (result.stdout + result.stderr).decode('utf-8', 'replace')


def shot(name):
    data = adb('exec-out', 'screencap', '-p', binary=True)
    with open(os.path.join(OUT, name + '.png'), 'wb') as handle:
        handle.write(data)
    print(f'[shot] {name}.png {len(data)} bytes')


def nodes(name):
    adb('shell', 'uiautomator', 'dump', '/sdcard/ui.xml')
    path = os.path.join(OUT, name + '.xml')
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
            'clickable': node.get('clickable') == 'true',
            'bounds': node.get('bounds') or '',
        })
    print(f'[dump] {name}: {len(rows)} nodes')
    for row in rows:
        if row['text'] or row['desc']:
            print(f"   {row['class'].split('.')[-1]:<14} {row['text'][:50]!r} desc={row['desc'][:24]!r} {row['bounds']}")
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
        return point
    return None


def logcat(name):
    text = adb('logcat', '-d', '-v', 'time')
    with open(os.path.join(OUT, name), 'w') as handle:
        handle.write(text)
    lines = [line for line in text.splitlines() if 'JOETUBE_YTDLP' in line or 'ytdlp' in line.lower()]
    with open(os.path.join(OUT, 'ytdlp-' + name), 'w') as handle:
        handle.write('\n'.join(lines))
    print(f'[logcat] {len(text.splitlines())} lines, {len(lines)} yt-dlp lines')
    for line in lines[-12:]:
        print('   ' + line)


def main():
    adb('logcat', '-c')
    adb('shell', 'pm', 'clear', PKG)
    adb('shell', 'monkey', '-p', PKG, '-c', 'android.intent.category.LAUNCHER', '1')
    print('[step] launched, waiting for the feed')
    time.sleep(45)
    shot('01_feed')
    rows = nodes('01_feed')

    # The first result card: a clickable node carrying a title, below the chips.
    candidates = [r for r in rows if r['clickable'] and len(r['text']) > 12]
    if not candidates:
        print('[step] no feed item found - stopping, see 01_feed.png')
        logcat('logcat-feed.txt')
        return 1
    target = candidates[0]
    print(f"[step] tapping feed item {target['text'][:60]!r}")
    tap(target['bounds'])
    time.sleep(50)
    shot('02_player')
    rows = nodes('02_player')

    download = [r for r in rows if r['clickable'] and (r['desc'] or '').lower().startswith('download')]
    if not download:
        print('[step] no download button found on the player screen')
        logcat('logcat-player.txt')
        return 1
    print('[step] tapping download')
    tap(download[0]['bounds'])
    for i in range(12):
        time.sleep(10)
        shot(f'03_download_{i:02d}')
        rows = nodes(f'03_download_{i:02d}')
        saved = [r for r in rows if r['text'].startswith('Saved')]
        if saved:
            print(f"[step] saved: {saved[0]['text']}")
            break
        progress = [r for r in rows if r['clickable'] and 'download' in (r['desc'] or '').lower()]
        print(f'[step] waiting, download button present={bool(progress)}')
    shot('04_final')
    logcat('logcat-final.txt')
    files = adb('shell', 'run-as', PKG, 'ls', '-l', 'files/JoeTube')
    print('[files] ' + files.strip())
    with open(os.path.join(OUT, 'files.txt'), 'w') as handle:
        handle.write(files)
    return 0


if __name__ == '__main__':
    sys.exit(main())
