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

# A screenshot is only evidence when the screen has actually drawn. The launch
# splash is a near-empty image, so the walk waits until the UI dump shows real
# content before it captures.
shot() {
  local tries=0
  while [ "$tries" -lt 6 ]; do
    adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
    local texts
    texts=$(adb shell cat /sdcard/ui.xml 2>/dev/null | grep -o 'text="[^"]\+"' | wc -l)
    if [ "${texts:-0}" -ge 3 ]; then
      break
    fi
    echo "waiting for content before $1 (texts=$texts)"
    sleep 2
    tries=$((tries + 1))
  done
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
# Wait until the app owns the focused window. Taps sent before it draws its
# first frame make Android blame the app for an input timeout and kill it, so
# every relaunch waits here instead of sleeping a fixed number of seconds.
wait_for_app() {
  local i=0
  while [ "$i" -lt 60 ]; do
    if adb shell dumpsys window 2>/dev/null | grep -q "mCurrentFocus.*joetube"; then
      return 0
    fi
    sleep 1
    i=$((i + 1))
  done
  echo "the app never took focus within 60s"
  return 1
}

ensure_app() {
  if ! adb shell dumpsys window 2>/dev/null | grep -q "mCurrentFocus.*joetube"; then
    echo "the app is not in front, relaunching"
    adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1
    wait_for_app || true
    sleep 3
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
# The reference document is drawn at 360dp wide. 1080x1920 at 480dpi is exactly
# 360x640dp, so a reviewer can measure our screens against it in dp without
# rescaling anything.
adb shell wm size 1080x1920
adb shell wm density 480
sleep 4
{
  echo "model: $(adb shell getprop ro.product.model | tr -d '\r')"
  echo "device: $(adb shell getprop ro.product.device | tr -d '\r')"
  echo "android: $(adb shell getprop ro.build.version.release | tr -d '\r')"
  echo "wm size: $(adb shell wm size | tr -d '\r')"
  echo "wm density: $(adb shell wm density | tr -d '\r')"
} | tee "$OUT/device.txt"
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_VIDEO 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_AUDIO 2>/dev/null || true

say "launch"
adb shell am start -W -n "$PKG/com.joetube.app.MainActivity" | tee "$OUT/cold_start.txt" || true
wait_for_app || true
sleep 20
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
# The session row and the update row live below the fold: scroll once so the
# evidence covers them, not only the top of the screen.
adb shell input swipe 160 500 160 200 300
sleep 2
shot 08b_settings_scrolled
adb shell input swipe 160 500 160 200 300
sleep 2
shot 08c_settings_more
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

say "download one item for real, then prove the player and the mini player"
go "بحث"
tap "ابحث"
for i in $(seq 1 12); do adb shell input keyevent KEYCODE_DEL > /dev/null 2>&1; done
adb shell input text "quran"
adb shell input keyevent KEYCODE_ENTER
sleep 20
shot 15_search_before_download
# The row's download button carries the plain "تنزيل" tooltip, and the bottom bar
# has "التنزيلات", so match the exact label inside the list area only.
python3 .github/scripts/tap_text.py "تنزيل" --exact --min-y 380 --max-y 600 \
  || python3 .github/scripts/tap_text.py "تنزيل الصوت" --exact --min-y 380 --max-y 600 \
  || echo "MISS quick download"
sleep 8
shot 16_download_started
go "التنزيلات"
sleep 6
shot 17_downloads_active
for i in $(seq 1 8); do sleep 15; done
go "التنزيلات"
sleep 5
shot 18_downloads_after_wait
# Open the first row of the list: that is the item that was just downloaded.
adb shell input tap 160 430
sleep 8
shot 19_player_from_downloads
adb shell input keyevent KEYCODE_BACK
sleep 4
shot 20_mini_player
go "المكتبة"
sleep 4
shot 21_library_after_download

say "play a real video through a link, so the player and the mini player are proven"
ensure_app
# Typing a URL into the Flutter text field is unreliable on the emulator's
# key map, so the link arrives the way a shared link does: a VIEW intent.
adb shell am start -n "$PKG/com.joetube.app.MainActivity" \
  -a android.intent.action.VIEW -d "https://download.samplelib.com/mp4/sample-30s.mp4"
sleep 14
shot 22_player_from_link
adb shell input keyevent KEYCODE_BACK
sleep 5
shot 23_mini_player_after_play
go "الرئيسية"
sleep 3
shot 24_home_with_mini_player

say "import a local file so the library player and the mini player are proven"
ffmpeg -hide_banner -loglevel error -f lavfi -i "testsrc=size=320x240:rate=15:duration=20" \
  -c:v libx264 -pix_fmt yuv420p -y /tmp/sample.mp4 > /dev/null 2>&1 || true
adb shell mkdir -p /sdcard/Movies /sdcard/Download
adb push /tmp/sample.mp4 /sdcard/Movies/sample.mp4 > /dev/null 2>&1 || true
adb push /tmp/sample.mp4 /sdcard/Download/sample.mp4 > /dev/null 2>&1 || true
for f in /sdcard/Movies/sample.mp4 /sdcard/Download/sample.mp4; do
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE \
    -d "file://$f" > /dev/null 2>&1 || true
done
sleep 5
ensure_app
go "المكتبة"
sleep 3
tap "استورد ملفات"
sleep 8
shot 25_import_picker
# The picker opens on "Recent", which is empty on a fresh emulator: the video
# filter and then the Downloads folder are the two places the file can be.
python3 .github/scripts/tap_text.py "Videos" || echo "MISS videos filter"
sleep 4
shot 26_picker_videos
if ! python3 .github/scripts/tap_text.py "sample"; then
  adb shell input tap 28 47
  sleep 2
  python3 .github/scripts/tap_text.py "Downloads" || echo "MISS downloads folder"
  sleep 3
  python3 .github/scripts/tap_text.py "sample" || echo "MISS import file"
fi
sleep 10
shot 26_after_import
python3 .github/scripts/tap_text.py "sample" || echo "MISS library row"
sleep 8
shot 27_library_player
adb shell input keyevent KEYCODE_BACK
sleep 4
shot 28_mini_player

say "notifications: a real one on the shade, not a claim"
# The system's own record of posted notifications, not the app's word for it.
notif_count() {
  adb shell dumpsys notification --noredact 2>/dev/null | grep -ci "com.joetube" || true
}
echo "joetube notification records before: $(notif_count)"
if [ "$(notif_count)" -eq 0 ]; then
  say "no notification yet: download one short item to make the system post one"
  go "بحث"
  tap "ابحث"
  for i in $(seq 1 12); do adb shell input keyevent KEYCODE_DEL > /dev/null 2>&1; done
  adb shell input text "quran"
  adb shell input keyevent KEYCODE_ENTER
  sleep 18
  python3 .github/scripts/tap_text.py "تنزيل" --exact --min-y 380 --max-y 600 \
    || python3 .github/scripts/tap_text.py "تنزيل الصوت" --exact --min-y 380 --max-y 600 \
    || echo "MISS quick download for the notification"
  for i in $(seq 1 10); do
    sleep 6
    [ "$(notif_count)" -gt 0 ] && break
  done
fi
echo "joetube notification records: $(notif_count)"
adb shell dumpsys notification --noredact 2>/dev/null | grep -i "com.joetube" | head -12 || true
adb shell cmd statusbar expand-notifications || true
sleep 5
shot 29_notifications
adb shell cmd statusbar collapse || true
sleep 2

say "the YouTube sign-in door the failure message names"
go "الإعدادات"
sleep 3
for i in $(seq 1 6); do adb shell input swipe 540 1400 540 400 300; sleep 1; done
sleep 2
python3 .github/scripts/tap_text.py "جلسة يوتيوب" || echo "MISS the YouTube session row"
sleep 8
shot 30_youtube_login
adb shell input keyevent KEYCODE_BACK
sleep 3
go "الرئيسية"
sleep 3
shot 31_home_light
say "logcat"
adb logcat -d > "$OUT/logcat.txt" 2>/dev/null || true
grep -iE "FATAL|ANR in|E/AndroidRuntime" "$OUT/logcat.txt" | head -40 || true
echo "walk done"
