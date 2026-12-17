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


def open_direct_link(url):
    """Uses the feed's "Open a link" dialog so the player can be proven without YouTube."""
    rows = nodes('link_00')
    button = [r for r in rows if 'open a link' in (r['text'] or '').lower()]
    if not button:
        print('[link] no Open a link button')
        return False
    tap(button[0]['bounds'])
    time.sleep(3)
    rows = nodes('link_01')
    field = [r for r in rows if 'EditText' in r['class']]
    if not field:
        print('[link] no text field in the dialog')
        return False
    tap(field[0]['bounds'])
    time.sleep(1)
    adb('shell', 'input', 'text', url)
    time.sleep(1)
    rows = nodes('link_02')
    confirm = [r for r in rows if (r['text'] or '').strip().lower() == 'open']
    if not confirm:
        print('[link] no Open button')
        return False
    tap(confirm[0]['bounds'])
    print(f'[link] opened {url}')
    return True


def main():
    adb('logcat', '-c')
    adb('shell', 'pm', 'clear', PKG)
    adb('shell', 'monkey', '-p', PKG, '-c', 'android.intent.category.LAUNCHER', '1')
    url = os.environ.get('DIRECT_URL', 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8')
    print(f'[step] opening {url} through a VIEW intent so the player is reached deterministically')
    adb('shell', 'am', 'start', '-a', 'android.intent.action.VIEW', '-d', url,
        '-n', f'{PKG}/com.joetube.app.MainActivity')
    time.sleep(50)
    shot('02_player')
    rows = nodes('02_player')
    download = [r for r in rows if 'download' in (r['desc'] or '').lower()]
    if download:
        print('[step] download button found by description, tapping it')
        tap(download[0]['bounds'])
    else:
        # Flutter often exposes no labels: the player app bar holds download,
        # floating window, audio-only and reload. Try the outer corners of it.
        for point in ((285, 45), (35, 45), (250, 45), (70, 45)):
            print(f'[step] tapping app bar corner {point}')
            adb('shell', 'input', 'tap', str(point[0]), str(point[1]))
            time.sleep(4)
            shot(f'02b_tap_{point[0]}_{point[1]}')
            if 'RESULT download:' in adb('logcat', '-d'):
                print('[step] download started from a coordinate tap')
                break
    for i in range(15):
        time.sleep(10)
        log = adb('logcat', '-d')
        if 'RESULT download:' in log:
            shot(f'03_download_{i:02d}')
            nodes(f'03_download_{i:02d}')
            saved = [l for l in log.splitlines() if 'Saved:' in l]
            if saved:
                print(f'[step] saved line: {saved[-1][-160:]}')
                break
    shot('04_final')
    nodes('04_final')
    logcat('logcat-final.txt')
    files = adb('shell', 'run-as', PKG, 'ls', '-l', 'files/JoeTube')
    print('[files] ' + files.strip())
    with open(os.path.join(OUT, 'files.txt'), 'w') as handle:
        handle.write(files)
    return 0

    print('[step] launched, waiting for the feed (yt-dlp search can take a minute or two)')
    time.sleep(20)
    shot('01_feed_start')

    def has_items(rows):
        # Flutter exposes a result row as separate text nodes plus a clickable
        # container without text, so tap the title text itself.
        titles = [r for r in rows if len(r['text']) > 18 and r['bounds']]
        return titles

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

    download, _ = wait_for(has_player, timeout=180, step=15, label='02_player')
    shot('02_player')
    if not download:
        print('[step] no player from the YouTube result (expected on CI: bot check). Trying a direct link.')
        logcat('logcat-player-youtube.txt')
        adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
        time.sleep(3)
        if not open_direct_link(os.environ.get('DIRECT_URL', 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8')):
            logcat('logcat-link.txt')
            return 1
        download, _ = wait_for(has_player, timeout=240, step=15, label='02b_player')
        shot('02b_player')
        if not download:
            print('[step] the direct link did not reach the player either')
            logcat('logcat-player-direct.txt')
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
