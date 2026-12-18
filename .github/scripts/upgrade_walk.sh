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

# The bar has three items and there is no drawer any more: Home, My Files, Me.
# Positions are used because they are fixed on this emulator, and the labels are
# tried first in case the layout changes.
nav_tap() {
  case "$1" in
    "الرئيسية") adb shell input tap 267 "$NAV_Y" ;;
    "ملفاتي"|"المكتبة"|"التنزيلات") adb shell input tap 160 "$NAV_Y" ;;
    "حسابي"|"الإعدادات") adb shell input tap 53 "$NAV_Y" ;;
    *) return 1 ;;
  esac
  sleep 3
}

# Reaches a screen that now lives in Settings -> Tools.
open_tool() {
  nav_tap "حسابي"
  sleep 3
  for i in $(seq 1 8); do adb shell input swipe 160 520 160 160 250; sleep 1; done
  sleep 2
  python3 .github/scripts/tap_text.py "$1" || echo "MISS tool $1"
  sleep 4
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

say "put real data in it: a real download, made by the app itself"
# The flow the screen walk already proves: search, then the row's own download
# button. What it leaves behind is a database row and a file the app wrote,
# which is exactly what an update must keep.
ensure_app
open_tool "بحث"
sleep 3
python3 .github/scripts/tap_text.py "ابحث" || echo "MISS the search field"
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
shot 02_before_download_started
nav_tap "ملفاتي"
sleep 5
shot 03_before_downloads
for i in $(seq 1 10); do
  sleep 10
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  adb shell cat /sdcard/ui.xml 2>/dev/null | grep -qE "مكتمل|تم|100" && break
  echo "waiting for the download to finish ($i)"
done
sleep 5
shot 04_before_downloads_done
nav_tap "حسابي"
sleep 5
shot 05_before_settings

say "install the new build on top, without uninstalling anything"
adb install -r "$NEW" || exit 1
echo "new $(version_code)"
ensure_app
sleep 10

say "the same data has to be there"
nav_tap "ملفاتي"
sleep 6
shot 06_after_downloads
adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
adb shell cat /sdcard/ui.xml 2>/dev/null | grep -qiE "quran|قرآن|mp4|m4a|mp3" && echo "the downloaded row survived the update" || echo "MISS the downloaded row after the update"
open_tool "المكتبة"
sleep 5
shot 07_after_library
adb shell input keyevent KEYCODE_BACK
sleep 3
nav_tap "حسابي"
sleep 4
shot 08_after_settings
adb logcat -d > "$OUT/logcat.txt" 2>/dev/null || true
grep -iE "FATAL|ANR in|E/AndroidRuntime" "$OUT/logcat.txt" | head -20 || true
echo "upgrade walk done"
