#!/bin/bash
# ختمة رمضان + الورد على الصلوات: لقطات الإعداد والبطاقة المجهّزة وخانات الصلوات
P=com.hawlalaalam.quran
adb install -r -g $(ls app/build/outputs/apk/debug/*.apk | head -1)
mkdir -p shots
adb shell cmd locale set-app-locales $P --locales ar || true
adb emu geo fix 39.1925 21.4858
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1; sleep 8; adb shell am force-stop $P
# موقع ومواقيت + اللغة العربية
cat > /tmp/s.xml <<X
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
<boolean name="welcomed" value="true" />
<int name="tour_v" value="99" />
<int name="tour_seen" value="99" />
<string name="app_lang">ar</string>
<float name="lat" value="21.4858" />
<float name="lng" value="39.1925" />
<string name="city">جدة</string>
</map>
X
PF=$(adb shell run-as $P ls shared_prefs | tr -d '\r' | grep -v khatma | head -1)
echo "prefs file: $PF"
adb shell run-as $P cat shared_prefs/$PF > /tmp/orig.xml
python3 - <<'PY'
import re
o=open('/tmp/orig.xml').read()
add='<boolean name="welcomed" value="true" /><int name="tour_v" value="99" /><int name="tour_seen" value="99" /><float name="lat" value="21.4858" /><float name="lng" value="39.1925" /><string name="city">جدة</string>'
o=re.sub(r'<(boolean|int|float|string) name="(welcomed|tour_v|tour_seen|lat|lng|city)"[^>]*?(/>|>[^<]*</\1>)','',o)
o=o.replace('</map>',add+'</map>') if '</map>' in o else "<?xml version='1.0' encoding='utf-8' standalone='yes' ?><map>"+add+'</map>'
open('/tmp/new.xml','w').write(o)
PY
adb push /tmp/new.xml /data/local/tmp/p.xml && adb shell run-as $P cp /data/local/tmp/p.xml shared_prefs/$PF
# تقديم الساعة إلى ٢٠ يومًا قبل رمضان ١٤٤٨ (١٩ يناير ٢٠٢٧) لاختبار الخيار
adb shell su 0 settings put global auto_time 0 2>/dev/null || adb shell settings put global auto_time 0
adb shell su 0 date 011910002027.00 || adb shell date 011910002027.00
adb shell am start -n $P/.KhatmaActivity >/dev/null; sleep 6
adb exec-out screencap -p > shots/rk-1-setup.png
adb shell input swipe 540 1700 540 900 400; sleep 2
adb exec-out screencap -p > shots/rk-2-setup.png
adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml /tmp/u.xml >/dev/null
python3 - <<'PY' > /tmp/tap.txt
import re
x=open('/tmp/u.xml').read()
def find(t):
    for m in re.finditer(r'text="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',x):
        if t in m.group(1): a,b,c,d=map(int,m.groups()[1:]); return f"{(a+c)//2} {(b+d)//2}"
    return ""
print(find("ختمة رمضان"))
PY
T=$(cat /tmp/tap.txt); echo "ramadan chip at: $T"
[ -n "$T" ] && adb shell input tap $T; sleep 2
adb exec-out screencap -p > shots/rk-3-chosen.png
# فعّل «قسّم وردي على الصلوات» ثم انزل للملخص
adb shell input swipe 540 1800 540 700 400; sleep 2
adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml /tmp/u.xml >/dev/null
python3 - <<'PY' > /tmp/tap.txt
import re
x=open('/tmp/u.xml').read()
m=re.search(r'class="android.widget.Switch"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',x)
print(f"{(int(m.group(1))+int(m.group(3)))//2} {(int(m.group(2))+int(m.group(4)))//2}" if m else "")
PY
T=$(cat /tmp/tap.txt); echo "switch at: $T"; [ -n "$T" ] && adb shell input tap $T; sleep 2
adb exec-out screencap -p > shots/rk-4-split.png
adb shell input swipe 540 1800 540 800 400; sleep 2
adb exec-out screencap -p > shots/rk-5-summary.png
adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb pull /sdcard/u.xml /tmp/u.xml >/dev/null
python3 - <<'PY' > /tmp/tap.txt
import re
x=open('/tmp/u.xml').read()
for m in re.finditer(r'text="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',x):
    if 'جهّز ختمة رمضان' in m.group(1):
        a,b,c,d=map(int,m.groups()[1:]); print(f"{(a+c)//2} {(b+d)//2}"); break
PY
T=$(cat /tmp/tap.txt); echo "go at: $T"; [ -n "$T" ] && adb shell input tap $T; sleep 3
adb exec-out screencap -p > shots/rk-6-pending.png
adb shell am start -n $P/.HomeActivity >/dev/null; sleep 6
adb exec-out screencap -p > shots/rk-7-home.png
# يوم ١ رمضان: تبدأ الختمة تلقائيًا ويظهر ورد اليوم مقسومًا على الصلوات
adb shell am force-stop $P
adb shell su 0 date 020812002027.00 || adb shell date 020812002027.00
adb shell am start -n $P/.KhatmaActivity >/dev/null; sleep 6
adb exec-out screencap -p > shots/rk-8-started.png
adb shell input swipe 540 1600 540 900 400; sleep 2
adb exec-out screencap -p > shots/rk-9-today.png
