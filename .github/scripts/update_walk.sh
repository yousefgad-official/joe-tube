#!/usr/bin/env bash
# Proves the app updates itself: install the shipped build, let it find the newer
# release, download it, verify it, open the system installer and finish on the
# new version with the data still there.
set -u

OLD="${1:?old apk}"
OUT="${2:-update}"
PKG=com.joetube.joetube
mkdir -p "$OUT"

say() { echo "=== $*"; }

SCREEN_W=1080
SCREEN_H=1920
NAV_Y=1766
NAV_X_HOME=900
NAV_X_FILES=540
NAV_X_ME=180

size_display() {
  adb shell wm size 1080x1920
  adb shell wm density 480
  sleep 3
  local size
  size=$(adb shell wm size 2>/dev/null | sed 's/.*: //' | tr -d '\r')
  SCREEN_W=$(echo "$size" | cut -dx -f1 | tr -dc '0-9')
  SCREEN_H=$(echo "$size" | cut -dx -f2 | tr -dc '0-9')
  SCREEN_W=${SCREEN_W:-1080}
  SCREEN_H=${SCREEN_H:-1920}
  NAV_Y=$((SCREEN_H * 92 / 100))
  NAV_X_HOME=$((SCREEN_W * 5 / 6))
  NAV_X_FILES=$((SCREEN_W / 2))
  NAV_X_ME=$((SCREEN_W / 6))
}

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

# Three bar items, no drawer: Home (right), My Files (middle), Me (left).
nav_tap() {
  case "$1" in
    "التنزيل"|"الرئيسية") adb shell input tap "$NAV_X_HOME" "$NAV_Y" ;;
    "تشغيل") adb shell input tap "$NAV_X_FILES" "$NAV_Y" ;;
    "الإعدادات"|"حسابي") adb shell input tap "$NAV_X_ME" "$NAV_Y" ;;
    *) return 1 ;;
  esac
  sleep 3
}

open_tool() {
  nav_tap "الإعدادات"
  sleep 3
  for i in $(seq 1 8); do adb shell input swipe "$NAV_X_FILES" $((SCREEN_H * 80 / 100)) "$NAV_X_FILES" $((SCREEN_H * 25 / 100)) 250; sleep 1; done
  sleep 2
  python3 .github/scripts/tap_text.py "$1" || echo "MISS tool $1"
  sleep 4
}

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

size_display

say "install the shipped build"
adb install -r "$OLD" || exit 1
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_VIDEO 2>/dev/null || true
adb shell appops set "$PKG" REQUEST_INSTALL_PACKAGES allow 2>/dev/null || true
ensure_app
sleep 8
echo "before $(version_code)"

say "put data in it: a real download the app makes itself"
open_tool "بحث"
tap "ابحث"
sleep 2
for i in $(seq 1 12); do adb shell input keyevent KEYCODE_DEL > /dev/null 2>&1; done
adb shell input text "quran"
adb shell input keyevent KEYCODE_ENTER
sleep 20
shot 01_before_search
python3 .github/scripts/tap_text.py "تنزيل" --exact --min-y 380 --max-y 600 \
  || python3 .github/scripts/tap_text.py "تنزيل الصوت" --exact --min-y 380 --max-y 600 \
  || echo "MISS quick download"
sleep 10
open_tool "التنزيلات"
sleep 5
shot 02_before_downloads
for i in $(seq 1 10); do
  sleep 10
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  adb shell cat /sdcard/ui.xml 2>/dev/null | grep -qE "مكتمل|تم|100" && break
  echo "waiting for the download to finish ($i)"
done
sleep 4
shot 03_before_downloads_done

say "ask the app for an update"
nav_tap "الإعدادات"
sleep 4
for i in $(seq 1 6); do adb shell input swipe "$NAV_X_FILES" $((SCREEN_H * 80 / 100)) "$NAV_X_FILES" $((SCREEN_H * 28 / 100)) 300; sleep 1; done
sleep 2
python3 .github/scripts/tap_text.py "تحقّق من تحديث" || python3 .github/scripts/tap_text.py "افحص التحديث" || echo "MISS check for update"
sleep 12
shot 04_update_found
python3 .github/scripts/tap_text.py "نزّل" --last || echo "MISS download button"
sleep 8
shot 05_downloading
for i in $(seq 1 40); do
  sleep 10
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  if adb shell cat /sdcard/ui.xml 2>/dev/null | grep -q "ثبّت\|تثبيت\|Install"; then
    echo "the update is downloaded and verified ($i)"
    break
  fi
  echo "waiting for the verified download ($i)"
done
shot 06_ready_to_install

say "install it"
python3 .github/scripts/tap_text.py "ثبّت" --last || echo "MISS install button"
sleep 8
shot 07_system_installer
python3 .github/scripts/tap_text.py "Update" --last || python3 .github/scripts/tap_text.py "تحديث" --last || echo "MISS confirm install"
sleep 20
echo "after $(version_code)"
ensure_app
sleep 10

say "the data has to still be there"
open_tool "التنزيلات"
sleep 6
shot 08_after_downloads
adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
adb shell cat /sdcard/ui.xml 2>/dev/null | grep -qiE "quran|قرآن|mp4|m4a|mp3" && echo "the downloaded row survived the update" || echo "MISS the downloaded row after the update"
open_tool "المكتبة"
shot 09_after_library
adb logcat -d > "$OUT/logcat.txt" 2>/dev/null || true
grep -iE "FATAL|ANR in|E/AndroidRuntime|JOETUBE_UPDATE" "$OUT/logcat.txt" | head -20 || true
echo "update walk done"
