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
adb emu geo fix 39.8262 21.4225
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
<float name="lat" value="21.4225" />
<float name="lng" value="39.8262" />
<string name="city">مكة المكرمة</string>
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


adb shell settings put secure immersive_mode_confirmations confirmed
clr(){ adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1; dump; if grep -q 'text="Wait"' /tmp/u.xml; then tapText "Wait"; sleep 1; fi; }
# صفحة المصحف: الطبعة المطبوعة والإطار المزخرف وملء الشاشة
mushaf "page=454" mushaf true
sleep 6; clr; cap m1-454-normal
js "location.href=location.pathname+'?page=1'; 1"; sleep 12; clr; cap m0-001-normal
js "location.href=location.pathname+'?page=454'; 1"; sleep 12
js "JSON.stringify({ed:JSON.parse(localStorage.getItem('hawl_reader')).ed, fr:JSON.parse(localStorage.getItem('hawl_reader')).frame, qpc:!!document.querySelector('.fw.qpc'), orn:!!document.querySelector('.fw.qorn'), fam:(document.querySelector('.qp-x')||{}).style&&document.querySelector('.qp-x').style.fontFamily})"
js "window.__hawlFull(true)"; sleep 6; clr; cap m2-454-full
dump; grep -c 'text="المصحف"' /tmp/u.xml >> shots/log.txt
js "location.href=location.pathname+'?page=453'; 1"; sleep 12; js "window.__hawlFull(true)"; sleep 6; clr; cap m3-453-full-header
js "location.href=location.pathname+'?page=2'; 1"; sleep 12; js "window.__hawlFull(true)"; sleep 6; clr; cap m4-002-full
js "window.__sw=0; wrap.addEventListener('touchend',function(){window.__sw++}); 1"
adb shell input swipe 300 1200 900 1200 300; sleep 6; clr; cap m5-swipe-next
js "location.search+' te='+window.__sw"
adb shell input keyevent KEYCODE_BACK; sleep 3; clr; cap m6-after-back
js "JSON.stringify({full:document.body.classList.contains('qfull')})"
# الحديثة للمقارنة
js "var o=JSON.parse(localStorage.getItem('hawl_reader'));o.ed='v2';localStorage.setItem('hawl_reader',JSON.stringify(o));location.href=location.pathname+'?page=454'; 1"; sleep 14; clr; cap m7-454-v2
# ليلي
adb shell am force-stop $P
adb shell "run-as $P sh -c 'sed -i \"s#</map>#<int name=\\\"theme_mode\\\" value=\\\"2\\\" /></map>#\" shared_prefs/settings.xml'"
mushaf "page=454" mushaf true
js "var o=JSON.parse(localStorage.getItem('hawl_reader'));o.ed='v1';localStorage.setItem('hawl_reader',JSON.stringify(o));location.reload(); 1"; sleep 14
js "window.__hawlFull(true)"; sleep 6; clr; cap m8-454-dark-full
adb logcat -d | grep -E "FATAL|AndroidRuntime" -A15 | head -40 > shots/crash.txt || true
ls -la shots
