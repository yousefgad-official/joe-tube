#!/usr/bin/env python3
"""Drive Joe Tube end to end on a running emulator: feed -> player -> download.

Every step saves a screenshot and a uiautomator dump, and the yt-dlp logcat is
kept, so the result can be inspected without trusting the script's own claims.
"""
import hashlib
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

OUT = os.environ.get('OUT', 'e2e-out')
PKG = 'com.joetube.joetube'
# Every file this run writes carries the commit it came from, so a screenshot can
# never be mistaken for one from an older build.
def _tag():
    value = os.environ.get('BUILD_TAG') or ''
    if not value:
        try:
            value = subprocess.check_output(['git', 'rev-parse', 'HEAD']).decode().strip()
        except Exception:
            value = 'local'
    return value[:8]


def _version():
    value = os.environ.get('APP_VERSION') or ''
    if value:
        return value
    try:
        with open('pubspec.yaml', encoding='utf-8') as handle:
            for line in handle:
                if line.startswith('version:'):
                    return line.split(':', 1)[1].strip()
    except Exception:
        pass
    return ''


TAG = _tag()
os.makedirs(OUT, exist_ok=True)


def adb(*args, binary=False):
    result = subprocess.run(['adb'] + list(args), capture_output=True)
    return result.stdout if binary else (result.stdout + result.stderr).decode('utf-8', 'replace')


def shot(name):
    data = adb('exec-out', 'screencap', '-p', binary=True)
    with open(os.path.join(OUT, f'{name}__{TAG}.png'), 'wb') as handle:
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


def grant_notifications():
    """Answers the Android 13+ notification permission dialog, which blocks the
    whole screen until it is answered. Taps the Allow button, never the title."""
    for attempt in range(4):
        rows = nodes('perm_%02d' % attempt)
        buttons = []
        for row in rows:
            label = ((row['text'] or '') + ' ' + (row['desc'] or '')).lower()
            if 'button' not in row['class'].lower():
                continue
            if 'allow' not in label or 'don' in label:
                continue
            buttons.append(row)
        if not buttons:
            print('[perm] no permission dialog on screen')
            return True
        print('[perm] tapping Allow')
        tap(buttons[0]['bounds'])
        time.sleep(2)
    return False


def open_search(query):
    """Reaches the search tab in whatever layout is on screen and types a query."""
    rows = nodes('search_nav')
    hit = [r for r in rows
           if (r['desc'] or '').startswith('بحث') or (r['text'] or '') == 'بحث']
    if not hit:
        drawer = [r for r in rows if 'قائمة التنقل' in (r['desc'] or '')]
        if drawer:
            tap(drawer[0]['bounds'])
            time.sleep(3)
            rows = nodes('search_nav2')
            hit = [r for r in rows
                   if (r['desc'] or '').startswith('بحث') or (r['text'] or '') == 'بحث']
            if not hit:
                # The drawer is longer than the screen; the search item can be
                # below the fold.
                adb('shell', 'input', 'swipe', '160', '520', '160', '200', '250')
                time.sleep(2)
                rows = nodes('search_nav3')
                hit = [r for r in rows
                       if (r['desc'] or '').startswith('بحث') or (r['text'] or '') == 'بحث']
    if not hit:
        print('[search] no search destination in this layout')
        return False
    tap(hit[0]['bounds'])
    time.sleep(4)
    rows = nodes('search_screen')
    field = [r for r in rows if 'EditText' in r['class']]
    if not field:
        print('[search] no text field on the search screen')
        return False
    tap(field[0]['bounds'])
    time.sleep(1)
    adb('shell', 'input', 'text', query.replace(' ', '%s'))
    adb('shell', 'input', 'keyevent', 'KEYCODE_ENTER')
    return True


def search_first_rows(timeout=90):
    """Waits for the search list and returns how long the first four rows took."""
    started = time.time()
    while time.time() - started < timeout:
        time.sleep(2)
        adb('shell', 'uiautomator', 'dump', '/sdcard/ui.xml')
        adb('pull', '/sdcard/ui.xml', os.path.join(OUT, 'search_poll.xml'))
        try:
            tree = ET.parse(os.path.join(OUT, 'search_poll.xml'))
        except Exception:
            continue
        descs = [(n.get('content-desc') or '') for n in tree.iter('node')]
        # Only real result rows: the bottom bar labels are long too, and counting
        # them made an empty search look like four results.
        rows = [d for d in descs
                if d and len(d) > 24
                and 'علامة التبويب' not in d
                and 'Tab ' not in d]
        if len(rows) >= 4:
            elapsed = time.time() - started
            titles = [d.split('\n')[0] for d in rows]
            dup = sorted({t for t in titles if titles.count(t) > 1})
            print('[search] first four rows after %.1fs, %d rows' % (elapsed, len(rows)))
            print('[search] duplicates: %r' % dup)
            return elapsed, titles
    print('[search] no rows within %ds' % timeout)
    return None, []


def manifest():
    apk = os.environ.get('APK_PATH', 'build/app/outputs/flutter-apk/app-release.apk')
    digest = ''
    if os.path.exists(apk):
        with open(apk, 'rb') as handle:
            digest = hashlib.sha256(handle.read()).hexdigest()
    lines = [
        'commit=' + TAG,
        'version=' + _version(),
        'apk=' + apk,
        'apk_sha256=' + digest,
        'run=' + os.environ.get('GITHUB_RUN_ID', ''),
        'started=' + time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
    ]
    with open(os.path.join(OUT, f'manifest__{TAG}.txt'), 'w') as handle:
        handle.write('\n'.join(lines) + '\n')
    print('[manifest] ' + ' '.join(lines))


def main():
    try:
        sys.stdout.reconfigure(line_buffering=True)
    except Exception:
        pass
    manifest()
    adb('logcat', '-c')
    # A clean install state: no database, no cache, nothing carried over.
    adb('shell', 'pm', 'clear', PKG)
    adb('shell', 'monkey', '-p', PKG, '-c', 'android.intent.category.LAUNCHER', '1')
    # Android 13 asks for POST_NOTIFICATIONS right after the first frame. Answer
    # it now, or the download notification is dropped without an error.
    time.sleep(12)
    grant_notifications()
    print('[step] waiting for the Quran home to load')
    time.sleep(100)
    shot('01_home')
    nodes('01_home')
    grant_notifications()
    print('[step] search: typing a query and timing the first rows')
    if open_search('quran'):
        elapsed, titles = search_first_rows()
        shot('01d_search')
        nodes('01d_search')
        if elapsed is not None:
            with open(os.path.join(OUT, 'search.txt'), 'w') as handle:
                handle.write('first_four_seconds=%.1f\n' % elapsed)
                handle.write('\n'.join(titles))
        adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
        time.sleep(3)
    print('[step] opening Settings and scrolling to the credit line')
    # The bottom bar is right-to-left, so Settings is the leftmost item.
    adb('shell', 'input', 'tap', '32', '600')
    time.sleep(7)
    shot('01b_settings_top')
    nodes('01b_settings_top')
    for _ in range(10):
        adb('shell', 'input', 'swipe', '160', '520', '160', '140', '250')
        time.sleep(1)
    shot('01c_settings_bottom')
    nodes('01c_settings_bottom')
    adb('shell', 'input', 'tap', '288', '600')
    time.sleep(4)

    # Reels tab: second from the right on the right-to-left bottom bar.
    print('[step] opening the Reels tab')
    adb('shell', 'input', 'tap', '224', '600')
    time.sleep(45)
    shot('11_reels')
    nodes('11_reels')
    adb('shell', 'input', 'swipe', '160', '480', '160', '140', '300')
    time.sleep(6)
    shot('11b_reels_next')
    adb('shell', 'input', 'tap', '288', '600')
    time.sleep(4)

    # Playback is the thing that must work on a real phone, and the runner can
    # only show us the failure path. Measure it, and keep the exact words.
    yt = os.environ.get('YT_URL', 'https://www.youtube.com/watch?v=aqz-KE-bpKQ')
    print('[step] opening a YouTube link to measure the resolve path: ' + yt)
    adb('shell', 'am', 'start', '-a', 'android.intent.action.VIEW', '-d', yt,
        '-n', f'{PKG}/com.joetube.app.MainActivity')
    for i in range(12):
        time.sleep(10)
        log = adb('logcat', '-d')
        if 'JOETUBE_PERF resolve_fail' in log or 'JOETUBE_PERF resolve_ok' in log:
            print('[step] resolve finished after ~%ds' % ((i + 1) * 10))
            break
    shot('10_yt_state')
    nodes('10_yt_state')
    log = adb('logcat', '-d')
    perf = [l.strip() for l in log.splitlines()
            if 'JOETUBE_PERF' in l or 'BOT_CHECK' in l or 'EXTRACT' in l]
    for line in perf[-40:]:
        print('[perf] ' + line[:220])
    with open(os.path.join(OUT, 'yt-phase.txt'), 'w') as handle:
        handle.write('\n'.join(perf))
    adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
    time.sleep(3)
    url = os.environ.get('DIRECT_URL', 'https://test-videos.co.uk/vids/bigbuckbunny/mp4/h264/360/Big_Buck_Bunny_360_10s_1MB.mp4')
    print(f'[step] opening {url} through a VIEW intent so the player is reached deterministically')
    adb('shell', 'am', 'start', '-a', 'android.intent.action.VIEW', '-d', url,
        '-n', f'{PKG}/com.joetube.app.MainActivity')
    time.sleep(55)
    shot('02_player')
    rows = nodes('02_player')
    download = [r for r in rows
                if 'download' in (r['desc'] or '').lower() or 'تنزيل' in (r['desc'] or '')]
    if download:
        print('[step] download button found by description, tapping it')
    else:
        print('[step] no download node; tapping the app-bar slot that holds it')
        download = [{'bounds': '[268,24][302,66]'}]
    adb('shell', 'rm', '-f', '/sdcard/download.mp4')
    subprocess.Popen(['adb', 'shell', 'screenrecord', '--time-limit', '240', '--bit-rate', '4000000',
                      '--size', '540x960', '/sdcard/download.mp4'])
    print('[step] screen recording started')
    time.sleep(2)
    tap(download[0]['bounds'])
    started = False
    for i in range(72):
        time.sleep(10)
        log = adb('logcat', '-d')
        if 'RESULT download:' in log and not started:
            started = True
            print('[step] download call returned')
            shot(f'03_download_{i:02d}')
            nodes(f'03_download_{i:02d}')
        if 'PUBLISH local=' in log:
            print('[step] publish line seen')
            break
        if i in (3, 6, 9, 12):
            shot(f'02b_progress_{i:02d}')
    time.sleep(2)
    shot('05_saved')
    # Notifications: the permission dialog may be on screen, and the download
    # notification should land in the shade.
    rows = nodes('05_saved')
    for row in rows:
        if 'allow' in (row['desc'] or '').lower() or 'allow' in (row['text'] or '').lower():
            print('[step] tapping Allow on the notification permission dialog')
            tap(row['bounds'])
            time.sleep(3)
            break
    adb('shell', 'cmd', 'statusbar', 'expand-notifications')
    time.sleep(3)
    shot('07_notification_shade')
    nodes('07_notification_shade')
    log = adb('logcat', '-d')
    notify = [l.strip() for l in log.splitlines() if 'JOETUBE_NOTIFY' in l]
    for line in notify[-6:]:
        print('[notify] ' + line[:200])
    with open(os.path.join(OUT, 'notifications.txt'), 'w') as handle:
        handle.write('\n'.join(notify))
    adb('shell', 'cmd', 'statusbar', 'collapse')
    time.sleep(2)
    adb('shell', 'input', 'tap', '283', '320')
    time.sleep(5)
    shot('06_playing')
    adb('shell', 'pkill', '-INT', 'screenrecord')
    time.sleep(3)
    shot('04_final')
    nodes('04_final')
    logcat('logcat-final.txt')
    listing = adb('shell', 'ls', '-l', '/sdcard/Download/JoeTube')
    print('[public] ' + listing.strip())
    with open(os.path.join(OUT, 'public.txt'), 'w') as handle:
        handle.write(listing)
    private = adb('shell', 'ls', '-l', '/data/data/%s/app_flutter/JoeTube' % PKG)
    with open(os.path.join(OUT, 'private.txt'), 'w') as handle:
        handle.write(private)
    names = [l for l in adb('shell', 'ls', '/sdcard/Download/JoeTube').splitlines() if l.strip()]
    print('[public] names: %r' % names)
    if names:
        full = names[0].strip()
        adb('pull', '/sdcard/Download/JoeTube/' + full, os.path.join(OUT, 'downloaded-file.mp4'))
    adb('pull', '/sdcard/download.mp4', os.path.join(OUT, 'download-recording.mp4'))

    # Second source: a public Facebook video, to prove the download path is not
    # limited to direct files. YouTube itself is refused from these addresses.
    fb = os.environ.get('FB_URL', 'https://www.facebook.com/watch/?v=10153231379946729')
    print('[step] opening a Facebook video: ' + fb)
    adb('shell', 'am', 'start', '-a', 'android.intent.action.VIEW', '-d', fb,
        '-n', f'{PKG}/com.joetube.app.MainActivity')
    time.sleep(60)
    shot('07_fb_player')
    fbrows = nodes('07_fb_player')
    fbtn = [r for r in fbrows
            if 'download' in (r['desc'] or '').lower() or 'تنزيل' in (r['desc'] or '')]
    if fbtn:
        tap(fbtn[0]['bounds'])
        print('[step] facebook download tapped')
    else:
        print('[step] no download button on the facebook player')
    for i in range(36):
        time.sleep(10)
        log = adb('logcat', '-d')
        if 'RESULT download:' in log and 'facebook' in log:
            shot(f'08_fb_done_{i:02d}')
            break
    shot('09_fb_final')
    nodes('09_fb_final')
    fb_listing = adb('shell', 'ls', '-l', '/sdcard/Download/JoeTube')
    print('[public after fb] ' + fb_listing.strip())
    with open(os.path.join(OUT, 'public-after-fb.txt'), 'w') as handle:
        handle.write(fb_listing)
    logcat('logcat-fb.txt')

    # Layout on tablet sizes: only the emulator resolution changes, the app is
    # the same build. Portrait and landscape both have to stay usable.
    for label, size, density in (('portrait', '800x1280', '240'), ('landscape', '1280x800', '240')):
        print(f'[step] layout pass {label} at {size}')
        adb('shell', 'wm', 'size', size)
        adb('shell', 'wm', 'density', density)
        time.sleep(4)
        adb('shell', 'monkey', '-p', PKG, '-c', 'android.intent.category.LAUNCHER', '1')
        time.sleep(30)
        grant_notifications()
        # The app resumes on whatever screen it was left on; go back to the shell
        # so the screenshot shows the layout the user actually lands on.
        adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
        time.sleep(4)
        shot(f'12_tablet_{label}_home')
        nodes(f'12_tablet_{label}_home')
        if open_search('quran'):
            time.sleep(25)
            shot(f'12_tablet_{label}_search')
            nodes(f'12_tablet_{label}_search')
            adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
            time.sleep(3)
        shot(f'12_tablet_{label}_settings_check')
        nodes(f'12_tablet_{label}_settings_check')
    adb('shell', 'wm', 'size', 'reset')
    adb('shell', 'density', 'reset')
    print('[step] exiting the app')
    adb('shell', 'am', 'force-stop', PKG)
    time.sleep(3)
    print('[step] app stopped, run finished')
    print('[step] evidence written to ' + OUT)
    return 0


if __name__ == '__main__':
    sys.exit(main())
