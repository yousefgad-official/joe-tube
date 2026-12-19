#!/usr/bin/env bash
# Proves the feed itself: what the app's own home query returned, how many of
# those rows the filter dropped, and whether one of them opens and plays.
#
# A row count on screen is not proof. The log has to say raw= shown= dropped=
# for the exact query the app sends, and one row has to reach a player.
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

shot() { adb exec-out screencap -p > "$OUT/$1.png"; echo "shot $1: $(stat -c%s "$OUT/$1.png") bytes"; }

screen_text() {
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  adb shell cat /sdcard/ui.xml 2>/dev/null
}

# Every diagnostic line the feed writes, from the device log rather than the
# app's private folder.
grab() {
  adb logcat -d -v brief 2>/dev/null | grep -aE "SEARCH |SEARCHFAIL|FILTERDROP" > "$OUT/feed_log.txt" || true
}

ensure_app() {
  local tries=0
  while [ "$tries" -lt 6 ]; do
    if adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | grep -q "$PKG"; then
      return 0
    fi
    adb shell am start -n "$PKG/com.joetube.app.MainActivity" > /dev/null 2>&1 || true
    sleep 4
    tries=$((tries + 1))
  done
  fail "the app lost focus and could not be brought back"
  return 1
}

say "a real screen, not the emulator default"
adb shell wm size 1080x1920
adb shell wm density 480
sleep 3

say "install the published file"
adb install -r "$APK" || { fail "the published APK would not install"; exit 1; }
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_VIDEO 2>/dev/null || true
adb shell pm grant "$PKG" android.permission.READ_MEDIA_AUDIO 2>/dev/null || true

say "start clean, so the log belongs to this run"
adb shell am force-stop "$PKG" > /dev/null 2>&1 || true
adb logcat -c 2>/dev/null || true
adb shell am start -n "$PKG/com.joetube.app.MainActivity" > /dev/null 2>&1 || true
sleep 8

say "wait for the home feed's own query to come back"
i=0
while [ "$i" -lt 30 ]; do
  grab
  if grep -q "SEARCH query=" "$OUT/feed_log.txt" 2>/dev/null; then break; fi
  if grep -q "SEARCHFAIL" "$OUT/feed_log.txt" 2>/dev/null; then break; fi
  sleep 5
  i=$((i + 1))
done
grab
echo "--- the home feed's own search, from the device log ---" | tee -a "$RESULT"
grep -aE "SEARCH |SEARCHFAIL" "$OUT/feed_log.txt" | tee -a "$RESULT" || echo "no SEARCH line was logged at all" | tee -a "$RESULT"
DROPS=$(grep -ac "FILTERDROP" "$OUT/feed_log.txt" 2>/dev/null || echo 0)
echo "FILTERDROP lines: $DROPS" | tee -a "$RESULT"
grep -a "FILTERDROP" "$OUT/feed_log.txt" | head -10 | tee -a "$RESULT" || true

if grep -q "SEARCH query=" "$OUT/feed_log.txt" 2>/dev/null; then
  pass "the home feed logged what it asked for and what came back"
else
  fail "the home feed logged no search result line, so the empty screen has no explanation"
fi
shot 01_home
# Keep the tree itself: a node count says nothing about which nodes they are,
# and "42 empty nodes" reads the same whether the app exposes nothing or the
# system bar is all that is there.
# The dump comes back nearly empty when it is taken while the tree is being
# rebuilt, and an empty tree reads exactly like "no row on screen". Retry until
# the tree has content, and keep the last attempt.
TOTAL=0
i=0
while [ "$i" -lt 5 ]; do
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1 || true
  adb shell cat /sdcard/ui.xml > "$OUT/ui_home.xml" 2>/dev/null || true
  TOTAL=$(grep -o '<node' "$OUT/ui_home.xml" 2>/dev/null | wc -l)
  if [ "$TOTAL" -ge 15 ]; then break; fi
  sleep 3
  i=$((i + 1))
done
LABELLED=$(grep -oE 'text="[^"]+"|content-desc="[^"]+"' "$OUT/ui_home.xml" 2>/dev/null | wc -l)
APP_PKG=$(grep -oE 'package="[^"]+"' "$OUT/ui_home.xml" 2>/dev/null | sort -u | tr '\n' ' ')
echo "ui tree: nodes=$TOTAL labelled=$LABELLED packages=$APP_PKG" | tee -a "$RESULT"
NODES=$LABELLED

say "a row has to open the video, and the log has to say the tap arrived"
TAPPED=0
if python3 .github/scripts/tap_result_row.py; then
  TAPPED=1
elif [ "$TOTAL" -lt 15 ]; then
  # The tree was empty, so there was nothing to find by label. The row geometry
  # is fixed at 1080x1920 and was measured on this screen: the first row sits
  # between y=744 and y=1020. Tapping its middle proves the row opens even when
  # the accessibility tree is unavailable.
  echo "the ui tree was empty ($TOTAL nodes), tapping the first row by its measured position" | tee -a "$RESULT"
  adb shell input tap 540 882
  TAPPED=1
else
  fail "a row was on screen but nothing could be tapped"
fi
if [ "$TAPPED" = "1" ]; then
  sleep 4
  shot 02_row_tapped
  # The decisive line: the shell writes OPEN video= the moment a row reaches the
  # open handler, before any network work.
  sleep 6
  adb root > /dev/null 2>&1 || true
  sleep 2
  LOGF=$(adb shell "find /data/data/$PKG /data/user/0/$PKG -name 'joetube-*.log' 2>/dev/null" | tr -d '\r' | head -1)
  OPENED=0
  if [ -n "$LOGF" ]; then
    adb shell "cat '$LOGF'" 2>/dev/null | grep -a "OPEN video=" | tail -3 | tee -a "$RESULT"
    if adb shell "cat '$LOGF'" 2>/dev/null | grep -aq "OPEN video="; then OPENED=1; fi
  fi
  adb logcat -d -v brief 2>/dev/null | grep -a "OPEN video=" | tail -3 | tee -a "$RESULT" || true
  if adb logcat -d -v brief 2>/dev/null | grep -aq "OPEN video="; then OPENED=1; fi
  if [ "$OPENED" = "1" ]; then
    pass "the tap reached the open handler: OPEN video= is in the log"
  else
    fail "the tap arrived on the row and no OPEN video= line was written"
  fi
fi

say "one quality has to reach a player that plays"
if python3 .github/scripts/tap_text.py "720" ; then
  :
elif python3 .github/scripts/tap_text.py "MP4" ; then
  :
elif python3 .github/scripts/tap_text.py "360" ; then
  :
else
  echo "no quality label was tappable" | tee -a "$RESULT"
fi
# The player resolves the stream through yt-dlp before it shows a picture, and
# on a cold engine that is tens of seconds. Poll the log for the player line
# instead of guessing a sleep.
i=0
while [ "$i" -lt 18 ]; do
  if adb logcat -d -v brief 2>/dev/null | grep -aq "PLAY host="; then break; fi
  if [ -n "${LOGF:-}" ] && adb shell "cat '$LOGF'" 2>/dev/null | grep -aq "PLAY host="; then break; fi
  sleep 5
  i=$((i + 1))
done
adb logcat -d -v brief 2>/dev/null | grep -a "PLAY host=" | tail -2 | tee -a "$RESULT" || true
if [ -n "${LOGF:-}" ]; then
  adb shell "cat '$LOGF'" 2>/dev/null | grep -a "PLAY host=" | tail -2 | tee -a "$RESULT" || true
fi
shot 03_player
P=$(screen_text | grep -oE 'text="[^"]*"|content-desc="[^"]*"' | tr '\n' ' ')
echo "the player screen says: $P" | tee -a "$RESULT"
if echo "$P" | grep -qE "[1-9]:[0-9][0-9]|0:[0-9][0-9]"; then
  pass "a duration is on screen, so the player is on a real file"
else
  fail "no duration appeared, so nothing played"
fi
sleep 8
shot 04_player_later
if cmp -s "$OUT/03_player.png" "$OUT/04_player_later.png"; then
  echo "the player screen did not change over 8 seconds" | tee -a "$RESULT"
else
  echo "the player screen changed over 8 seconds (progress or picture)" | tee -a "$RESULT"
fi

say "a typed search, so the filter is measured on a word the user chooses"
ensure_app
adb shell input keyevent KEYCODE_BACK > /dev/null 2>&1 || true
sleep 3
if python3 .github/scripts/tap_text.py "ابحث" ; then
  sleep 2
  adb shell input text "quran" || true
  sleep 1
  adb shell input keyevent 66 || true
  sleep 20
  grab
  echo "--- the quran search ---" | tee -a "$RESULT"
  grep -aE "SEARCH |SEARCHFAIL" "$OUT/feed_log.txt" | tail -3 | tee -a "$RESULT"
  shot 05_search_quran
else
  echo "the search field was not found by its label" | tee -a "$RESULT"
fi

say "the app's own log file, which a release build still writes"
# The console is quiet in a release build, so the file is the record. Reading it
# needs root: the file lives in the app's private support directory.
adb root > /dev/null 2>&1 || true
sleep 3
FOUND=$(adb shell "find /data/data/$PKG /data/user/0/$PKG -name 'joetube-*.log' 2>/dev/null" | tr -d '\r' | head -1)
echo "app log file: ${FOUND:-none}" | tee -a "$RESULT"
if [ -n "$FOUND" ]; then
  adb shell "cat '$FOUND'" > "$OUT/app_log.txt" 2>/dev/null || true
  echo "app log bytes: $(stat -c%s "$OUT/app_log.txt" 2>/dev/null || echo 0)" | tee -a "$RESULT"
  echo "--- SEARCH / FILTERDROP / ENGINE from the app's own log ---" | tee -a "$RESULT"
  grep -aE "SEARCH|FILTERDROP|ENGINE|OPEN |PLAY host" "$OUT/app_log.txt" | head -30 | tee -a "$RESULT" || echo "none" | tee -a "$RESULT"
else
  echo "the app wrote no log file" | tee -a "$RESULT"
fi

say "the whole device log, kept for reading"
adb logcat -d > "$OUT/logcat_feed.txt" 2>/dev/null || true
echo "done" | tee -a "$RESULT"
