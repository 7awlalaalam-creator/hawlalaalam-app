#!/bin/bash
# لقطة شاشة «اليوم» بعد لمسة الخط المضيء
P=com.hawlalaalam.quran
adb install -r -g $(ls app/build/outputs/apk/debug/*.apk | head -1)
mkdir -p shots
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1; sleep 8
adb shell am start -n $P/.HomeActivity >/dev/null; sleep 9
adb shell input keyevent 4 >/dev/null 2>&1; adb shell am start -n $P/.HomeActivity >/dev/null; sleep 6
adb exec-out screencap -p > shots/sheen-1.png
adb shell input swipe 540 1700 540 700 400; sleep 3
adb exec-out screencap -p > shots/sheen-2.png
