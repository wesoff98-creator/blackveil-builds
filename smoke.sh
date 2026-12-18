#!/usr/bin/env bash
set -x
PHONE="${PHONE:-+${PHONE#+}}"
APP="${APP:-com.blackveil.messenger}"
DO_LOGIN="${DO_LOGIN:-no}"

tap_allow() {
  adb shell uiautomator dump /sdcard/ui_perm.xml > /dev/null 2>&1 || true
  adb pull /sdcard/ui_perm.xml ui_perm.xml > /dev/null 2>&1 || true
  python3 - <<'PYEOF'
import re
try:
    x = open('ui_perm.xml', encoding='utf-8').read()
except Exception:
    raise SystemExit
for m in re.finditer(r'<node[^>]*>', x):
    t = m.group(0)
    txt = re.search(r'text="([^"]*)"', t)
    bnd = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', t)
    if txt and bnd and txt.group(1).strip() in ('Allow', 'ALLOW', 'While using the app'):
        x1, y1, x2, y2 = map(int, bnd.groups())
        print('%d %d' % ((x1 + x2) // 2, (y1 + y2) // 2))
        break
PYEOF
}

adb shell wm size || true
adb shell wm density || true
adb shell wm size 1080x1920 || true
adb shell wm density 420 || true
sleep 3

for f in apk/*.apk; do adb install -r "$f" >> install.txt 2>&1 || true; done
cat install.txt
adb shell pm list packages | grep -E "blackveil|telegram" || echo "NOT_INSTALLED"
echo "--- launcher label check ---"
adb shell input keyevent KEYCODE_HOME || true
sleep 3
adb shell uiautomator dump /sdcard/ui_home.xml > /dev/null 2>&1 || true
adb pull /sdcard/ui_home.xml ui_home.xml > /dev/null 2>&1 || true
grep -o 'text="[^"]*"' ui_home.xml 2>/dev/null | sort -u | head -20 || true
grep -o 'content-desc="[^"]*"' ui_home.xml 2>/dev/null | sort -u | head -20 || true
echo "--- app drawer label check ---"
adb shell input swipe 540 1700 540 500 300 || true
sleep 3
adb shell uiautomator dump /sdcard/ui_drawer.xml > /dev/null 2>&1 || true
adb pull /sdcard/ui_drawer.xml ui_drawer.xml > /dev/null 2>&1 || true
grep -o 'text="[^"]*"' ui_drawer.xml 2>/dev/null | sort -u | head -40 || true
echo "--- package label from dumpsys ---"
adb shell dumpsys package ${APP} 2>/dev/null | grep -m3 -i 'labelRes\|nonLocalizedLabel' || true
adb shell input keyevent KEYCODE_HOME || true
for P in android.permission.READ_PHONE_STATE android.permission.READ_CALL_LOG android.permission.CALL_PHONE android.permission.READ_PHONE_NUMBERS android.permission.READ_CONTACTS android.permission.POST_NOTIFICATIONS android.permission.WRITE_EXTERNAL_STORAGE; do adb shell pm grant ${APP} $P 2>/dev/null || true; done
echo "permissions granted"

adb logcat -c || true
adb logcat -b crash -c || true
adb shell am start -W -n ${APP}/org.telegram.ui.LaunchActivity > start.txt 2>&1 || true
cat start.txt
sleep 2
adb exec-out screencap -p > 00_splash.png || true
sleep 8
adb exec-out screencap -p > 01_launch.png || true
echo "pid after 10s: $(adb shell pidof ${APP} || echo DEAD)"

for i in $(seq 1 12); do
  sleep 10
  echo "t=${i}0s pid=$(adb shell pidof ${APP} || echo DEAD)"
done
adb exec-out screencap -p > 02_after2min.png || true
adb shell input swipe 950 1200 150 1200 250 || true
sleep 4
adb exec-out screencap -p > 05_page2.png || true
adb shell input swipe 150 1200 950 1200 250 || true
sleep 3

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
echo "pid after home: $(adb shell pidof ${APP} || echo DEAD)"
adb shell am start -W -n ${APP}/org.telegram.ui.LaunchActivity || true
sleep 12
adb exec-out screencap -p > 04_after_bg.png || true
echo "pid after fg: $(adb shell pidof ${APP} || echo DEAD)"

if [ "$DO_LOGIN" = "yes" ]; then
  echo "--- intro -> login ---"
  adb exec-out screencap -p > 05_intro.png || true
  adb shell input tap 540 1634 || true
  sleep 4
  COORD=$(tap_allow); if [ -n "$COORD" ]; then echo "permission dialog, tapping Allow at $COORD"; adb shell input tap $COORD || true; sleep 3; fi
  COORD=$(tap_allow); if [ -n "$COORD" ]; then echo "second permission dialog, tapping Allow at $COORD"; adb shell input tap $COORD || true; sleep 3; fi
  sleep 3
  adb exec-out screencap -p > 06_login.png || true
  adb shell uiautomator dump /sdcard/ui_login.xml > /dev/null 2>&1 || true
  adb pull /sdcard/ui_login.xml ui_login.xml > /dev/null 2>&1 || true
  echo "--- clear the field, then type the international number ---"
  adb shell input tap 540 1000 || true
  sleep 2
  adb shell input keyevent KEYCODE_MOVE_END || true
  for i in $(seq 1 30); do adb shell input keyevent 67 || true; done
  sleep 1
  adb shell input text "+${PHONE#+}" || true
  sleep 2
  adb exec-out screencap -p > 07_typed.png || true
  adb shell uiautomator dump /sdcard/ui_typed.xml > /dev/null 2>&1 || true
  adb pull /sdcard/ui_typed.xml ui_typed.xml > /dev/null 2>&1 || true
  if ! grep -q "+${PHONE#+}" ui_typed.xml 2>/dev/null; then
    echo "number not in field, retrying at another position"
    adb shell input tap 540 900 || true
    sleep 2
    adb shell input text "$PHONE" || true
    sleep 2
    adb exec-out screencap -p > 07b_typed.png || true
    adb shell uiautomator dump /sdcard/ui_typed2.xml > /dev/null 2>&1 || true
    adb pull /sdcard/ui_typed2.xml ui_typed2.xml > /dev/null 2>&1 || true
  fi
  echo "--- first ENTER (confirm sheet) ---"
  adb shell input keyevent 66 || true
  sleep 4
  adb exec-out screencap -p > 08_confirm.png || true
  echo "--- second ENTER (send code) ---"
  adb shell input keyevent 66 || true
  sleep 25
  adb exec-out screencap -p > 09_after_send.png || true
  adb shell uiautomator dump /sdcard/ui_after.xml > /dev/null 2>&1 || true
  adb pull /sdcard/ui_after.xml ui_after.xml > /dev/null 2>&1 || true
  grep -o 'text="[^"]*"' ui_after.xml 2>/dev/null | sort -u | head -25 || true
fi

echo "--- 30 second tail with the app in the foreground ---"
sleep 30
adb shell pidof ${APP} > final_pid.txt 2>/dev/null || true
echo "pid at end: $(cat final_pid.txt)"
adb exec-out screencap -p > 06_final.png || true
adb logcat -d > logcat_final.txt 2>/dev/null || true
echo "fatal at end: $(grep -c 'FATAL EXCEPTION' logcat_final.txt 2>/dev/null || echo 0)"

echo "--- crash buffer ---"
adb logcat -b crash -d > crash.txt || true
tail -150 crash.txt || true
echo "--- fatal in main log ---"
adb logcat -d > logcat.txt || true
grep -n -A 30 'FATAL EXCEPTION' logcat.txt | head -80 || true
echo "--- tombstones ---"
adb shell ls -la /data/tombstones 2>&1 | tail -5 || true
echo "--- app files ---"
adb shell ls -la /sdcard/Android/data/${APP}/files/ 2>&1 | head -20 || true
adb pull /sdcard/Android/data/${APP}/files/logs logs 2>&1 | tail -2 || true
for f in logs/*; do echo "== $f"; tail -80 "$f" || true; done || true
echo "--- auth/api lines ---"
grep -aiE 'sendCode|api_id|API_ID|FLOOD|PHONE_NUMBER|tgnet' logcat.txt | tail -30 || true
echo "--- system kills (events buffer) ---"
adb logcat -b events -d > events.txt || true
grep -aE 'am_kill|am_proc_died|am_anr|am_crash|am_low_memory' events.txt | grep -aiE 'blackveil|telegram' | tail -30 || true
echo "--- lmk / oom ---"
grep -aiE 'lowmemorykiller|OutOfMemory|lmkd|kill.*blackveil|blackveil.*kill' logcat.txt | tail -30 || true
echo "--- memory info ---"
adb shell dumpsys meminfo ${APP} 2>&1 | head -25 || true
