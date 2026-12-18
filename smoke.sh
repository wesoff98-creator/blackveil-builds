#!/usr/bin/env bash
set -x
PHONE="${PHONE:-+201111156175}"
DO_LOGIN="${DO_LOGIN:-no}"

adb shell wm size || true
adb shell wm density || true
adb shell wm size 1080x1920 || true
adb shell wm density 420 || true
sleep 3

adb install -r apk/BlackVeil-*.apk > install.txt 2>&1 || true
cat install.txt
adb shell pm list packages | grep blackveil || echo "NOT_INSTALLED"

adb logcat -c || true
adb logcat -b crash -c || true
adb shell am start -W -n com.blackveil.messenger/org.telegram.ui.LaunchActivity > start.txt 2>&1 || true
cat start.txt
sleep 10
adb exec-out screencap -p > 01_launch.png || true
echo "pid after 10s: $(adb shell pidof com.blackveil.messenger || echo DEAD)"

for i in $(seq 1 12); do
  sleep 10
  echo "t=${i}0s pid=$(adb shell pidof com.blackveil.messenger || echo DEAD)"
done
adb exec-out screencap -p > 02_after2min.png || true

echo "--- rotate ---"
adb shell settings put system accelerometer_rotation 0 || true
adb shell settings put system user_rotation 1 || true
sleep 8
adb exec-out screencap -p > 03_land.png || true
adb shell settings put system user_rotation 0 || true
sleep 5

echo "--- background / foreground ---"
adb shell input keyevent 3 || true
sleep 8
echo "pid after home: $(adb shell pidof com.blackveil.messenger || echo DEAD)"
adb shell am start -W -n com.blackveil.messenger/org.telegram.ui.LaunchActivity || true
sleep 12
adb exec-out screencap -p > 04_after_bg.png || true
echo "pid after fg: $(adb shell pidof com.blackveil.messenger || echo DEAD)"

if [ "$DO_LOGIN" = "yes" ]; then
  echo "--- login flow ---"
  adb shell input tap 540 1000 || true
  sleep 3
  adb shell input text "$PHONE" || true
  sleep 3
  adb exec-out screencap -p > 05_typed.png || true
  adb shell input keyevent 66 || true
  sleep 5
  adb exec-out screencap -p > 06_confirm.png || true
  adb shell input keyevent 66 || true
  sleep 25
  adb exec-out screencap -p > 07_after_send.png || true
fi

echo "--- crash buffer ---"
adb logcat -b crash -d > crash.txt || true
tail -150 crash.txt || true
echo "--- fatal in main log ---"
adb logcat -d > logcat.txt || true
grep -n -A 30 'FATAL EXCEPTION' logcat.txt | head -80 || true
echo "--- tombstones ---"
adb shell ls -la /data/tombstones 2>&1 | tail -5 || true
echo "--- app files ---"
adb shell ls -la /sdcard/Android/data/com.blackveil.messenger/files/ 2>&1 | head -20 || true
adb pull /sdcard/Android/data/com.blackveil.messenger/files/logs logs 2>&1 | tail -2 || true
for f in logs/*; do echo "== $f"; tail -80 "$f" || true; done || true
echo "--- auth/api lines ---"
grep -aiE 'sendCode|api_id|API_ID|FLOOD|PHONE_NUMBER|tgnet' logcat.txt | tail -30 || true
echo "--- system kills (events buffer) ---"
adb logcat -b events -d > events.txt || true
grep -aE 'am_kill|am_proc_died|am_anr|am_crash|am_low_memory' events.txt | grep -aiE 'blackveil|telegram' | tail -30 || true
echo "--- lmk / oom ---"
grep -aiE 'lowmemorykiller|OutOfMemory|lmkd|kill.*blackveil|blackveil.*kill' logcat.txt | tail -30 || true
echo "--- memory info ---"
adb shell dumpsys meminfo com.blackveil.messenger 2>&1 | head -25 || true
