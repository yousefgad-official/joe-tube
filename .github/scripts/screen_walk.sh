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
  tap "Open navigation menu" || true
  sleep 1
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

for pair in "02_search:بحث" "03_library:المكتبة" "04_downloads:التنزيلات" "05_audio:الصوتيات" "06_reels:ريلز" "07_storage:التخزين" "11_vault:الخزنة" "12_battery:البطارية" "13_cleaner:المنظف"; do
  name="${pair%%:*}"
  label="${pair#*:}"
  open_drawer
  tap "$label"
  shot "$name"
  # Back to the home tab through the drawer: BACK can leave the app or land on a
  # full-screen player, and then every later screenshot is the wrong screen.
  open_drawer
  tap "الرئيسية"
  sleep 2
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
open_drawer
tap "الإعدادات"
shot 08_settings
tap "تحقّق من تحديث"
shot 09_update_check
adb shell input keyevent KEYCODE_BACK
sleep 1

say "search"
open_drawer
tap "بحث"
tap "ابحث"
adb shell input text "quran"
adb shell input keyevent KEYCODE_ENTER
sleep 15
shot 10_search_results

say "logcat"
adb logcat -d > "$OUT/logcat.txt" 2>/dev/null || true
grep -iE "FATAL|ANR in|E/AndroidRuntime" "$OUT/logcat.txt" | head -40 || true
echo "walk done"
