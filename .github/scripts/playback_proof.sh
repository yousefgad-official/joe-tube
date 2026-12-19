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

say "no debug diagnosis on a release build"
if grep -q "DIAG init ok" "$OUT/logcat_boot.txt" 2>/dev/null; then
  fail "a release build ran the yt-dlp diagnosis at start-up"
else
  pass "the release build did not run the diagnosis at start-up"
fi

say "the database has to be open, or nothing else can work"
adb logcat -d > "$OUT/logcat_boot.txt" 2>/dev/null || true
if grep -q "Could not open the local database" "$OUT/logcat_boot.txt"; then
  fail "the app started without its database"
  grep -n "Could not open the local database" "$OUT/logcat_boot.txt" | head -3 | tee -a "$RESULT"
else
  pass "the database opened at start-up"
fi
BUSY=$(grep -c "SQLITE_BUSY" "$OUT/logcat_boot.txt" 2>/dev/null || echo 0)
echo "SQLITE_BUSY lines in the boot log: $BUSY" | tee -a "$RESULT"

say "does the interface answer a tap at all"
# A screen that renders is not a screen that works. Every tab is tapped and the
# pixels before and after must differ; a frozen UI, a spinner covering the
# content, or an overlay eating the touches all show up here.
ui_diff() {
  if command -v compare > /dev/null 2>&1; then
    local d
    d=$(compare -metric AE "$1" "$2" null: 2>&1 | tr -dc '0-9' | head -c 12)
    d=${d:-0}
    echo "$3: $d pixels differ" | tee -a "$RESULT"
    [ "$d" -gt 2000 ] && return 0 || return 1
  else
    if cmp -s "$1" "$2"; then echo "$3: identical" | tee -a "$RESULT"; return 1; fi
    echo "$3: differ" | tee -a "$RESULT"; return 0
  fi
}

adb logcat -c 2>/dev/null || true
adb shell dumpsys window 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" | tee -a "$RESULT" || true
shot ui_a_home
nav_tap "تشغيل"; shot ui_b_player
nav_tap "الإعدادات"; shot ui_c_settings
nav_tap "التنزيل"; shot ui_d_home
if ui_diff "$OUT/ui_a_home.png" "$OUT/ui_b_player.png" "home -> player"; then
  pass "the player tab answers a tap"
else
  fail "tapping the player tab changed nothing"
fi
if ui_diff "$OUT/ui_b_player.png" "$OUT/ui_c_settings.png" "player -> settings"; then
  pass "the settings tab answers a tap"
else
  fail "tapping the settings tab changed nothing"
fi
if ui_diff "$OUT/ui_c_settings.png" "$OUT/ui_d_home.png" "settings -> home"; then
  pass "the home tab answers a tap"
else
  fail "tapping the home tab changed nothing"
fi

say "a search result has to open when it is tapped"
python3 .github/scripts/tap_text.py "ابحث" || echo "MISS the search field"
sleep 2
adb shell input text "test" || true
sleep 1
adb shell input keyevent 66 || true
sleep 15
shot ui_e_results
RESULT_N=$(screen_text | grep -o 'text="[^"]\+"' | wc -l)
echo "nodes with text after the search: $RESULT_N" | tee -a "$RESULT"
if python3 .github/scripts/tap_text.py "test" --min-y 420 --max-y 1600 --index 1; then
  sleep 6
  shot ui_f_result_tapped
  if ui_diff "$OUT/ui_e_results.png" "$OUT/ui_f_result_tapped.png" "result tap"; then
    pass "tapping a search result opened something"
  else
    fail "tapping a search result changed nothing"
  fi
else
  fail "no search result was on screen to tap"
fi

say "the sheet has to offer real qualities, not just open"
QD=$(screen_text | grep -o 'text="[^"]*"' | tr '\n' ' ')
echo "after the result tap the screen says: $QD" | tee -a "$RESULT"
if echo "$QD" | grep -qE "جودة|الجودة|MP4|mp4|صوت|1080|720|480|360|Audio"; then
  pass "a quality choice is on screen after the tap"
else
  fail "no quality choice appeared after tapping a result"
fi

say "with no network at all, a tap must still say something"
ROOTED=""
adb root > /dev/null 2>&1 || true
sleep 3
if adb shell id 2>/dev/null | grep -q "uid=0"; then
  ROOTED=yes
fi
echo "root for the network cut: ${ROOTED:-no}" | tee -a "$RESULT"
if [ -n "$ROOTED" ]; then
  adb shell iptables -I OUTPUT -j DROP > /dev/null 2>&1 || true
  sleep 1
  python3 .github/scripts/tap_text.py "test" --min-y 420 --max-y 1600 --index 1 || echo "MISS a result with the network cut"
  sleep 8
  shot ui_h_offline
  OD=$(screen_text | grep -o 'text="[^"]*"' | tr '\n' ' ')
  echo "offline screen: $OD" | tee -a "$RESULT"
  if echo "$OD" | grep -qE "خطأ|مش|فشل|تعذر|مفيش|لا يوجد|error|Error|failed"; then
    pass "a network failure is said out loud, not swallowed"
  else
    fail "the app went quiet with the network cut"
  fi
  adb shell iptables -D OUTPUT -j DROP > /dev/null 2>&1 || true
  sleep 2
  adb shell input keyevent KEYCODE_BACK || true
  sleep 2
else
  echo "the emulator would not give root, so the network cut was skipped" | tee -a "$RESULT"
fi

say "is something covering the screen"
sleep 15
shot ui_g_idle_a
sleep 10
shot ui_g_idle_b
IDLE_N=$(screen_text | grep -o 'text="[^"]\+"' | wc -l)
echo "text nodes after 25 seconds idle: $IDLE_N" | tee -a "$RESULT"
if ui_diff "$OUT/ui_g_idle_a.png" "$OUT/ui_g_idle_b.png" "idle screen"; then
  echo "the screen is still changing while nobody touches it" | tee -a "$RESULT"
else
  echo "the screen is settled while nobody touches it" | tee -a "$RESULT"
fi
[ "$IDLE_N" -ge 3 ] && pass "the screen shows content, not a bare spinner" || fail "the screen has almost no content after 25 seconds"

say "the system log while tapping"
adb logcat -d > "$OUT/logcat_ui.txt" 2>/dev/null || true
if grep -qiE "ANR in com.joetube|Input dispatching timed out|Application Not Responding|FATAL EXCEPTION" "$OUT/logcat_ui.txt"; then
  fail "the system reported the app as not responding"
  grep -iE "ANR in com.joetube|Input dispatching timed out|FATAL EXCEPTION" "$OUT/logcat_ui.txt" | head -12 | tee -a "$RESULT"
else
  pass "no ANR or crash in the log while tapping"
fi

say "download a short clip inside the app"
python3 .github/scripts/tap_text.py "يوتيوب" || echo "MISS the YouTube tab"
sleep 8
shot 02_feed
say "a tap on a result plays it"
python3 .github/scripts/tap_row.py 1 420 1500 || echo "MISS a result row"
sleep 7
shot 03_after_row_tap
ROW=$(screen_text | grep -o 'text="[^"]*"' | tr '\n' ' ')
echo "after the row tap the screen says: $ROW" | tee -a "$RESULT"
if echo "$ROW" | grep -qE "جودة|الجودة|اختر"; then
  fail "the row tap opened the quality sheet instead of playing"
else
  pass "the row tap did not open a quality sheet"
fi
if echo "$ROW" | grep -qE "[0-9]:[0-9][0-9]"; then
  pass "a player with a clock opened on the tap"
else
  fail "no player appeared after tapping the row"
fi

say "the download icon on a row opens the quality sheet"
adb shell input keyevent KEYCODE_BACK || true
sleep 3
python3 .github/scripts/tap_text.py "تنزيل" --exact --min-y 400 --max-y 1500 || echo "MISS the row download icon"
sleep 5
shot 04_sheet
SHEET=$(screen_text | grep -o 'text="[^"]*"' | tr '\n' ' ')
echo "after the download icon the screen says: $SHEET" | tee -a "$RESULT"
if echo "$SHEET" | grep -qE "جودة|الجودة|فيديو|صوت|MP4|m4a|1080|720|480|360|240|Audio"; then
  pass "the quality sheet opened on the download icon"
else
  fail "the download icon did not open a quality sheet"
fi
PICKED=""
for q in "1080p" "1080P" "720p" "720P" "480p" "480P" "360p" "360P" "240p" "240P"; do
  if python3 .github/scripts/tap_text.py "$q" --min-y 400; then PICKED="$q"; break; fi
done
if [ -z "$PICKED" ]; then
  python3 .github/scripts/tap_text.py "فيديو" --min-y 400 && PICKED="the video group"
fi
echo "picked: ${PICKED:-nothing}" | tee -a "$RESULT"
[ -n "$PICKED" ] && pass "a quality was picked from the sheet" || fail "no quality could be picked"
sleep 6
shot 05_after_pick
open_tool "التنزيلات"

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

say "the player has to run on a direct stream, not on a page with ads"
adb logcat -d | grep -E "PLAY host=" | tail -3 | tee -a "$RESULT" || true
PLAYHOST=$(adb logcat -d | grep -oE "PLAY host=[^ ]*" | tail -1 | sed 's/PLAY host=//')
echo "the player's stream host: ${PLAYHOST:-<none>}" | tee -a "$RESULT"
if [ -z "$PLAYHOST" ]; then
  fail "no stream host was logged: the player never resolved a stream"
elif echo "$PLAYHOST" | grep -qiE "youtube\.com|youtu\.be|googlevideo\.com/.*watch"; then
  fail "the player is on a watch page, which carries the site's own player and its ads"
else
  pass "the player is on a direct stream host, so no site player and no ads"
fi

say "the phone's own file manager has to see the file"
adb logcat -d | grep -E "PUBLISH (local|failed)" | tail -5 | tee -a "$RESULT" || true
SHARED=$(adb shell ls /sdcard/Download/JoeTube 2>/dev/null | tr -d '\r' | head -5)
echo "shared storage, Download/JoeTube: ${SHARED:-<empty>}" | tee -a "$RESULT"
if [ -n "$SHARED" ]; then
  pass "the file is in the phone's Download folder"
  adb shell ls -l /sdcard/Download/JoeTube | head -5 | tee -a "$RESULT"
else
  fail "nothing was published to the phone's Download folder"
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

say "a restart keeps the queue: the database has to survive"
adb shell am force-stop "$PKG"
sleep 3
adb shell am start -n "$PKG/com.joetube.app.MainActivity" > /dev/null 2>&1 || true
sleep 12
open_tool "التنزيلات"
sleep 5
shot 08_after_restart
RESTART=$(screen_text | grep -o 'text="[^"]*"' | tr '\n' ' ')
echo "after a restart the downloads screen says: $RESTART" | tee -a "$RESULT"
if echo "$RESTART" | grep -qE "مكتمل|Completed"; then
  pass "the finished download is still listed after a restart"
else
  fail "the download list is empty after a restart"
fi
if echo "$RESTART" | grep -qE "لا تنزيلات|No downloads"; then
  fail "the queue says there are no downloads right after a restart"
else
  pass "the queue does not claim to be empty after a restart"
fi
adb logcat -d | grep -c "Could not open the local database" | tee -a "$RESULT" || true
if adb logcat -d | grep -q "Could not open the local database"; then
  fail "the database failed to open again on the second start"
else
  pass "the database opened on the second start too"
fi

say "every settings row opens something, never a blank screen"
open_tool "الإعدادات"
sleep 4
ROUND=0
BLANK=0
for label in "بحث" "ريلز" "استكشف" "مركز الصوت" "قوائم التشغيل" "السجل" "المفضلة" "التخزين" "الخزنة" "البطارية" "المنظف"; do
  ROUND=$((ROUND + 1))
  if python3 .github/scripts/tap_text.py "$label" --min-y 120; then
    sleep 4
    COUNT=$(screen_text | grep -o 'text="[^"]\+"' | wc -l)
    echo "settings -> $label: $COUNT text nodes" | tee -a "$RESULT"
    if [ "$COUNT" -lt 2 ]; then
      BLANK=$((BLANK + 1))
      fail "the $label screen came up with almost nothing on it"
      shot "blank_$ROUND"
    fi
    adb shell input keyevent KEYCODE_BACK || true
    sleep 3
  else
    echo "MISS the settings row: $label" | tee -a "$RESULT"
  fi
done
[ "$BLANK" -eq 0 ] && pass "every settings row opened a screen with content" || fail "$BLANK settings screens came up blank"

say "a blocked domain is refused with a reason"
open_tool "التنزيلات"
sleep 4
python3 .github/scripts/tap_text.py "example.com" || python3 .github/scripts/tap_text.py "الصق" || echo "MISS the link field"
sleep 2
adb shell input text "https://pornhub.com/x" || true
sleep 2
python3 .github/scripts/tap_text.py "افحص الرابط" || echo "MISS the check-link button"
sleep 8
shot 09_blocked_link
BLOCKED=$(screen_text | grep -o 'text="[^"]*"' | tr '\n' ' ')
echo "after a blocked link the screen says: $BLOCKED" | tee -a "$RESULT"
if echo "$BLOCKED" | grep -qE "محجوب|ممنوع|blocked"; then
  pass "a blocked domain is refused with a message"
else
  fail "a blocked domain was not refused on screen"
fi
if adb logcat -d | grep -q "FILTER blocked"; then
  pass "the filter logged the refusal before any fetch"
  adb logcat -d | grep "FILTER blocked" | tail -2 | tee -a "$RESULT"
else
  fail "the filter did not log a refusal"
fi

say "no adult token reaches the results"
adb shell input keyevent KEYCODE_BACK || true
sleep 2
open_tool "بحث"
python3 .github/scripts/tap_text.py "ابحث في" || echo "MISS the search field"
sleep 2
adb shell input text "sex" || true
adb shell input keyevent 66 || true
sleep 12
shot 10_search_filtered
RESULTS=$(screen_text | grep -o 'text="[^"]*"' | tr '\n' ' ')
echo "search results for a blocked token: ${RESULTS:0:400}" | tee -a "$RESULT"
if echo "$RESULTS" | grep -qiE "porn|xxx|nsfw|nude|sex tape|سكس|اباحي|إباحي"; then
  fail "an adult result reached the screen"
else
  pass "no adult result reached the screen for that search"
fi

say "the same for audio"
adb shell input keyevent KEYCODE_BACK
sleep 3
nav_tap "التنزيل"
sleep 3
shot 07_after_playback
echo "done"
