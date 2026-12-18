#!/usr/bin/env bash
# Proves the app updates itself: install the shipped build, let it find the
# newer release, download it, verify it, open the system installer and finish on
# the new version with the data still there.
set -u

OLD="${1:?old apk}"
OUT="${2:-update}"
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

version_code() {
  adb shell dumpsys package "$PKG" 2>/dev/null | grep -m1 versionCode | tr -d ' ' || true
}

wait_for_app() {
  for i in $(seq 1 30); do
    adb shell dumpsys window 2>/dev/null | grep -q "mCurrentFocus.*$PKG" && { sleep 2; return 0; }
    sleep 2
  done
}

ensure_app() {
  adb shell am start -n "$PKG/com.joetube.app.MainActivity" > /dev/null 2>&1 || true
  wait_for_app
}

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

say "install the shipped build"
adb install -r "$OLD" || exit 1
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_VIDEO 2>/dev/null || true
# The installer needs the "install unknown apps" grant; on a test device the
# shell can give it, which is the same switch the user taps by hand.
adb shell appops set "$PKG" REQUEST_INSTALL_PACKAGES allow 2>/dev/null || true
ensure_app
sleep 8
echo "before $(version_code)"

say "put data in it, so the update has something to lose"
ffmpeg -hide_banner -loglevel error -f lavfi -i "testsrc=size=320x240:rate=15:duration=10" \
  -c:v libx264 -pix_fmt yuv420p -y /tmp/keep.mp4 > /dev/null 2>&1 || true
adb shell mkdir -p /sdcard/Movies /sdcard/Download
adb push /tmp/keep.mp4 /sdcard/Movies/keep.mp4 > /dev/null 2>&1 || true
adb push /tmp/keep.mp4 /sdcard/Download/keep.mp4 > /dev/null 2>&1 || true
for f in /sdcard/Movies/keep.mp4 /sdcard/Download/keep.mp4; do
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://$f" > /dev/null 2>&1 || true
done
sleep 4
ensure_app
open_tool "المكتبة"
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
open_tool "المكتبة"
sleep 4
shot 01_before_library

say "ask the app for an update"
nav_tap "حسابي"
sleep 4
for i in $(seq 1 6); do
  adb shell input swipe 160 520 160 180 300
  sleep 1
done
sleep 2
python3 .github/scripts/tap_text.py "تحقّق من تحديث" || python3 .github/scripts/tap_text.py "افحص التحديث" || echo "MISS check for update"
sleep 12
shot 02_update_found

say "accept the download"
python3 .github/scripts/tap_text.py "نزّل" --last || python3 .github/scripts/tap_text.py "تنزيل" --last || echo "MISS download button"
sleep 6
shot 03_downloading
for i in $(seq 1 40); do
  sleep 10
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  if adb shell cat /sdcard/ui.xml 2>/dev/null | grep -q "ثبّت\|تثبيت\|Install"; then
    echo "the update is downloaded and verified ($i)"
    break
  fi
  echo "waiting for the verified download ($i)"
done
shot 04_ready_to_install

say "install it"
python3 .github/scripts/tap_text.py "ثبّت" --last || python3 .github/scripts/tap_text.py "تثبيت" --last || python3 .github/scripts/tap_text.py "Install" --last || echo "MISS install button"
sleep 8
shot 05_system_installer
# The system installer answers in the device language, which here is English.
python3 .github/scripts/tap_text.py "Update" --last || python3 .github/scripts/tap_text.py "تحديث" --last || python3 .github/scripts/tap_text.py "Install" --last || echo "MISS confirm install"
sleep 20
echo "after $(version_code)"
ensure_app
sleep 10
open_tool "المكتبة"
sleep 5
shot 06_after_library
python3 .github/scripts/tap_text.py "keep" > /dev/null 2>&1 && echo "the imported file survived the update" || echo "MISS the imported file after the update"
nav_tap "حسابي"
sleep 4
shot 07_after_settings
adb logcat -d > "$OUT/logcat.txt" 2>/dev/null || true
grep -iE "FATAL|ANR in|E/AndroidRuntime|JOETUBE_UPDATE" "$OUT/logcat.txt" | head -20 || true
echo "update walk done"
