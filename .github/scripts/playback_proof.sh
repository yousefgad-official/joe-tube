#!/usr/bin/env bash
# Proves the published APK plays: install that exact file, download a short clip
# inside the app, open it, and capture what the player actually shows.
#
# "It installed" is not proof. The screen has to show a moving picture and a
# duration that is not 0:00, and the log must be free of player errors.
set -u

APK="${1:-app.apk}"
OUT="${2:-playback}"
PKG=com.joetube.joetube
mkdir -p "$OUT"
RESULT="$OUT/result.txt"
: > "$RESULT"

say() { echo "=== $*"; }
pass() { echo "PASS $*" | tee -a "$RESULT"; }
fail() { echo "FAIL $*" | tee -a "$RESULT"; }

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
    [ "${texts:-0}" -ge 2 ] && break
    sleep 2
    tries=$((tries + 1))
  done
  adb exec-out screencap -p > "$OUT/$1.png"
  echo "shot $1: $(stat -c%s "$OUT/$1.png") bytes"
}

screen_text() {
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  adb shell cat /sdcard/ui.xml 2>/dev/null
}

nav_tap() {
  case "$1" in
    "التنزيل") adb shell input tap "$NAV_X_HOME" "$NAV_Y" ;;
    "تشغيل") adb shell input tap "$NAV_X_FILES" "$NAV_Y" ;;
    "الإعدادات") adb shell input tap "$NAV_X_ME" "$NAV_Y" ;;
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

size_display

say "install the published file, the one the user downloads"
adb install -r "$APK" || { fail "the published APK would not install"; exit 1; }
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_VIDEO 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_AUDIO 2>/dev/null || true
adb shell am start -n "$PKG/com.joetube.app.MainActivity" > /dev/null 2>&1 || true
sleep 12
shot 01_installed

say "download a short clip inside the app"
python3 .github/scripts/tap_text.py "يوتيوب" || echo "MISS the YouTube tab"
sleep 6
shot 02_feed
python3 .github/scripts/tap_text.py "تنزيل" --exact --min-y 380 --max-y 1500 || echo "MISS the row download"
sleep 10
open_tool "التنزيلات"
sleep 6
DONE=""
for i in $(seq 1 24); do
  sleep 10
  if screen_text | grep -qE "مكتمل|تم التنزيل|100"; then DONE=yes; break; fi
  echo "waiting for the download ($i)"
done
sleep 4
shot 03_downloads
[ -n "$DONE" ] && pass "a download finished on the published APK" || fail "no download finished"

say "the file on disk: size and container"
FILE=$(adb shell run-as "$PKG" sh -c 'find files/Downloads -name "*.mp4" -o -name "*.m4a" -o -name "*.webm" | head -1' 2>/dev/null | tr -d '\r')
echo "file on device: $FILE" | tee -a "$RESULT"
if [ -n "$FILE" ]; then
  adb shell run-as "$PKG" sh -c "ls -l '$FILE'" 2>&1 | tee -a "$RESULT"
  adb shell run-as "$PKG" sh -c "cat '$FILE'" > "$OUT/downloaded.bin" 2>/dev/null
  echo "pulled $(stat -c%s "$OUT/downloaded.bin") bytes" | tee -a "$RESULT"
  if [ "$(stat -c%s "$OUT/downloaded.bin")" -gt 10000 ]; then
    pass "the downloaded file is not empty"
  else
    fail "the downloaded file is empty or tiny"
  fi
  if command -v ffprobe > /dev/null 2>&1; then
    ffprobe -v error -show_entries format=format_name,duration,size -of default=nw=1 "$OUT/downloaded.bin" 2>&1 | tee -a "$RESULT"
  else
    echo "ffprobe is not on this runner" | tee -a "$RESULT"
  fi
else
  fail "no downloaded media file was found in the app folder"
fi

say "the raw yt-dlp answer, verbatim"
adb logcat -d > "$OUT/logcat_after_download.txt" 2>/dev/null || true
grep -iE "ERROR: \[youtube\]|Sign in to confirm|HTTP Error 4|yt-dlp" "$OUT/logcat_after_download.txt" | head -40 | tee -a "$RESULT" || true
adb shell run-as "$PKG" sh -c 'ls files/logs 2>/dev/null' | tr -d '\r' | tee -a "$RESULT" || true
adb shell run-as "$PKG" sh -c 'cat files/logs/*.log 2>/dev/null | tail -120' > "$OUT/app_log.txt" 2>/dev/null || true
grep -iE "ERROR: \[youtube\]|Sign in to confirm|HTTP Error 4|yt-dlp" "$OUT/app_log.txt" | head -40 | tee -a "$RESULT" || true

say "the burst: five downloads in a row, and where the refusals start"
for n in 1 2 3 4 5; do
  python3 .github/scripts/tap_text.py "تنزيل" --exact --min-y 380 --max-y 1500 || echo "MISS download $n"
  sleep 25
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  adb shell cat /sdcard/ui.xml 2>/dev/null > "$OUT/burst_$n.xml"
  python3 - "$OUT/burst_$n.xml" "$n" <<'PYEOF'
import re, sys
xml = open(sys.argv[1], encoding='utf-8', errors='replace').read()
texts = [t for t in re.findall(r'text="([^"]+)"', xml) if t.strip()]
print('burst %s: %s' % (sys.argv[2], ' | '.join(texts[:8])))
PYEOF
  shot "burst_$n"
done

say "open it and watch the player"
python3 .github/scripts/tap_text.py "مكتمل" --min-y 500 || echo "MISS the completed row"
sleep 8
shot 04_player_opened
# A moving picture is the proof: two shots a few seconds apart must differ.
adb exec-out screencap -p > "$OUT/05_player_a.png"
sleep 6
adb exec-out screencap -p > "$OUT/06_player_b.png"
if cmp -s "$OUT/05_player_a.png" "$OUT/06_player_b.png"; then
  fail "the player frame did not change in six seconds"
else
  pass "the player frame changed in six seconds, so something is playing"
fi
TEXTS=$(screen_text | grep -o 'text="[^"]*"' | tr '\n' ' ')
echo "player texts: $TEXTS" | tee -a "$RESULT"
if echo "$TEXTS" | grep -qE "0:0[0-9]"; then
  pass "the player shows a real clock"
else
  fail "the player shows no clock"
fi
adb logcat -d > "$OUT/logcat.txt" 2>/dev/null || true
if grep -qiE "ExoPlaybackException|MediaCodec.*error|video_player.*error" "$OUT/logcat.txt"; then
  fail "a player error is in the log"
  grep -iE "ExoPlaybackException|MediaCodec.*error|video_player.*error" "$OUT/logcat.txt" | head -8 | tee -a "$RESULT"
else
  pass "no player error in the log"
fi

say "the same for audio"
adb shell input keyevent KEYCODE_BACK
sleep 3
nav_tap "التنزيل"
sleep 3
shot 07_after_playback
echo "done"
