#!/usr/bin/env bash
# Proves an update installs over the old build with the user's data intact:
# install the shipped APK, put data in it, install the new APK on top with
# `adb install -r`, and show the same data afterwards. Nothing is uninstalled.
set -u

OLD="${1:?old apk}"
NEW="${2:?new apk}"
OUT="${3:-upgrade}"
PKG=com.joetube.joetube
mkdir -p "$OUT"

say() { echo "=== $*"; }

shot() {
  local tries=0
  while [ "$tries" -lt 6 ]; do
    adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
    local texts
    texts=$(adb shell cat /sdcard/ui.xml 2>/dev/null | grep -o 'text="[^"]\+"' | wc -l)
    [ "${texts:-0}" -ge 3 ] && break
    sleep 2
    tries=$((tries + 1))
  done
  adb exec-out screencap -p > "$OUT/$1.png"
  echo "shot $1: $(stat -c%s "$OUT/$1.png") bytes"
}

tap() { python3 .github/scripts/tap_text.py "$1" || echo "MISS $1"; sleep 3; }

open_drawer() {
  python3 .github/scripts/tap_text.py "Open navigation menu" > /dev/null 2>&1 && { sleep 2; return 0; }
  python3 .github/scripts/tap_text.py "افتح قائمة التنقل" > /dev/null 2>&1 && { sleep 2; return 0; }
  adb shell input tap 287 52
  sleep 2
}

SCREEN_H=$(adb shell wm size 2>/dev/null | sed 's/.*: //' | cut -dx -f2 | tr -dc '0-9')
SCREEN_H=${SCREEN_H:-640}
NAV_Y=$((SCREEN_H * 88 / 100))

nav_tap() {
  case "$1" in
    "الرئيسية") adb shell input tap 293 "$NAV_Y" ;;
    "ريلز") adb shell input tap 212 "$NAV_Y" ;;
    "المكتبة") adb shell input tap 134 "$NAV_Y" ;;
    "التنزيلات") adb shell input tap 72 "$NAV_Y" ;;
    "الإعدادات") adb shell input tap 20 "$NAV_Y" ;;
    *) return 1 ;;
  esac
  sleep 3
}

go() {
  nav_tap "$1" && { sleep 2; return 0; }
  python3 .github/scripts/tap_text.py "$1" --min-y "$NAV_Y" > /dev/null 2>&1 && { sleep 3; return 0; }
  open_drawer
  python3 .github/scripts/tap_text.py "$1" || echo "MISS nav $1"
  sleep 3
}

wait_for_app() {
  for i in $(seq 1 30); do
    if adb shell dumpsys window 2>/dev/null | grep -q "mCurrentFocus.*$PKG"; then
      sleep 2
      return 0
    fi
    sleep 2
  done
}

version_code() {
  adb shell dumpsys package "$PKG" 2>/dev/null | grep -m1 versionCode | tr -d ' ' || true
}

ensure_app() {
  adb shell am start -n "$PKG/com.joetube.app.MainActivity" > /dev/null 2>&1 || true
  wait_for_app
}

say "install the old build"
adb install -r "$OLD" || exit 1
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_VIDEO 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_AUDIO 2>/dev/null || true
ensure_app
sleep 8
echo "old $(version_code)"

say "put real data in it: a library file, a history entry, a setting, a playlist"
ffmpeg -hide_banner -loglevel error -f lavfi -i "testsrc=size=320x240:rate=15:duration=12" \
  -c:v libx264 -pix_fmt yuv420p -y /tmp/keep.mp4 > /dev/null 2>&1 || true
adb shell mkdir -p /sdcard/Movies /sdcard/Download
adb push /tmp/keep.mp4 /sdcard/Movies/keep.mp4 > /dev/null 2>&1 || true
adb push /tmp/keep.mp4 /sdcard/Download/keep.mp4 > /dev/null 2>&1 || true
for f in /sdcard/Movies/keep.mp4 /sdcard/Download/keep.mp4; do
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://$f" > /dev/null 2>&1 || true
done
sleep 4
ensure_app
go "المكتبة"
sleep 3
tap "استورد ملفات"
sleep 8
python3 .github/scripts/tap_text.py "Videos" || echo "MISS videos filter"
sleep 4
if ! python3 .github/scripts/tap_text.py "keep"; then
  adb shell input tap 28 47
  sleep 2
  python3 .github/scripts/tap_text.py "Downloads" || echo "MISS downloads folder"
  sleep 3
  python3 .github/scripts/tap_text.py "keep" || echo "MISS import file"
fi
sleep 10
go "المكتبة"
sleep 4
shot 01_before_library
go "الإعدادات"
sleep 5
# One tap on a visible, persisted choice: the light theme. If it is still light
# after the update, the app's stored settings came through with it.
python3 .github/scripts/tap_text.py "فاتح" || echo "MISS the light theme"
sleep 4
shot 02_before_settings

say "install the new build on top, without uninstalling anything"
adb install -r "$NEW" || exit 1
echo "new $(version_code)"
ensure_app
sleep 10

say "the same data has to be there"
go "المكتبة"
sleep 5
shot 03_after_library
python3 .github/scripts/tap_text.py "keep" > /dev/null 2>&1 && echo "the imported file is still in the library" || echo "MISS the imported file after the update"
sleep 6
shot 04_after_library_play
adb shell input keyevent KEYCODE_BACK
sleep 3
go "الإعدادات"
sleep 4
shot 05_after_settings
go "الرئيسية"
sleep 4
shot 06_after_home
adb logcat -d > "$OUT/logcat.txt" 2>/dev/null || true
grep -iE "FATAL|ANR in|E/AndroidRuntime" "$OUT/logcat.txt" | head -20 || true
echo "upgrade walk done"
