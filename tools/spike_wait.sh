#!/usr/bin/env bash
# Waits for the yt-dlp spike to finish inside the app, then captures the evidence.
set -u
mkdir -p spike-out
for i in $(seq 1 30); do
  sleep 10
  if adb logcat -d -s JOETUBE_YTDLP | grep -q 'SPIKE done'; then
    echo "spike finished after $((i * 10))s"
    break
  fi
done
adb logcat -d -v time | grep -E 'JOETUBE_YTDLP|youtubedl|python|YoutubeDL' > spike-out/ytdlp-logcat.txt || true
adb logcat -d -v time > spike-out/logcat-full.txt || true
adb exec-out screencap -p > spike-out/spike-screen.png || true
echo "----- ytdlp logcat -----"
cat spike-out/ytdlp-logcat.txt
