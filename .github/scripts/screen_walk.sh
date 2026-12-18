#!/usr/bin/env bash
# Opens every screen the user was promised on a booted emulator and keeps one
# screenshot per screen. Run by .github/workflows/screen-walk.yml, which passes
# the APK path and the output folder.
#
# The emulator runner executes each line of its `script:` in its own shell, so
# the whole walk lives in this file and the workflow calls it once.
set -u

APK="${1:-app.apk}"
OUT="${2:-shots}"
PKG=com.joetube.joetube
mkdir -p "$OUT"

say() { echo "=== $*"; }

shot() {
  adb exec-out screencap -p > "$OUT/$1.png"
  echo "shot $1: $(stat -c%s "$OUT/$1.png") bytes"
}

# Tap a widget by its visible text or content description. Returns 3 when the
# label is not on screen, which is logged and does not stop the walk.
tap() {
  python3 .github/scripts/tap_text.py "$1" || echo "MISS $1"
  sleep 3
}

open_drawer() {
  # The drawer button is Flutter's own leading icon, so its label is the Arabic
  # Material translation, not the English one. Try both, then the position: in an
  # RTL layout the hamburger sits at the right end of the app bar.
  python3 .github/scripts/tap_text.py "Open navigation menu" > /dev/null 2>&1 && { sleep 2; return 0; }
  python3 .github/scripts/tap_text.py "افتح قائمة التنقل" > /dev/null 2>&1 && { sleep 2; return 0; }
  adb shell input tap 287 52
  sleep 2
}

# Go to a destination by its label: the bottom bar first, then the drawer, and
# the drawer is scrolled once because it lists more items than fit on screen.
# Bring the app back if a stray tap left it: BACK on a root screen closes it.
ensure_app() {
  if ! adb shell dumpsys window 2>/dev/null | grep -q "mCurrentFocus.*joetube"; then
    echo "the app is not in front, relaunching"
    adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1
    sleep 8
  fi
}

go() {
  ensure_app
  if python3 .github/scripts/tap_text.py "$1" > /dev/null 2>&1; then
    sleep 3
    return 0
  fi
  open_drawer
  if python3 .github/scripts/tap_text.py "$1" > /dev/null 2>&1; then
    sleep 3
    return 0
  fi
  adb shell input swipe 160 500 160 200 300
  sleep 2
  python3 .github/scripts/tap_text.py "$1" || echo "MISS $1"
  sleep 3
}

say "install"
adb install -r "$APK"
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_VIDEO 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_AUDIO 2>/dev/null || true

say "launch"
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1
sleep 25
shot 01_home

for pair in "02_search:بحث" "03_library:المكتبة" "04_downloads:التنزيلات" "05_audio:مركز الصوت" "06_reels:ريلز" "07_storage:التخزين" "11_vault:الخزنة" "12_battery:البطارية" "13_cleaner:المنظف"; do
  name="${pair%%:*}"
  label="${pair#*:}"
  go "$label"
  shot "$name"
  go "الرئيسية"
done

say "browser from a home site tile"
open_drawer
tap "الرئيسية"
tap "YouTube"
sleep 8
shot 14_browser
adb shell input keyevent KEYCODE_BACK
sleep 2

say "settings"
go "الإعدادات"
shot 08_settings
tap "تحقّق من تحديث"
shot 09_update_check
adb shell input keyevent KEYCODE_BACK
sleep 1

say "search"
go "بحث"
tap "ابحث"
adb shell input text "quran"
adb shell input keyevent KEYCODE_ENTER
sleep 15
shot 10_search_results

say "audio: play a sample so the player and the mini player get proven"
ffmpeg -hide_banner -loglevel error -f lavfi -i "sine=frequency=440:duration=20" \
  -metadata title="Sample Song" -metadata artist="Joe Tube" \
  -codec:a libmp3lame -q:a 6 /tmp/sample.mp3 > /dev/null 2>&1 || true
adb shell mkdir -p /sdcard/Music
adb push /tmp/sample.mp3 /sdcard/Music/sample.mp3 > /dev/null 2>&1 || true
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE \
  -d file:///sdcard/Music/sample.mp3 > /dev/null 2>&1 || true
adb shell content call --uri content://media --method scan_volume --arg external_primary > /dev/null 2>&1 || true
sleep 8
go "مركز الصوت"
shot 15_audio_with_file
tap "sample"
sleep 5
shot 16_now_playing
adb shell input keyevent KEYCODE_BACK
sleep 4
shot 17_mini_player

say "logcat"
adb logcat -d > "$OUT/logcat.txt" 2>/dev/null || true
grep -iE "FATAL|ANR in|E/AndroidRuntime" "$OUT/logcat.txt" | head -40 || true
echo "walk done"
