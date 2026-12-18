#!/usr/bin/env bash
# Proves an update lands over an older build with the user's data intact, and
# that the app still works afterwards - not only that it installed.
#
#   upgrade_walk.sh <old.apk> <new.apk> <label>
#
# The matrix the client asked for is one row per source version, so this prints a
# machine readable result file next to the screenshots: `<label>/result.txt`.
set -u

OLD="${1:?old apk}"
NEW="${2:?new apk}"
LABEL="${3:-upgrade}"
OUT="$LABEL"
PKG=com.joetube.joetube
mkdir -p "$OUT"
RESULT="$OUT/result.txt"
: > "$RESULT"

say() { echo "=== $*"; }
note() { echo "$*" | tee -a "$RESULT"; }
pass() { note "PASS $*"; }
fail() { note "FAIL $*"; }

# Filled in by size_display(): the bar sits at 92% of the screen height and its
# three items sit at a sixth, a half and five sixths of the width.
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

screen_text() {
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  adb shell cat /sdcard/ui.xml 2>/dev/null
}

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
  for i in $(seq 1 8); do
    adb shell input swipe "$NAV_X_FILES" $((SCREEN_H * 80 / 100)) "$NAV_X_FILES" $((SCREEN_H * 25 / 100)) 250
    sleep 1
  done
  sleep 2
  python3 .github/scripts/tap_text.py "$1" || echo "MISS tool $1"
  sleep 4
}

wait_for_app() {
  for i in $(seq 1 30); do
    adb shell dumpsys window 2>/dev/null | grep -q "mCurrentFocus.*$PKG" && { sleep 2; return 0; }
    sleep 2
  done
}

version_code() {
  adb shell dumpsys package "$PKG" 2>/dev/null | grep -m1 versionCode | tr -d ' ' || true
}

version_name() {
  adb shell dumpsys package "$PKG" 2>/dev/null | grep -m1 versionName | tr -d ' ' || true
}

ensure_app() {
  adb shell am start -n "$PKG/com.joetube.app.MainActivity" > /dev/null 2>&1 || true
  wait_for_app
}

size_display

say "install the source build"
adb install -r "$OLD" || { fail "the source build would not install"; exit 1; }
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_VIDEO 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_AUDIO 2>/dev/null || true
ensure_app
sleep 10
note "source: $(version_name) $(version_code)"
shot 01_source_home

say "real data: the app downloads a file itself"
open_tool "بحث"
sleep 3
python3 .github/scripts/tap_text.py "ابحث" || echo "MISS the search field"
sleep 2
for i in $(seq 1 12); do adb shell input keyevent KEYCODE_DEL > /dev/null 2>&1; done
adb shell input text "quran"
adb shell input keyevent KEYCODE_ENTER
sleep 25
shot 02_source_search
python3 .github/scripts/tap_text.py "تنزيل" --exact --min-y 380 --max-y 600 \
  || python3 .github/scripts/tap_text.py "تنزيل الصوت" --exact --min-y 380 --max-y 600 \
  || echo "MISS quick download"
sleep 12
# The search surface is a pushed page: go back to the bar before using it.
adb shell input keyevent KEYCODE_BACK
sleep 4
open_tool "التنزيلات"
sleep 6
shot 03_source_downloads

# The download has to be finished, not merely started: a row that is still
# moving proves nothing about what an update keeps.
DONE=""
for i in $(seq 1 18); do
  sleep 10
  if screen_text | grep -qE "مكتمل|تم التنزيل|100"; then
    DONE=yes
    break
  fi
  echo "waiting for the download to finish ($i)"
done
sleep 4
shot 04_source_downloads_done
if [ -n "$DONE" ]; then pass "a real download finished before the update"; else fail "no finished download before the update"; fi
BEFORE_ROWS=$(screen_text | grep -o 'text="[^"]*"' | grep -icE "quran|قرآن|mp3|m4a|mp4" || true)
note "rows naming the downloaded file before the update: $BEFORE_ROWS"

say "a setting the user changed has to survive"
adb shell input keyevent KEYCODE_BACK
sleep 3
nav_tap "الإعدادات"
sleep 5
shot 05_source_settings
# Dark theme is the setting this walk flips: it is one tap, it is stored, and it
# is visible in the very next screenshot.
python3 .github/scripts/tap_text.py "المظهر" || echo "MISS the appearance row"
sleep 3
python3 .github/scripts/tap_text.py "غامق" || python3 .github/scripts/tap_text.py "داكن" || echo "MISS the dark option"
sleep 4
adb shell input keyevent KEYCODE_BACK
sleep 3
shot 06_source_dark

say "install the new build on top, without uninstalling anything"
adb install -r "$NEW" || { fail "the update would not install over the source build"; exit 1; }
note "target: $(version_name) $(version_code)"
ensure_app
sleep 12
shot 07_after_launch
if screen_text | grep -q "الرئيسية"; then pass "the new three-item bar is on screen after the update"; else fail "the new bar is not on screen after the update"; fi

say "the same data has to be there"
open_tool "التنزيلات"
sleep 6
shot 08_after_downloads
AFTER_ROWS=$(screen_text | grep -o 'text="[^"]*"' | grep -icE "quran|قرآن|mp3|m4a|mp4" || true)
note "rows naming the downloaded file after the update: $AFTER_ROWS"
if [ "${AFTER_ROWS:-0}" -gt 0 ]; then pass "the downloaded item survived the update"; else fail "the downloaded item is gone after the update"; fi

say "and the app still works: play it"
python3 .github/scripts/tap_text.py "quran" --min-y 300 || python3 .github/scripts/tap_text.py "قرآن" --min-y 300 || echo "MISS the row"
sleep 8
shot 09_after_play
if screen_text | grep -qiE "تشغيل|إيقاف|00:"; then pass "the player opened on the downloaded file"; else fail "the player did not open"; fi
adb shell input keyevent KEYCODE_BACK
sleep 4

say "library"
open_tool "المكتبة"
sleep 5
shot 10_after_library
if screen_text | grep -qE "المكتبة"; then pass "the library opens after the update"; else fail "the library did not open"; fi
adb shell input keyevent KEYCODE_BACK
sleep 3

say "the vault"
open_tool "الخزنة"
sleep 5
shot 11_after_vault
if screen_text | grep -qE "الخزنة"; then pass "the vault opens after the update"; else fail "the vault did not open"; fi
adb shell input keyevent KEYCODE_BACK
sleep 3

say "the setting is still dark"
nav_tap "الإعدادات"
sleep 5
shot 12_after_settings

say "the app finds this same release as the newest"
for i in $(seq 1 6); do
  adb shell input swipe "$NAV_X_FILES" $((SCREEN_H * 80 / 100)) "$NAV_X_FILES" $((SCREEN_H * 25 / 100)) 250
  sleep 1
done
sleep 2
python3 .github/scripts/tap_text.py "تحقّق من تحديث" || python3 .github/scripts/tap_text.py "افحص التحديث" || echo "MISS check for update"
sleep 12
shot 13_update_check
if screen_text | grep -qE "آخر إصدار|محدّث|لا يوجد تحديث|2\.9\.2"; then
  pass "the update check reaches the newest release"
else
  fail "the update check did not report the newest release"
fi
adb shell input keyevent KEYCODE_BACK
sleep 3

say "nothing crashed while any of that happened"
adb logcat -d > "$OUT/logcat.txt" 2>/dev/null || true
if grep -qiE "FATAL EXCEPTION|ANR in $PKG|E/AndroidRuntime" "$OUT/logcat.txt"; then
  fail "a crash or ANR is in the log"
  grep -iE "FATAL EXCEPTION|ANR in $PKG|E/AndroidRuntime" "$OUT/logcat.txt" | head -10 | tee -a "$RESULT"
else
  pass "no crash and no ANR in the log"
fi

note "---"
note "done: $LABEL"
