import SwiftUI
import UIKit
import UserNotifications

// «وضع المسجد» و«فحص الأذان» و«خصوصيتك» و«أثرك» و«القرآن حول العالم» — نفس منطق أندرويد
// (Mosque.java · AdhanCheck.java · Stats.java)

// MARK: - الإحصاءات المجهولة

enum Stats {
    static let api = URL(string: Links.homeString + "stats-api.php")!
    private static let alpha = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    private static var dayKey: Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    /** صفحة مكث عليها القارئ في المصحف (تُحسب مرة لكل صفحة في اليوم) */
    static func onPage(_ page: Int) {
        guard (1...604).contains(page) else { return }
        let d = Store.d
        var bits = Array(d.string(forKey: "st_bits") ?? "")
        if Store.int("st_day", 0) != dayKey || bits.count != 604 {
            bits = Array(repeating: "0", count: 604)
            d.set(dayKey, forKey: "st_day")
            d.set(0, forKey: "st_today")
        }
        if bits[page - 1] == "1" { return }
        bits[page - 1] = "1"
        d.set(String(bits), forKey: "st_bits")
        d.set(Store.int("st_today", 0) + 1, forKey: "st_today")
        d.set(mapOn ? min(5000, Store.int("st_pending", 0) + 1) : 0, forKey: "st_pending")
    }

    static var today: Int { Store.int("st_day", 0) == dayKey ? Store.int("st_today", 0) : 0 }

    static func onKhatma() {
        if mapOn && !ref.isEmpty { Store.d.set(Store.int("st_khatma_pending", 0) + 1, forKey: "st_khatma_pending") }
    }

    /** «أضف قراءتي للخريطة» — مفعّل افتراضيًا (القيمة الافتراضية true)، ويستطيع المستخدم إطفاءه من «أثرك».
        يُرسل عدد الصفحات الجديدة ورمز الدولة فقط، بلا معرّف للجهاز ولا موقع. */
    static var mapOn: Bool {
        get { Store.bool("st_map", true) }
        set {
            Store.d.set(newValue, forKey: "st_map")
            if !newValue { Store.d.set(0, forKey: "st_pending"); Store.d.set(0, forKey: "st_khatma_pending"); Store.d.set([String: Int](), forKey: "st_use") }   // الإيقاف يمسح ما لم يُرسل
        }
    }

    static var code: String {
        if let s = Store.d.string(forKey: "st_code") { return s }
        let s = String((0..<6).map { _ in alpha.randomElement()! })
        Store.d.set(s, forKey: "st_code")
        return s
    }

    static var link: String { "https://7awlalaalam.com/app?r=" + code }

    static var shareText: String {
        L("تطبيق «القرآن حول العالم»: مصحف وتلاوات ومواقيت وأذان وأذكار، بلا إعلانات ولا حساب.\n")
            + "حمّله من هنا: \(link)\n\n"
            + "وعند فتحه اكتب رمز الدعوة \(code) في «أثرك» ليُكتب لي أثر قراءتك، «من دلّ على خير فله مثل أجر فاعله»."
    }

    static var ref: String { Store.string("st_ref") }

    static func clean(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let r = s.range(of: "R=", options: .backwards) { s = String(s[r.upperBound...]) }
        let out = s.filter { alpha.contains($0) }
        return out.count == 6 ? out : ""
    }

    /** يحفظ رمز من دعاك؛ يعيد رسالة خطأ أو nil */
    static func setRef(_ raw: String) -> String? {
        let s = clean(raw)
        if s.isEmpty { return L("الرمز من ٦ حروف وأرقام، مثل K7Q2MA") }
        if s == code { return L("هذا رمزك أنت، اكتب رمز من دعاك") }
        if !ref.isEmpty { return L("سجّلت رمزًا من قبل") }
        Store.d.set(s, forKey: "st_ref")
        Store.d.set(false, forKey: "st_ref_joined")
        return nil
    }

    /** الدولة من إعدادات المنطقة في الجوال (لا من الموقع) */
    static var country: String {
        let r = Locale.current.regionCode ?? ""
        return r.count == 2 ? r.uppercased() : ""
    }

    static func countryName(_ cc: String) -> String {
        Lang.locale.localizedString(forRegionCode: cc) ?? cc
    }

    /** عند فتح التطبيق: لا يرسل شيئًا إلا بموافقة «الخريطة» أو رمز دعوة */
    static func syncSoon() {
        if !mapOn { return }   // مطفأ: لا يُرسل شيء، ولا رمز الدعوة
        let last = Store.d.double(forKey: "st_sync_at")
        if Date().timeIntervalSince1970 - last < 3 * 3600 && Store.bool("st_ref_joined", true) { return }
        Task.detached { await Stats.sync() }
    }

    static func sync() async {
        let ref = Stats.ref, map = mapOn
        if !map { return }
        if !ref.isEmpty && !Store.bool("st_ref_joined", true) {
            if await post(["action": "join", "ref": ref]) { Store.d.set(true, forKey: "st_ref_joined") }
        }
        let pending = min(604, Store.int("st_pending", 0))
        let khatmas = min(1, Store.int("st_khatma_pending", 0))
        if pending > 0 || khatmas > 0 {
            var body: [String: Any] = ["action": "add", "pages": pending]
            body["cc"] = country
            if !ref.isEmpty { body["ref"] = ref; body["khatmas"] = khatmas }
            if await post(body) {
                Store.d.set(max(0, Store.int("st_pending", 0) - pending), forKey: "st_pending")
                Store.d.set(max(0, Store.int("st_khatma_pending", 0) - khatmas), forKey: "st_khatma_pending")
            }
        }
        Store.d.set(Date().timeIntervalSince1970, forKey: "st_sync_at")
        await syncUsage()
    }

    // MARK: العدّادات المجمّعة (بلا دولة ولا رمز دعوة ولا معرّف) — نفس Stats.java
    // مفاتيح معروفة فقط: s:سورة، r:قارئ، t:أداة، f:تفسير، tr:ترجمة. حد ٢٠ لكل مفتاح، وطلب منفصل مرة يوميًا.
    private static let useKey = try! NSRegularExpression(pattern:
        "^(s:(?:[1-9]|[1-9][0-9]|10[0-9]|11[0-4])|r:[0-9]{1,6}|t:[a-z_]{2,20}|f:[a-z0-9_-]{2,24}|tr:[a-z0-9_-]{2,24})$")

    /** تُعدّ مرة لكل استخدام، فقط إن كانت «شارك إحصاءات مجهولة» مفعّلة */
    static func use(_ key: String) {
        guard mapOn, useKey.firstMatch(in: key, range: NSRange(key.startIndex..., in: key)) != nil else { return }
        var u = (Store.d.dictionary(forKey: "st_use") as? [String: Int]) ?? [:]
        let n = u[key] ?? 0
        if n >= 20 || (n == 0 && u.count >= 300) { return }
        u[key] = n + 1
        Store.d.set(u, forKey: "st_use")
    }

    // تنبيه: أي أداة أو ترجمة جديدة → أرسل مفتاحها واسمها العربي لفريق الموقع قبل نشر التحديث
    // (AWL_USE_T_ALLOW / AWL_USE_TR_ALLOW في server/stats-api.php و server/usage-names.json)، وإلا فلن تُعدّ.
    /** مفتاح أداة موحّد مع أندرويد، من أيقونة الخانة */
    static let toolKeys: [String: String] = [
        "list.bullet": "index", "book.closed": "khatma", "headphones": "downloads", "globe": "translations",
        "puzzlepiece": "hifz", "mic": "tasmee", "text.magnifyingglass": "find", "person.3": "family",
        "doc.text": "articles", "figure.and.child.holdinghands": "kids", "clock": "prayer_times",
        "location.north.circle": "qibla", "building.columns": "mosques", "sun.and.horizon": "azkar",
        "circle.grid.cross": "tasbeeh", "moon.stars": "prayer_azkar", "books.vertical": "hadith",
        "speaker.slash": "mosque_mode", "bell.badge": "adhan_check", "safari": "site", "heart": "mood",
        "heart.circle": "sadaqa", "flame": "impact", "globe.asia.australia": "world", "bell": "alerts",
        "star": "rate", "checkmark.shield": "privacy", "gearshape": "settings", "location": "set_location",
    ]

    private static func syncUsage() async {
        if Date().timeIntervalSince1970 - Store.d.double(forKey: "st_use_at") < 20 * 3600 { return }
        let u = (Store.d.dictionary(forKey: "st_use") as? [String: Int]) ?? [:]
        if u.isEmpty { return }
        if await post(["action": "usage", "u": u]) {
            Store.d.set([String: Int](), forKey: "st_use")
            Store.d.set(Date().timeIntervalSince1970, forKey: "st_use_at")
        }
    }

    private static func post(_ body: [String: Any]) async -> Bool {
        var r = URLRequest(url: api, timeoutInterval: 15)
        r.httpMethod = "POST"
        r.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        r.setValue(WebConfig.userAgentMark, forHTTPHeaderField: "User-Agent")
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (_, resp) = try? await URLSession.shared.data(for: r) else { return false }
        return ((resp as? HTTPURLResponse)?.statusCode ?? 500) < 400
    }

    static func get(_ query: String) async -> [String: Any]? {
        guard let url = URL(string: api.absoluteString + "?" + query) else { return nil }
        var r = URLRequest(url: url, timeoutInterval: 15)
        r.setValue(WebConfig.userAgentMark, forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: r),
              ((resp as? HTTPURLResponse)?.statusCode ?? 500) < 400 else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}

// MARK: - وضع المسجد (آيفون: تذكير هادئ عند الإقامة؛ النظام لا يسمح لتطبيق بتصميت الجوال)

enum Mosque {
    static var on: Bool { Store.bool("mosque_on", false) }

    /** دقائق الإقامة بعد الأذان (أم القرى) */
    static func iqama(_ k: Int) -> Int {
        switch k {
        case Prayer.fajr: return 25
        case Prayer.maghrib: return 10
        default: return 20
        }
    }

    /** طلبات تذكير الإقامة ليوم واحد (تُضاف في Notifications.build) */
    static func requests(day: Date, times t: [Date], now: Date) -> [(UNNotificationRequest, Date)] {
        guard on, t.count > Prayer.isha else { return [] }
        var out: [(UNNotificationRequest, Date)] = []
        let cal = Calendar.current
        for k in Prayer.alerts {
            let friday = k == Prayer.dhuhr && cal.component(.weekday, from: t[k]) == 6
            // الجمعة: بعد الأذان الأول بدقيقتين (الخطبة)، وغيرها قبل الإقامة بدقيقتين
            let at = friday ? t[k].addingTimeInterval(2 * 60) : t[k].addingTimeInterval(Double(iqama(k) - 2) * 60)
            if at <= now { continue }
            let c = UNMutableNotificationContent()
            c.title = friday ? L("الخطبة: صمّت جوالك") : L("أوشكت الإقامة: صمّت جوالك")
            c.body = L("اقلب مفتاح الصامت، أو فعّل «عدم الإزعاج» لمدة ساعة من مركز التحكم")
            c.subtitle = L("وضع المسجد")
            c.sound = .default
            c.threadIdentifier = "mosque"
            if #available(iOS 15.0, *) { c.interruptionLevel = .timeSensitive }
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: at)
            let id = "mosque-\(k)-\(comps.month ?? 0)-\(comps.day ?? 0)"
            out.append((UNNotificationRequest(identifier: id, content: c,
                                              trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)), at))
        }
        return out
    }
}

// MARK: - فحص الأذان

@MainActor
enum AdhanCheck {
    struct Item: Identifiable {
        let id = UUID()
        let ok: Bool, title: String, sub: String?, fix: String?, action: (() -> Void)?
    }

    static func openSettings() {
        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
    }

    static func run() async -> [Item] {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        var l: [Item] = []
        let auth = s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
        l.append(Item(ok: auth, title: auth ? L("الإشعارات مسموحة") : L("إشعارات التطبيق متوقفة"),
                      sub: auth ? nil : L("يحين الوقت ولا يظهر إشعار الأذان"), fix: L("أصلحه"), action: openSettings))
        if auth {
            let sound = s.soundSetting == .enabled
            l.append(Item(ok: sound, title: sound ? L("صوت الإشعارات مفعّل · ") + AdhanSound.name(AdhanSound.current) : L("صوت الإشعارات مطفأ"),
                          sub: sound ? nil : L("يظهر الأذان بلا صوت"), fix: L("أصلحه"), action: openSettings))
        }
        let on = Store.bool("adhan_on", false)
        l.append(Item(ok: on, title: on ? L("تنبيه الأذان مفعّل") : L("تنبيه الأذان مطفأ"),
                      sub: on ? nil : L("من «التنبيهات» في التطبيق"), fix: nil, action: nil))
        l.append(Item(ok: Geo.has, title: Geo.has ? L("الموقع محدّد") + (Geo.city.isEmpty ? "" : ": " + Geo.city) : L("لم تُحدَّد مدينتك"),
                      sub: Geo.has ? nil : L("المواقيت تُحسب حسب مدينتك"), fix: nil, action: nil))
        // آيفون يحفظ إشعارات أسبوع مقدّمًا؛ يتجدد الجدول عند فتح التطبيق أو بالتحديث في الخلفية
        let refresh = UIApplication.shared.backgroundRefreshStatus == .available
        let until = Store.d.double(forKey: "notif_until")
        let daysLeft = Int((until - Date().timeIntervalSince1970) / 86400)
        if on && Geo.has && !refresh && daysLeft < 3 {
            l.append(Item(ok: false, title: L("تحديث التطبيق في الخلفية متوقف"),
                          sub: L("افتح التطبيق مرة كل أيام ليتجدد جدول الأذان، أو فعّله من الإعدادات"), fix: L("أصلحه"), action: openSettings))
        } else if on && Geo.has {
            l.append(Item(ok: true, title: L("الأذان مجدول للأيام القادمة"), sub: nil, fix: nil, action: nil))
        }
        return l
    }

    static func problems(_ l: [Item]) -> Int { l.filter { !$0.ok }.count }

    /** «جرّب الأذان الآن»: إشعار تجريبي بعد ١٠ ثوانٍ بالصوت المختار */
    static func test() {
        let c = UNMutableNotificationContent()
        c.title = L("أذان تجريبي")
        c.body = L("إن سمعت هذا فالأذان سيصلك في وقته بإذن الله")
        c.subtitle = L("الأذان")
        c.sound = AdhanSound.notificationSound(for: Prayer.dhuhr)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "adhan-test", content: c,
                                                                      trigger: UNTimeIntervalNotificationTrigger(timeInterval: 10, repeats: false)))
    }

    /** من التحديث في الخلفية: مرة في الأسبوع، وإشعار فقط إن وُجدت مشكلة */
    static func weeklyIfDue() async {
        guard Store.bool("adhan_on", false) else { return }
        let last = Store.d.double(forKey: "adhan_check_at")
        let now = Date().timeIntervalSince1970
        if last == 0 { Store.d.set(now, forKey: "adhan_check_at"); return }
        if now - last < 7 * 86400 { return }
        Store.d.set(now, forKey: "adhan_check_at")
        let l = await run()
        let n = problems(l)
        guard n > 0, let first = l.first(where: { !$0.ok }), first.title != "إشعارات التطبيق متوقفة" else { return }
        let c = UNMutableNotificationContent()
        c.title = n == 1 ? L("شيء واحد قد يؤخّر الأذان") : ar(n) + L(" أشياء قد تؤخّر الأذان")
        c.body = first.title + L(" · اضغط لإصلاحه")
        c.sound = .default
        c.userInfo = ["route": "adhancheck"]
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "adhan-check", content: c, trigger: nil))
    }
}

// MARK: - الشاشات

/** الصفر بالأرقام العربية نقطة صغيرة يخطئها القارئ: شرطة بدلها */
private func num(_ n: Int) -> String { n <= 0 ? "—" : ar(n) }

private struct DarkHero<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 6) { content }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22).padding(.horizontal, 18)
            .background(PatternBackground().clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)))
    }
}

private struct CheckMark: View {
    var ok: Bool
    var body: some View {
        Text(ok ? "✓" : "!")
            .font(AppFont.ui(15, 700))
            .foregroundColor(ok ? Color(hex: 0x2F8F5B) : Color(hex: 0xB3412F))
            .frame(width: 30, height: 30)
            .background(Circle().fill((ok ? Color(hex: 0x2F8F5B) : Color(hex: 0xB3412F)).opacity(0.15)))
            .accessibilityHidden(true)
    }
}

struct MosqueView: View {
    @State private var on = Mosque.on

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DarkHero {
                    HStack(spacing: 12) {
                        Image(systemName: "speaker.slash").font(.system(size: 24)).foregroundColor(Palette.gold)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("تذكير قبل الإقامة")).font(AppFont.ui(17, 700)).foregroundColor(.white)
                            Text(L("ينبّهك بهدوء لتصمّت جوالك قبل الصلاة")).font(AppFont.ui(12)).foregroundColor(Palette.onDarkMuted)
                        }
                        Spacer()
                        Toggle("", isOn: $on).labelsHidden().tint(Palette.gold)
                            .accessibilityLabel(L("تفعيل وضع المسجد"))
                    }
                }
                .onChange(of: on) { v in
                    Store.d.set(v, forKey: "mosque_on")
                    Notifications.reschedule()
                }

                Text(L("الإقامة بعد الأذان (تقويم أم القرى)")).font(AppFont.ui(15, 700)).foregroundColor(Palette.ink).padding(.top, 6)
                VStack(spacing: 0) {
                    row(L("الفجر"), L("بعد ٢٥ دقيقة"))
                    Divider()
                    row(L("الظهر · العصر · العشاء"), L("بعد ٢٠ دقيقة"))
                    Divider()
                    row(L("المغرب"), L("بعد ١٠ دقائق"))
                    Divider()
                    row(L("الجمعة"), L("عند الخطبة"))
                }
                .padding(.horizontal, 16).card()

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "info.circle").foregroundColor(Palette.goldDeep)
                    Text(L("في آيفون لا يسمح النظام لأي تطبيق بتصميت الجوال، فيصلك تنبيه هادئ قبل الإقامة بدقيقتين. ")
                         + L("أسرع طريقة: اسحب مركز التحكم واضغط مطولًا على «التركيز» ← «عدم الإزعاج» ← «لمدة ساعة واحدة»."))
                        .font(AppFont.ui(12)).foregroundColor(Palette.muted).lineSpacing(4)
                }
                .padding(14).card(Palette.chip, border: Palette.ivoryBorder, radius: 16)
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle(L("وضع المسجد"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ a: String, _ b: String) -> some View {
        HStack {
            Text(a).font(AppFont.ui(15, 700)).foregroundColor(Palette.ink)
            Spacer()
            Text(b).font(AppFont.ui(14, 700)).foregroundColor(Palette.goldDeep)
        }
        .padding(.vertical, 12)
    }
}

struct PrivacyView: View {
    static let points: [(String, String)] = [
        (L("بلا إعلانات أبدًا"), L("لا قبل المواقيت ولا بين الصفحات")),
        (L("بلا حساب ولا تسجيل"), L("لا رقم جوال ولا بريد ولا كلمة مرور")),
        (L("موقعك لا يصلنا"), L("المواقيت والقبلة تُحسب على جوالك نفسه")),
        (L("تلاوتك لا تُحفظ ولا تصلنا"), L("التسميع يمرّ بخدمة التعرّف في جوالك، ولا يُحفظ الصوت")),
        (L("لا بيع ولا مشاركة لبياناتك"), L("ولا مكتبات تتبّع أو تحليلات")),
    ]

    static var shareText: String {
        L("تطبيق «القرآن حول العالم» صدقة جارية:\n") + points.map { "✓ " + $0.0 }.joined(separator: "\n")
            + L("\n\nحمّله: https://7awlalaalam.com/app")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                DarkHero {
                    Image(systemName: "checkmark.shield").font(.system(size: 44)).foregroundColor(Palette.gold)
                    Text(L("تطبيق بلا مقابل، وبلا ثمن خفي")).font(AppFont.ui(21, 700)).foregroundColor(.white).multilineTextAlignment(.center)
                    Text(L("صدقة جارية: لا نبيع شيئًا، ولا نجمع شيئًا عنك")).font(AppFont.ui(13)).foregroundColor(Palette.onDarkMuted)
                }
                VStack(spacing: 0) {
                    ForEach(Array(Self.points.enumerated()), id: \.offset) { i, p in
                        if i > 0 { Divider() }
                        HStack(spacing: 12) {
                            CheckMark(ok: true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.0).font(AppFont.ui(15, 700)).foregroundColor(Palette.ink)
                                Text(p.1).font(AppFont.ui(12)).foregroundColor(Palette.muted)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 11)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 14).card()
                (Text(L("للشفافية: ")).foregroundColor(Palette.ink).bold()
                 + Text(L("الإشعارات الفورية تصل عبر خدمة Firebase بمعرّف جهاز مجهول لا يُربط باسمك، ويمكنك إيقافها من «التنبيهات». ")
                        + L("واسم مدينتك يعرفه الجوال من خدمة نظامه (أبل). ")
                        + L("ولخريطة «القرآن حول العالم» والأرقام العامة تُرسل إحصاءات مجهولة: عدد الصفحات واسم الدولة، وأعداد مجمّعة يومية لما تفتحه من سور وقرّاء وأدوات وتفاسير وترجمات، بلا أي معرّف. ويمكنك إيقافها كلها، ومعها رمز الدعوة، من «شارك إحصاءات مجهولة» في «أثرك».")))
                    .font(AppFont.ui(12)).foregroundColor(Palette.muted).lineSpacing(4).padding(.horizontal, 4)
                Button { Share.present([Self.shareText]) } label: {
                    Pill(title: L("شارك هذا مع من يسأل عن تطبيق آمن"), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle(L("خصوصيتك"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AdhanCheckView: View {
    @State private var items: [AdhanCheck.Item] = []
    @State private var sent = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                let n = AdhanCheck.problems(items)
                HStack(spacing: 12) {
                    Image(systemName: n == 0 ? "checkmark.seal" : "exclamationmark.triangle")
                        .font(.system(size: 26)).foregroundColor(n == 0 ? Color(hex: 0x2F8F5B) : Palette.goldDeep)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(items.isEmpty ? L("يفحص…") : n == 0 ? L("الأذان سيصلك في وقته بإذن الله")
                             : n == 1 ? L("شيء واحد قد يؤخّر الأذان") : ar(n) + L(" أشياء قد تؤخّر الأذان"))
                            .font(AppFont.ui(17, 700)).foregroundColor(Palette.ink)
                        Text(L("آخر فحص: الآن · يُعاد كل أسبوع تلقائيًا")).font(AppFont.ui(12)).foregroundColor(Palette.muted)
                    }
                    Spacer()
                }
                .padding(16).card(Palette.chip, border: Palette.ivoryBorder, radius: 20)

                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, it in
                        if i > 0 { Divider() }
                        HStack(spacing: 12) {
                            CheckMark(ok: it.ok)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(it.title).font(AppFont.ui(15, 700)).foregroundColor(Palette.ink)
                                if let s = it.sub { Text(s).font(AppFont.ui(12)).foregroundColor(Palette.muted) }
                            }
                            Spacer()
                            if !it.ok, let f = it.fix, let act = it.action {
                                Button(f) { act() }
                                    .font(AppFont.ui(13, 700)).foregroundColor(.white)
                                    .padding(.horizontal, 14).frame(minHeight: 38)
                                    .background(Capsule().fill(Palette.primaryGrad))
                            }
                        }
                        .padding(.vertical, 12)
                    }
                }
                .padding(.horizontal, 14).card()

                Button {
                    AdhanCheck.test()
                    sent = true
                } label: {
                    Text(sent ? L("سيصلك بعد ١٠ ثوانٍ، يمكنك قفل الشاشة") : L("جرّب الأذان الآن"))
                        .font(AppFont.ui(16, 700)).foregroundColor(Color(hex: 0x0E2C31))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(Palette.gold))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
                Text(L("يصلك إشعار أذان تجريبي بعد ١٠ ثوانٍ بنفس الصوت المختار (") + AdhanSound.name(AdhanSound.current) + L(")، لتتأكد أنه يُسمع. ")
                     + L("تأكد أن مفتاح الصامت في جانب الجوال غير مفعّل."))
                    .font(AppFont.ui(12)).foregroundColor(Palette.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle(L("فحص الأذان"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .onChange(of: phase) { p in if p == .active { Task { await refresh() } } }
    }

    private func refresh() async {
        Store.d.set(Date().timeIntervalSince1970, forKey: "adhan_check_at")
        items = await AdhanCheck.run()
    }
}

struct ImpactView: View {
    @State private var data: [String: Any] = (Store.d.dictionary(forKey: "st_impact_cache") ?? [:])
    @State private var shareOn = Stats.mapOn
    @State private var loading = true
    @State private var input = ""
    @State private var ref = Stats.ref
    @State private var message: String?

    private func n(_ k: String) -> Int { (data[k] as? Int) ?? Int("\(data[k] ?? 0)") ?? 0 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                DarkHero {
                    Text(L("صفحات قرأها من دعوتهم للتطبيق")).font(AppFont.ui(13, 700)).foregroundColor(Palette.gold)
                    Group {
                        if data.isEmpty && loading { Text("…") } else { CountUp(target: n("pages"), format: num) }
                    }.font(AppFont.ui(52, 700)).foregroundColor(Palette.goldLight)
                    Text(n("joined") == 0 ? L("شارك رابطك، وكل صفحة يقرؤونها تُكتب في أثرك") : L("منها ") + ar(n("today")) + L(" اليوم"))
                        .font(AppFont.ui(14)).foregroundColor(Palette.onDarkMuted).multilineTextAlignment(.center)
                    Text(L("«مَن دَلَّ على خيرٍ فله مِثلُ أجرِ فاعِلِه»")).font(AppFont.ui(18)).foregroundColor(Palette.onDarkSoft).padding(.top, 10)
                    Text(L("رواه مسلم")).font(AppFont.ui(11)).foregroundColor(Palette.onDarkMuted)
                }
                HStack(spacing: 8) {
                    cell(num(n("joined")), L("سجّلوا رمزك"))
                    cell(num(n("khatmas")), L("ختمات أتمّوها"))
                    cell(num(n("days")), L("يومًا من الأثر"))
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("رمز دعوتك")).font(AppFont.ui(14, 700)).foregroundColor(Palette.ink)
                    Button {
                        UIPasteboard.general.string = Stats.code
                        message = L("نُسخ الرمز")
                    } label: {
                        Text(Stats.code).font(AppFont.ui(24, 700)).kerning(4).foregroundColor(Palette.goldDeep)
                            .environment(\.layoutDirection, .leftToRight)
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.chip))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("رمز دعوتك \(Stats.code)، اضغط للنسخ")
                    Button { Share.present([Stats.shareText]) } label: {
                        Pill(title: L("شارك رابطك"), systemImage: "square.and.arrow.up", primary: true, height: 50)
                    }
                    .buttonStyle(.plain)
                }
                .padding(14).card()

                VStack(alignment: .leading, spacing: 8) {
                    if !ref.isEmpty {
                        Text(L("دعاك صاحب الرمز ") + ref).font(AppFont.ui(14, 700)).foregroundColor(Palette.ink)
                        Text(L("جزاك الله خيرًا: قراءتك تُكتب في أثره أيضًا")).font(AppFont.ui(12)).foregroundColor(Palette.muted)
                    } else {
                        Text(L("هل دعاك أحد للتطبيق؟")).font(AppFont.ui(14, 700)).foregroundColor(Palette.ink)
                        Text(L("اكتب رمزه ليُكتب له أثر قراءتك")).font(AppFont.ui(12)).foregroundColor(Palette.muted)
                        HStack(spacing: 8) {
                            TextField("K7Q2MA", text: $input)
                                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                                .font(AppFont.ui(16, 700))
                                .environment(\.layoutDirection, .leftToRight)
                                .padding(.horizontal, 12).frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Palette.page))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.fieldBorder))
                            Button(L("حفظ")) {
                                if let e = Stats.setRef(input) { message = e; return }
                                ref = Stats.ref
                                message = L("تم، جزاك الله خيرًا")
                                Task.detached { await Stats.sync() }
                            }
                            .font(AppFont.ui(15, 700)).foregroundColor(Palette.ink)
                            .frame(width: 84, height: 46)
                            .background(Capsule().stroke(Palette.fieldBorder))
                        }
                    }
                    if let m = message { Text(m).font(AppFont.ui(12, 700)).foregroundColor(Palette.goldDeep) }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).card()

                Text(L("لا نعرف من دعوت ولا أسماءهم: جهاز من دعوته يرسل عدد الصفحات مع رمز الدعوة فقط، دون أي بيانات أخرى، وذلك إن أبقى مشاركة الإحصاءات مفعّلة."))
                    .font(AppFont.ui(12)).foregroundColor(Palette.muted).lineSpacing(4).padding(.horizontal, 4)
                // «شارك إحصاءات مجهولة»: المفتاح نفسه في «حول العالم»
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("شارك إحصاءات مجهولة")).font(AppFont.ui(14, 700)).foregroundColor(Palette.ink)
                        Text(L("عدد الصفحات واسم الدولة للخريطة، وأعداد مجمّعة يومية لما تفتحه من سور وقرّاء وأدوات وتفاسير وترجمات، بلا أي معرّف. وعند الإيقاف لا يُرسل شيء.")).font(AppFont.ui(11)).foregroundColor(Palette.muted).lineSpacing(3)
                    }
                    Spacer()
                    Toggle("", isOn: $shareOn).labelsHidden().tint(Palette.gold).accessibilityLabel(L("شارك إحصاءات مجهولة"))
                }
                .padding(14).card()
                .onChange(of: shareOn) { v in Stats.mapOn = v }
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle(L("أثرك"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await Stats.sync()
            if let d = await Stats.get("action=ref&code=" + Stats.code) {
                data = d
                Store.d.set(d, forKey: "st_impact_cache")
            }
            loading = false
        }
    }

    private func cell(_ v: String, _ l: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(AppFont.ui(22, 700)).foregroundColor(Palette.ink)
            Text(l).font(AppFont.ui(12)).foregroundColor(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12).card(radius: 14)
        .accessibilityElement(children: .combine)
    }
}

/** الخريطة النقطية من world-map.json (نفس ملف أندرويد) */
private struct WorldDots {
    let w: Int, h: Int
    let land: [[Bool]]
    let centers: [String: [Double]]

    static let shared: WorldDots? = {
        guard let url = Bundle.main.url(forResource: "world-map", withExtension: "json"),
              let d = try? Data(contentsOf: url),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let w = o["w"] as? Int, let h = o["h"] as? Int, let rows = o["rows"] as? [String] else { return nil }
        var land: [[Bool]] = []
        for r in rows {
            let chars = Array(r)
            land.append((0..<w).map { x in
                let nib = Int(String(chars[x / 4]), radix: 16) ?? 0
                return nib & (8 >> (x % 4)) != 0
            })
        }
        return WorldDots(w: w, h: h, land: land, centers: (o["c"] as? [String: [Double]]) ?? [:])
    }()
}

struct WorldMapView: View {
    /// الفترة: now | today | 7 | 30، من pulse.php (زيارات الموقع + صفحات التطبيق لكل دولة)
    @State private var range: String = Store.string("st_world_r").isEmpty ? "30" : Store.string("st_world_r")
    @State private var data: [String: Any] = (Store.d.dictionary(forKey: "st_world_cache_" + (Store.string("st_world_r").isEmpty ? "30" : Store.string("st_world_r"))) ?? [:])
    @State private var failed = false
    private static let ranges = ["now", "today", "7", "30"]
    private func rangeLabel(_ r: String) -> String {
        switch r { case "now": return L("الآن"); case "today": return L("اليوم"); case "7": return L("٧ أيام"); default: return L("٣٠ يومًا") }
    }
    private static func flag(_ cc: String) -> String {
        let u = cc.uppercased()
        guard u.count == 2 else { return "" }
        return u.unicodeScalars.compactMap { UnicodeScalar(0x1F1E6 + $0.value - 65) }.map { String($0) }.joined()
    }
    @State private var mapOn = Stats.mapOn

    private static let bg = Color(hex: 0x0B1F24), cardC = Color(hex: 0x102A30), lineC = Color(hex: 0x1F3A41)

    private var top: [(String, Int)] {
        ((data["top"] as? [[String: Any]]) ?? []).map { (($0["cc"] as? String) ?? "", ($0["pages"] as? Int) ?? 0) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack(spacing: 4) {
                    ForEach(Self.ranges, id: \.self) { r in
                        Button {
                            guard r != range else { return }
                            range = r
                            Store.d.set(r, forKey: "st_world_r")
                            data = Store.d.dictionary(forKey: "st_world_cache_" + r) ?? [:]
                            failed = false
                            Task { await load() }
                        } label: {
                            Text(rangeLabel(r)).font(AppFont.ui(13, r == range ? 700 : 500))
                                .foregroundColor(r == range ? Color(hex: 0x0E2C31) : Palette.onDarkMuted)
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 11).fill(r == range ? Palette.gold : Color.clear))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(r == range ? .isSelected : [])
                    }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 14).fill(Self.cardC))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Self.lineC))
                let fb = (data["fallback"] as? Bool) ?? false
                let isNow = range == "now"
                let total = (isNow && !fb ? data["now"] as? Int : data["total"] as? Int) ?? 0
                let countries = (data["countries"] as? Int) ?? 0
                let nowN = (data["now"] as? Int) ?? 0
                Text(fb ? L("صفحات قرأها المشاركون اليوم") : isNow ? L("يقرؤون القرآن الآن (آخر ٥ دقائق)")
                     : range == "today" ? L("قراءات اليوم في الموقع والتطبيق")
                     : range == "7" ? L("قراءات آخر ٧ أيام في الموقع والتطبيق") : L("قراءات آخر ٣٠ يومًا في الموقع والتطبيق"))
                    .font(AppFont.ui(13)).foregroundColor(Palette.onDarkMuted)
                Text(data.isEmpty ? (failed ? "—" : "…") : num(total)).font(AppFont.ui(44, 700)).foregroundColor(Palette.goldLight)
                Text(countries > 0 ? L("في ") + ar(countries) + (countries <= 10 ? L(" دول") : L(" دولة"))
                     : failed ? L("تعذّر الاتصال الآن") : L("تضيء الخريطة كلما قرأ المشاركون"))
                    .font(AppFont.ui(12)).foregroundColor(Palette.onDarkMuted)
                if !isNow && nowN > 0 {
                    Text("● " + L("يقرأ الآن ") + ar(nowN)).font(AppFont.ui(12, 700)).foregroundColor(Palette.gold)
                }

                TimelineView(.animation) { tl in
                    Canvas { ctx, size in draw(ctx, size, t: tl.date.timeIntervalSinceReferenceDate) }
                }
                .frame(height: 190)
                .background(RoundedRectangle(cornerRadius: 18).fill(Self.cardC))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Self.lineC))
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityLabel(L("خريطة نقاط تضيء حيث يُقرأ القرآن"))

                if !top.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(top.prefix(10).enumerated()), id: \.offset) { i, c in
                            if i > 0 { Rectangle().fill(Self.lineC).frame(height: 1) }
                            HStack {
                                Text(ar(i + 1) + "  " + Self.flag(c.0) + "  " + Stats.countryName(c.0)).font(AppFont.ui(14, 700)).foregroundColor(.white)
                                Spacer()
                                Text(ar(c.1) + (((data["fallback"] as? Bool) ?? false) ? L(" صفحة") : L(" قراءة"))).font(AppFont.ui(14, 700)).foregroundColor(Palette.goldLight)
                            }
                            .padding(.vertical, 11)
                        }
                    }
                    .padding(.horizontal, 14)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Self.cardC))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Self.lineC))
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("شارك إحصاءات مجهولة")).font(AppFont.ui(14, 700)).foregroundColor(.white)
                        Text(L("يُرسل عدد الصفحات واسم الدولة") + (Stats.country.isEmpty ? "" : " (" + Stats.countryName(Stats.country) + ")")
                             + L(" فقط، بلا موقع دقيق ولا أي معرّف"))
                            .font(AppFont.ui(11)).foregroundColor(Palette.onDarkMuted).lineSpacing(3)
                    }
                    Spacer()
                    Toggle("", isOn: $mapOn).labelsHidden().tint(Palette.gold).accessibilityLabel(L("شارك إحصاءات مجهولة"))
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.06)))
                .onChange(of: mapOn) { v in
                    Stats.mapOn = v
                    if v { Task { await load() } }
                }
                if mapOn {
                    Text(Stats.today == 0 ? L("لم تقرأ اليوم بعد: اقرأ ولو صفحة لتضيء بها دولتك") : L("قرأت اليوم ") + ar(Stats.today) + L(" صفحة")).font(AppFont.ui(12, 700)).foregroundColor(Palette.gold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
        }
        .background(Self.bg.ignoresSafeArea())
        .navigationTitle(L("القرآن حول العالم"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(Self.bg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .task { await load() }
    }

    private func load() async {
        await Stats.sync()
        let r0 = range
        var d = await Self.pulse(r0)
        if d == nil, r0 != "now", var w = await Stats.get("action=world") { w["fallback"] = true; d = w }
        guard r0 == range else { return }
        if let d {
            data = d
            Store.d.set(d, forKey: "st_world_cache_" + r0)
            failed = false
        } else { failed = true }
    }

    /// يحوّل pulse.php إلى { total, countries, now, top:[{cc,pages}] } مرتّبة تنازليًا
    static func pulse(_ r: String) async -> [String: Any]? {
        guard let url = URL(string: Links.homeString + "api/v1/pulse.php?r=" + r) else { return nil }
        var q = URLRequest(url: url, timeoutInterval: 15)
        q.setValue(WebConfig.userAgentMark, forHTTPHeaderField: "User-Agent")
        guard let (d, resp) = try? await URLSession.shared.data(for: q), ((resp as? HTTPURLResponse)?.statusCode ?? 500) < 400,
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        var list: [[String: Any]] = []
        var total = 0
        for o in (j["countries"] as? [[String: Any]]) ?? [] {
            let cc = ((o["cc"] as? String) ?? "").uppercased()
            let v = ((o["site"] as? Int) ?? 0) + ((o["app"] as? Int) ?? 0)
            guard cc.count == 2, v > 0 else { continue }
            total += v
            list.append(["cc": cc, "pages": v])
        }
        list.sort { (($0["pages"] as? Int) ?? 0) > (($1["pages"] as? Int) ?? 0) }
        return ["total": total, "countries": list.count, "now": (j["now"] as? Int) ?? 0, "top": list, "range": r]
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, t: Double) {
        guard let m = WorldDots.shared else { return }
        let pad: CGFloat = 10
        let cell = min((size.width - 2 * pad) / CGFloat(m.w), (size.height - 2 * pad) / CGFloat(m.h))
        let ox = (size.width - cell * CGFloat(m.w)) / 2, oy = (size.height - cell * CGFloat(m.h)) / 2
        let r = cell * 0.32
        var land = Path()
        for y in 0..<m.h { for x in 0..<m.w where m.land[y][x] {
            land.addEllipse(in: CGRect(x: ox + (CGFloat(x) + 0.5) * cell - r, y: oy + (CGFloat(y) + 0.5) * cell - r, width: 2 * r, height: 2 * r))
        } }
        ctx.fill(land, with: .color(Color(hex: 0x1F4048)))
        let list = Array(top.prefix(40))
        let maxP = Double(max(1, list.map { $0.1 }.max() ?? 1))
        for (i, c) in list.enumerated() {
            guard let p = m.centers[c.0], p.count == 2 else { continue }
            let cx = ox + CGFloat(p[0]) * cell, cy = oy + CGFloat(p[1]) * cell
            let s = cell * (0.7 + 1.1 * CGFloat(max(0.35, (Double(c.1) / maxP).squareRoot())))
            if i < 3 {
                let ph = CGFloat((t / 2 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1))
                let rr = s * (1 + 2 * ph)
                ctx.stroke(Path(ellipseIn: CGRect(x: cx - rr, y: cy - rr, width: 2 * rr, height: 2 * rr)),
                           with: .color(Color(hex: 0xF3D9A4).opacity(Double(0.8 * (1 - ph)))), lineWidth: 1)
            }
            var g = ctx
            g.addFilter(.shadow(color: Palette.gold, radius: 7))
            g.fill(Path(ellipseIn: CGRect(x: cx - s, y: cy - s, width: 2 * s, height: 2 * s)), with: .color(Palette.goldLight))
            let s2 = s * 0.55
            ctx.fill(Path(ellipseIn: CGRect(x: cx - s2, y: cy - s2, width: 2 * s2, height: 2 * s2)), with: .color(Color(hex: 0xF3D9A4)))
        }
    }
}
