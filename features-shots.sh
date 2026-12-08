#!/bin/bash
# لقطات من داخل التطبيق (١٢ شاشة) للمتجر والإعلان — للمراجعة فقط، لا يُنشر شيء للمستخدمين
set -x
P=com.hawlalaalam.quran
pip install -q websocket-client 2>/dev/null || pip install -q --break-system-packages websocket-client
adb install -r -g $(ls app/build/outputs/apk/debug/*.apk | head -1)
mkdir -p shots
adb shell settings put system time_12_24 12
adb shell pm grant $P android.permission.POST_NOTIFICATIONS || true
adb shell pm grant $P android.permission.ACCESS_FINE_LOCATION || true
adb shell pm grant $P android.permission.ACCESS_COARSE_LOCATION || true
adb shell pm grant $P android.permission.RECORD_AUDIO || true
adb emu geo fix 46.6753 24.7136
adb shell cmd locale set-app-locales $P --locales ar || true
# شريط حالة نظيف
adb shell settings put global sysui_demo_allowed 1
demo() { adb shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }
demo enter; demo clock -e hhmm 0930; demo battery -e level 100 -e plugged false
demo network -e wifi show -e level 4; demo network -e mobile show -e datatype none -e level 4; demo notifications -e visible false

adb shell monkey -p $P -c android.intent.category.LAUNCHER 1; sleep 8; adb shell am force-stop $P
NOW=$(adb shell date +%s | tr -d '\r'); DAY=$((NOW/86400))
cat > /tmp/s.xml <<X
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
<boolean name="welcomed" value="true" />
<int name="tour_v" value="99" />
<int name="tour_seen" value="99" />
<string name="app_lang">ar</string>
<float name="lat" value="24.7136" />
<float name="lng" value="46.6753" />
<string name="city">الرياض</string>
<boolean name="adhan_on" value="true" />
<string name="adhan_sound">full</string>
<long name="update_checked" value="${NOW}000" />
</map>
X
PAGES=$(python3 -c "print(''.join('1' if i<=142 else '0' for i in range(1,605)))")
cat > /tmp/k.xml <<X
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
<boolean name="active" value="true" />
<string name="mode">pages</string>
<int name="ppd" value="10" />
<boolean name="extend" value="false" />
<int name="start_page" value="1" />
<int name="off_days" value="0" />
<long name="start" value="$((DAY-14))" />
<long name="end" value="$((DAY+46))" />
<long name="base_day" value="$((DAY-14))" />
<int name="base_read" value="0" />
<string name="label">ختمتي</string>
<string name="pages">$PAGES</string>
</map>
X
adb push /tmp/s.xml /data/local/tmp/s.xml; adb push /tmp/k.xml /data/local/tmp/k.xml
adb shell "run-as $P sh -c 'mkdir -p shared_prefs; cp /data/local/tmp/s.xml shared_prefs/settings.xml; cp /data/local/tmp/k.xml shared_prefs/khatma.xml'"

dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb pull /sdcard/u.xml /tmp/u.xml >/dev/null 2>&1; }
tapText() {
  dump
  B=$(python3 - "$1" "$2" <<'PY'
import sys,re
s=open('/tmp/u.xml',encoding='utf-8').read(); q=sys.argv[1]; exact=len(sys.argv)>2 and sys.argv[2]=='exact'
nodes=[m.group(0) for m in re.finditer(r'<node [^>]*>',s)]
def ctr(n):
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b:
        x1,y1,x2,y2=map(int,b.groups())
        if x2>x1 and y2>y1: return (x1+x2)//2,(y1+y2)//2
hit=None
for n in nodes:
    if ('text="%s"'%q) in n or ('content-desc="%s"'%q) in n:
        hit=ctr(n)
        if hit: break
if not hit and not exact:
    for n in nodes:
        if q in n:
            hit=ctr(n)
            if hit: break
if hit: print(*hit)
PY
)
  echo "tap $1 -> $B" | tee -a shots/log.txt
  [ -n "$B" ] && adb shell input tap $B
}
findText() { for i in 1 2 3 4 5 6 7 8; do dump; grep -q "text=\"$1\"" /tmp/u.xml && return 0; adb shell input swipe 540 1700 540 1100 600; sleep 1.5; done; return 1; }
cap() { adb exec-out screencap -p > shots/$1.png; echo "cap $1" >> shots/log.txt; }
js() { python3 cdp.py "$1" | tee -a shots/log.txt; }
clearAnr() { for i in 1 2 3; do dump; grep -q "responding" /tmp/u.xml || break; tapText "Close app" exact; tapText "Wait" exact; sleep 2; done; }
home() { clearAnr; adb shell am force-stop $P; adb shell monkey -p $P -c android.intent.category.LAUNCHER 1 >/dev/null; sleep 9; tapText "لاحقًا" exact; sleep 1; clearAnr; }
goTools() { home; adb shell input tap 151 2248; sleep 4; }
tool() { goTools; findText "$1"; tapText "$1" exact; sleep ${2:-5}; }
mushaf() {  # mushaf "query" mode qpc
  adb shell am force-stop $P
  adb shell am start -n $P/.MainActivity -a android.intent.action.VIEW -d "https://7awlalaalam.com/__hawl/mushaf-pages-offline.html?$1" >/dev/null
  sleep 12
  js "localStorage.setItem('hawl_reader', JSON.stringify(Object.assign(JSON.parse(localStorage.getItem('hawl_reader')||'{}'),{mode:'$2',qpc:$3}))); location.reload(); 1"
  sleep 18
}


shade() { adb shell cmd statusbar expand-notifications; sleep 2; }
noshade() { adb shell cmd statusbar collapse; sleep 1; }

# ١) المساجد القريبة
tool "مساجد قريبة" 25; cap 01-mosques
adb shell input swipe 540 1700 540 1100 700; sleep 3; cap 01-mosques-2

# ٢) الأذان بصوت الحرم
tool "الإعدادات" 4; tapText "الأذان والمواقيت"; sleep 4
findText "صوت تنبيه الأذان" && tapText "صوت تنبيه الأذان"; sleep 3; cap 02-adhan-sound
adb shell input keyevent KEYCODE_BACK; sleep 1
tool "فحص الأذان" 6; cap 02-adhan-check
findText "جرّب الأذان الآن" && tapText "جرّب الأذان الآن"; sleep 16; shade; cap 02-adhan-notif; sleep 4; cap 02-adhan-notif-2; noshade

# ٣) شارك آية كصورة
home; sleep 3
for i in 1 2 3 4 5; do dump; grep -q 'text="صورة"' /tmp/u.xml && break; adb shell input swipe 540 1600 540 1000 600; sleep 1.5; done
cap 03-verse-card
tapText "صورة" exact; sleep 2; tapText "شارك الصورة الآن"; sleep 5; cap 03-share-sheet
adb shell "run-as $P cat cache/shared/ayah-today.png" > shots/03-ayah-image.png
adb shell input keyevent KEYCODE_BACK; sleep 1
home; sleep 2
for i in 1 2 3 4 5; do dump; grep -q 'text="صورة"' /tmp/u.xml && break; adb shell input swipe 540 1600 540 1000 600; sleep 1.5; done
tapText "صورة" exact; sleep 2; tapText "صمّم البطاقة"; sleep 15; cap 03-card-designer
adb shell input swipe 540 1700 540 900 700; sleep 2; cap 03-card-designer-2

# ٤) قسم الأطفال
tool "القرآن للأطفال" 18; cap 04-kids
adb shell input swipe 540 1700 540 900 700; sleep 3; cap 04-kids-2
adb shell input swipe 540 1700 540 900 700; sleep 3; cap 04-kids-3

# ٦) الويدجت
adb shell am force-stop $P
adb shell input keyevent KEYCODE_HOME; sleep 3
addWidget() {
  adb shell input keyevent KEYCODE_HOME; sleep 2
  adb shell input swipe 540 1300 540 1300 1500; sleep 2
  tapText "Widgets" || true; sleep 3
  for i in $(seq 1 14); do dump; if grep -q 'القرآن حول العالم\|Quran Around' /tmp/u.xml; then break; fi; adb shell input swipe 540 1800 540 900 500; sleep 1.2; done
  tapText "القرآن حول العالم" || tapText "Quran Around"; sleep 3
  for i in 1 2 3 4; do dump; grep -q "text=\"$1\"" /tmp/u.xml && break; adb shell input swipe 540 1700 540 1200 500; sleep 1.2; done
  B=$(python3 - "$1" <<'PY'
import sys,re
s=open('/tmp/u.xml',encoding='utf-8').read();q=sys.argv[1]
for n in re.finditer(r'<node [^>]*>',s):
    n=n.group(0)
    if ('text="%s"'%q) in n:
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n);x1,y1,x2,y2=map(int,b.groups());print((x1+x2)//2,y1-150);break
PY
)
  echo "widget $1 -> $B" >> shots/log.txt
  [ -n "$B" ] && adb shell input tap $B; sleep 2
  tapText "Add" exact || tapText "Add to home screen" || adb shell input draganddrop $B 540 700 1500
  sleep 4; tapText "Add" exact; sleep 3
}
addWidget "آية اليوم"
addWidget "مواقيت الصلاة"
adb shell input keyevent KEYCODE_HOME; sleep 8; cap 06-widgets
adb shell input swipe 900 1300 200 1300 400; sleep 3; cap 06-widgets-2
adb shell input swipe 200 1300 900 1300 400; sleep 2

# ٥) الوضع الليلي
adb shell am force-stop $P
adb shell "run-as $P sh -c 'sed -i \"s#</map>#<int name=\\\"theme_mode\\\" value=\\\"2\\\" /></map>#\" shared_prefs/settings.xml'"
home; sleep 4; cap 05-dark-today
adb shell input swipe 540 1700 540 900 700; sleep 2; cap 05-dark-today-2
goTools; cap 05-dark-tools
adb shell input tap 670 2248; sleep 12; cap 05-dark-mushaf
adb shell input keyevent KEYCODE_HOME; sleep 6; cap 06-widgets-dark
adb logcat -d | grep -E "FATAL|AndroidRuntime" -A15 | head -60 > shots/crash.txt || true
ls -la shots
