#!/usr/bin/env python3
"""Drive the installed Joe Tube app on a running emulator and capture evidence."""
import os, re, subprocess, sys, time, xml.etree.ElementTree as ET

OUT = os.environ.get('OUT', 'smoke-out')
PKG = 'com.joetube.joetube'
os.makedirs(OUT, exist_ok=True)


def adb(*args, binary=False):
    r = subprocess.run(['adb'] + list(args), capture_output=True)
    if binary:
        return r.stdout
    return (r.stdout + r.stderr).decode('utf-8', 'replace')


def shot(name):
    data = adb('exec-out', 'screencap', '-p', binary=True)
    with open(os.path.join(OUT, name + '.png'), 'wb') as f:
        f.write(data)
    print(f'[shot] {name}.png {len(data)} bytes')


def dump(name):
    adb('shell', 'uiautomator', 'dump', '/sdcard/ui.xml')
    adb('pull', '/sdcard/ui.xml', os.path.join(OUT, name + '.xml'))
    path = os.path.join(OUT, name + '.xml')
    nodes = []
    try:
        tree = ET.parse(path)
    except Exception as exc:
        print(f'[dump] {name}: parse failed {exc}')
        return nodes
    for nd in tree.iter('node'):
        nodes.append({
            'class': nd.get('class') or '',
            'text': nd.get('text') or '',
            'desc': nd.get('content-desc') or '',
            'clickable': nd.get('clickable') == 'true',
            'enabled': nd.get('enabled') == 'true',
            'bounds': nd.get('bounds') or '',
        })
    print(f'[dump] {name}: {len(nodes)} nodes')
    for n in nodes:
        if n['text'] or n['desc'] or 'EditText' in n['class'] or n['clickable']:
            print(f"   {n['class'].split('.')[-1]:<16} clickable={n['clickable']!s:<5} text={n['text'][:60]!r} desc={n['desc'][:40]!r} {n['bounds']}")
    return nodes


def center(bounds):
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', bounds or '')
    if not m:
        return None
    x1, y1, x2, y2 = (int(v) for v in m.groups())
    return ((x1 + x2) // 2, (y1 + y2) // 2)


def tap(x, y):
    adb('shell', 'input', 'tap', str(x), str(y))


def first_field(nodes):
    for n in nodes:
        if 'EditText' in n['class']:
            return n
    return None


def clickables(nodes):
    return [n for n in nodes if n['clickable'] and n['enabled']]


def type_url(url):
    adb('shell', 'input', 'text', url.replace(' ', '%s'))


def clear_field():
    adb('shell', 'input', 'keyevent', 'KEYCODE_MOVE_END')
    for _ in range(70):
        adb('shell', 'input', 'keyevent', 'KEYCODE_DEL')


def attempt(label, url, field, buttons):
    print(f'===== attempt {label}: {url}')
    c = center(field['bounds'])
    if not c:
        print('  no field bounds, abort attempt')
        return
    tap(*c)
    time.sleep(1)
    clear_field()
    type_url(url)
    time.sleep(1)
    adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')  # close the keyboard
    time.sleep(1)
    shot(f'{label}_01_typed')
    nodes = dump(f'{label}_01_typed')
    field_y = c[1]
    candidates = []
    for n in clickables(nodes):
        cc = center(n['bounds'])
        if not cc:
            continue
        if cc[1] > field_y and cc[1] < field_y + 420:
            candidates.append((cc[1], n, cc))
    candidates.sort(key=lambda t: t[0])
    print(f'  candidate buttons below field: {[(n["text"] or n["desc"])[:30] for _, n, _ in candidates]}')
    if not candidates:
        print('  no button found below the field; leaving typed state')
        return
    _, btn, cc = candidates[0]
    print(f'  tapping button {(btn["text"] or btn["desc"])[:40]!r} at {cc}')
    tap(*cc)
    time.sleep(4)
    shot(f'{label}_02_aftertap')
    dump(f'{label}_02_aftertap')
    time.sleep(12)
    shot(f'{label}_03_wait')
    dump(f'{label}_03_wait')


def main():
    adb('logcat', '-c')
    adb('shell', 'pm', 'clear', PKG)
    adb('shell', 'monkey', '-p', PKG, '-c', 'android.intent.category.LAUNCHER', '1')
    time.sleep(10)
    shot('00_launch')
    nodes = dump('00_launch')
    field = first_field(nodes)
    if not field:
        print('no EditText on launch screen; dumping only')
    else:
        attempt('yt', 'https://www.youtube.com/watch?v=dQw4w9WgXcQ', field, clickables(nodes))
        nodes2 = dump('after_yt')
        field2 = first_field(nodes2) or field
        attempt('mp4', 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4', field2, clickables(nodes2))
    log = adb('logcat', '-d', '-v', 'time')
    with open(os.path.join(OUT, 'logcat.txt'), 'w') as f:
        f.write(log)
    interesting = [l for l in log.splitlines() if any(k in l for k in ('flutter', 'JoeTube', 'joetube', 'Download', 'download', 'Exception', 'Error', 'error'))]
    with open(os.path.join(OUT, 'logcat-filtered.txt'), 'w') as f:
        f.write('\n'.join(interesting[-400:]))
    print(f'[logcat] {len(log.splitlines())} lines, {len(interesting)} interesting')


if __name__ == '__main__':
    main()
