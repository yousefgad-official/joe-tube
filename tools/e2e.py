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


def wait_for(predicate, timeout, step=10, label=''):
    """Polls the UI until predicate(nodes) returns a truthy value or time runs out."""
    deadline = time.time() + timeout
    attempt = 0
    while time.time() < deadline:
        attempt += 1
        rows = nodes(f'{label}_poll{attempt:02d}')
        found = predicate(rows)
        if found:
            return found, rows
        time.sleep(step)
    return None, []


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
    print('[step] launched, waiting for the feed (yt-dlp search can take a minute or two)')
    time.sleep(20)
    shot('01_feed_start')

    def has_items(rows):
        # Flutter merges a ListTile into one semantics node on most builds, but
        # not always: accept any node that carries a long text and tap it.
        clickable = [r for r in rows if r['clickable'] and len(r['text']) > 12]
        if clickable:
            return clickable
        return [r for r in rows if len(r['text']) > 20]

    items, _ = wait_for(has_items, timeout=300, step=15, label='01_feed')
    shot('01_feed')
    if not items:
        print('[step] feed never populated within 5 minutes')
        logcat('logcat-feed.txt')
        return 1
    target = items[0]
    print(f"[step] feed populated with {len(items)} items, tapping {target['text'][:60]!r}")
    tap(target['bounds'])

    def has_player(rows):
        return [r for r in rows if r['clickable'] and 'download' in (r['desc'] or '').lower()]

    download, _ = wait_for(has_player, timeout=240, step=15, label='02_player')
    shot('02_player')
    if not download:
        print('[step] player screen with a download button never appeared')
        logcat('logcat-player.txt')
        return 1
    print('[step] player is up, starting a screen recording and tapping download')
    recorder = subprocess.Popen(
        ['adb', 'shell', 'screenrecord', '--time-limit', '180', '--bit-rate', '2000000', '/sdcard/download.mp4'],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    time.sleep(3)
    tap(download[0]['bounds'])

    def is_saved(rows):
        return [r for r in rows if r['text'].startswith('Saved') or 'Download failed' in r['text']]

    result, _ = wait_for(is_saved, timeout=300, step=15, label='03_download')
    shot('04_final')
    if result:
        print(f"[step] download result: {result[0]['text'][:200]!r}")
    else:
        print('[step] download did not report a result within 5 minutes')
    time.sleep(5)
    recorder.terminate()
    adb('shell', 'pkill', '-INT', 'screenrecord')
    time.sleep(3)
    adb('pull', '/sdcard/download.mp4', os.path.join(OUT, 'download.mp4'))
    logcat('logcat-final.txt')
    files = adb('shell', 'run-as', PKG, 'ls', '-l', 'files/JoeTube')
    print('[files] ' + files.strip())
    with open(os.path.join(OUT, 'files.txt'), 'w') as handle:
        handle.write(files)
    return 0


if __name__ == '__main__':
    sys.exit(main())
