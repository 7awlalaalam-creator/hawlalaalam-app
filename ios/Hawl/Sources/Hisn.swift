import SwiftUI
import UIKit

// MARK: - حصن المسلم كاملًا دون إنترنت (assets/hisn.json — الملف نفسه في أندرويد)

struct HisnItem: Decodable, Hashable {
    let x: String
    let c: Int?
    let s: String?
    let f: String?
    let h: String?
    let n: String?
    let q: [[Int]]?
    var note: String { n ?? "" }

    /** الآيات (مع البسملة قبل كل سورة تبدأ من أولها) بأرقامها، من نص المصحف */
    var quran: String? {
        guard let q, !q.isEmpty else { return nil }
        var parts: [String] = []
        for r in q where r.count == 3 {
            var seg = ""
            if r[1] == 1 && r[0] != 1 && r[0] != 9, let bs = Quran.verse(1, 1) { seg = bs + "\n" }
            seg += (r[1]...max(r[1], r[2])).compactMap { a in Quran.verse(r[0], a).map { Quran.withNumber($0, a) } }.joined(separator: " ")
            parts.append(seg)
        }
        return parts.joined(separator: "\n")
    }

    private var split: (String, String)? {
        guard let r = x.range(of: "{Q}") else { return nil }
        return (String(x[..<r.lowerBound]).trimmingCharacters(in: .whitespaces), String(x[r.upperBound...]).trimmingCharacters(in: .whitespaces))
    }

    /** النص كاملًا (للنسخ والمشاركة والبحث) */
    var plain: String {
        guard let sp = split else { return x }
        return [sp.0, quran ?? "", sp.1].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /** النص للعرض: الآيات بخط المجمع داخل النص */
    func display(_ size: CGFloat) -> Text {
        guard let sp = split else { return Text(x).font(AppFont.amiri(size)) }
        var t = Text("")
        if !sp.0.isEmpty { t = t + Text(sp.0 + "\n").font(AppFont.amiri(size)) }
        t = t + Text(quran ?? "…").font(AppFont.quran(size + 2))
        if !sp.1.isEmpty { t = t + Text("\n" + sp.1).font(AppFont.amiri(size)) }
        return t
    }
    var text: String { x }
    var count: Int { max(1, c ?? 1) }
    var source: String { s ?? "" }
    var fadl: String { f ?? "" }
    var grade: String { h ?? "" }
}

struct HisnChapter: Decodable, Identifiable, Hashable {
    let n: Int
    let t: String
    let g: String
    let items: [HisnItem]
    var id: Int { n }
    var title: String { t }
    /** العنوان دون تشكيل للسطور الصغيرة */
    var plain: String { String(t.unicodeScalars.filter { !(0x064B...0x0652).contains($0.value) }.map(Character.init)) }
}

enum Hisn {
    private struct Doc: Decodable {
        let title: String
        let author: String
        let groups: [[String]]
        let chapters: [HisnChapter]
    }

    private static let doc: Doc? = {
        guard let u = Bundle.main.url(forResource: "hisn", withExtension: "json"),
              let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(Doc.self, from: d)
    }()

    static var chapters: [HisnChapter] { doc?.chapters ?? [] }
    static var author: String { doc?.author ?? "" }
    static var groups: [(String, String)] { (doc?.groups ?? []).compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil } }
    static func groupName(_ id: String) -> String { L(groups.first { $0.0 == id }?.1 ?? "") }

    /** مفاتيح البحث محسوبة مرة واحدة */
    static let keys: [Int: (String, [String])] = {
        var m: [Int: (String, [String])] = [:]
        for c in chapters { m[c.n] = (Hadith.norm(c.title), c.items.map { Hadith.norm($0.text) }) }
        return m
    }()

    static var favs: Set<Int> { Set((Store.d.array(forKey: "hisn_fav") as? [Int]) ?? []) }
    static func toggleFav(_ n: Int) {
        var s = favs
        if s.contains(n) { s.remove(n) } else { s.insert(n) }
        Store.d.set(Array(s).sorted(), forKey: "hisn_fav")
    }

    static func key(_ n: Int) -> String { "hisn_p_\(n)_" + Reading.dayKey(Date()) }
    static func progress(_ ch: HisnChapter) -> [Int] {
        let a = (Store.d.array(forKey: key(ch.n)) as? [Int]) ?? []
        return a.count == ch.items.count ? a : Array(repeating: 0, count: ch.items.count)
    }
    static func save(_ ch: HisnChapter, _ p: [Int]) { Store.d.set(p, forKey: key(ch.n)) }

    static func itemsLabel(_ k: Int) -> String {
        k == 1 ? L("ذكر") : k == 2 ? L("ذكران") : k <= 10 ? ar(k) + L(" أذكار") : ar(k) + L(" ذكرًا")
    }

    static func repLabel(_ n: Int) -> String {
        switch n {
        case 2: return L("مرتان")
        case 3: return L("ثلاث مرات")
        case 4: return L("أربع مرات")
        case 7: return L("سبع مرات")
        case 10: return L("عشر مرات")
        case 33: return L("ثلاثًا وثلاثين مرة")
        case 100: return L("مئة مرة")
        default: return ar(n) + (n <= 10 ? L(" مرات") : L(" مرة"))
        }
    }

    static func shareText(_ c: HisnChapter, _ it: HisnItem) -> String {
        var t = c.plain + "\n\n" + it.plain
        if it.count > 1 { t += "\n(" + repLabel(it.count) + ")" }
        if !it.source.isEmpty { t += "\n[" + it.source + "]" }
        return t + L("\n\nمن «حصن المسلم» في تطبيق «القرآن حول العالم»:\n") + "https://7awlalaalam.com/quran/app"
    }
}

/** أيقونة حصن المسلم: برجان وسور بشرفات وباب مقوّس (الرسم نفسه في أندرويد ic_hisn) */
struct HisnGlyph: Shape {
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height) / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }
        var path = Path()
        for x0 in [4.0, 16.0] as [CGFloat] {
            path.move(to: p(x0, 20.5)); path.addLine(to: p(x0, 6.5)); path.addLine(to: p(x0 + 1.4, 6.5))
            path.addLine(to: p(x0 + 1.4, 8)); path.addLine(to: p(x0 + 2.6, 8)); path.addLine(to: p(x0 + 2.6, 6.5))
            path.addLine(to: p(x0 + 4, 6.5)); path.addLine(to: p(x0 + 4, 20.5))
        }
        path.move(to: p(8, 11)); path.addLine(to: p(9.3, 11)); path.addLine(to: p(9.3, 9.7)); path.addLine(to: p(10.7, 9.7))
        path.addLine(to: p(10.7, 11)); path.addLine(to: p(13.3, 11)); path.addLine(to: p(13.3, 9.7)); path.addLine(to: p(14.7, 9.7))
        path.addLine(to: p(14.7, 11)); path.addLine(to: p(16, 11))
        path.move(to: p(10, 20.5)); path.addLine(to: p(10, 17))
        path.addArc(center: p(12, 17), radius: 2 * s, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: p(14, 20.5))
        path.move(to: p(2.5, 20.5)); path.addLine(to: p(21.5, 20.5))
        return path
    }
}

/** خانة «حصن المسلم» بنفس شكل بقية الأدوات (أيقونة ذهبية في مربع زجاجي) */
struct HisnTile: View {
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 52 * 17 / 64, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x2A6878), Color(hex: 0x16353D), Color(hex: 0x0A1D22)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 52 * 17 / 64, style: .continuous)
                        .strokeBorder(Color(hex: 0xE9C06A, alpha: 0.55), lineWidth: 1))
                    .frame(width: 52, height: 52)
                HisnGlyph()
                    .stroke(LinearGradient(colors: [Color(hex: 0xFFF4CF), Color(hex: 0xF0C766), Color(hex: 0xB07A24)],
                                           startPoint: .top, endPoint: .bottom),
                            style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                    .frame(width: 26, height: 26)
                    .shadow(color: .black.opacity(0.55), radius: 1.2, y: 1.2)
            }
            .frame(width: 52, height: 52)
            .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
            .accessibilityHidden(true)
            Text(L("حصن المسلم")).font(AppFont.ui(12, 700)).foregroundColor(Palette.ink).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 84)
        .card(radius: 16)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .simultaneousGesture(TapGesture().onEnded { Stats.use("t:hisn") })
    }
}

// MARK: - الفهرس

struct HisnHit: Identifiable {
    let c: HisnChapter
    let it: HisnItem
    var id: Int { c.n }
}

struct HisnIndexView: View {
    @State private var query = ""
    @State private var group = ""
    @State private var favs = Hisn.favs

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(Palette.goldDeep)
                    TextField(L("ابحث: سفر، مطر، كرب، نوم…"), text: $query)
                        .font(AppFont.ui(16, 500)).foregroundColor(Palette.ink)
                        .submitLabel(.search)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(Palette.muted) }
                            .accessibilityLabel(L("مسح"))
                    }
                }
                .padding(.horizontal, 14).frame(minHeight: 50)
                .card(Palette.card, border: Palette.fieldBorder, radius: 15)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip(L("الكل"), "")
                        ForEach(Hisn.groups, id: \.0) { g in chip(L(g.1), g.0) }
                    }
                }

                let q = Hadith.norm(query.trimmingCharacters(in: .whitespaces))
                if q.isEmpty { browse } else { results(q) }

                Text(L("من كتاب «حصن المسلم» للشيخ ") + Hisn.author + L(" رحمه الله"))
                    .font(AppFont.ui(12)).foregroundColor(Palette.muted).frame(maxWidth: .infinity).padding(.top, 8)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle(L("حصن المسلم"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { favs = Hisn.favs }
    }

    private func chip(_ label: String, _ id: String) -> some View {
        let on = group == id
        return Button { group = id } label: {
            Text(label).font(AppFont.ui(13, on ? 700 : 500))
                .foregroundColor(on ? .white : Palette.ink)
                .padding(.horizontal, 14).frame(minHeight: 40)
                .background(Capsule().fill(on ? AnyShapeStyle(Palette.primaryGrad) : AnyShapeStyle(Palette.card)))
                .overlay(Capsule().stroke(on ? Color.clear : Palette.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var browse: some View {
        if group.isEmpty && !favs.isEmpty {
            label(L("المفضلة"))
            box(Hisn.chapters.filter { favs.contains($0.n) })
        }
        ForEach(Hisn.groups.filter { group.isEmpty || $0.0 == group }, id: \.0) { g in
            label(L(g.1))
            box(Hisn.chapters.filter { $0.g == g.0 })
        }
    }

    @ViewBuilder private func results(_ q: String) -> some View {
        let hits = Hisn.chapters.filter { Hisn.keys[$0.n]?.0.contains(q) == true }
        let inside: [HisnHit] = Array(Hisn.chapters.compactMap { c -> HisnHit? in
            guard let k = Hisn.keys[c.n], let i = k.1.firstIndex(where: { $0.contains(q) }) else { return nil }
            return HisnHit(c: c, it: c.items[i])
        }.prefix(25))
        Text(hits.isEmpty && inside.isEmpty ? L("لا نتائج، جرّب كلمة أخرى") : ar(hits.count) + L(" باب · ") + ar(inside.count) + L(" ذكر"))
            .font(AppFont.ui(13)).foregroundColor(Palette.muted)
        if !hits.isEmpty {
            label(L("الأبواب"))
            box(hits)
        }
        if !inside.isEmpty {
            label(L("داخل الأذكار"))
            ForEach(inside) { h in
                let c = h.c, it = h.it
                NavigationLink(value: Screen.hisn(c.n)) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(it.x.replacingOccurrences(of: "{Q}", with: L("(آيات من القرآن)"))).font(AppFont.amiri(17)).foregroundColor(Palette.ink).lineLimit(3).lineSpacing(6)
                            .multilineTextAlignment(.leading)
                        Text(L("في باب «") + c.plain + "»").font(AppFont.ui(12)).foregroundColor(Palette.muted)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .card(Palette.ivory, border: Palette.ivoryBorder, radius: 18)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func label(_ s: String) -> some View {
        Text(s).font(AppFont.ui(13, 700)).foregroundColor(Palette.goldKey).padding(.top, 6).padding(.horizontal, 4)
    }

    private func box(_ list: [HisnChapter]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.n) { i, c in
                if i > 0 { Rectangle().fill(Palette.divider).frame(height: 1) }
                NavigationLink(value: Screen.hisn(c.n)) {
                    HStack(spacing: 12) {
                        Text(c.n > 0 ? ar(c.n) : "•").font(AppFont.ui(13, 700)).foregroundColor(Palette.goldKey)
                            .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 9).fill(Palette.chip))
                            .accessibilityHidden(true)
                        Text(c.plain).font(AppFont.ui(15, 500)).foregroundColor(Palette.ink)
                            .frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
                        Text(Hisn.itemsLabel(c.items.count)).font(AppFont.ui(12)).foregroundColor(Palette.muted)
                    }
                    .padding(.horizontal, 14).frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .card(radius: 18)
    }
}

// MARK: - صفحة الباب

struct HisnChapterView: View {
    let n: Int
    @State private var counts: [Int] = []
    @State private var fav = false
    @State private var lastTapped = -1

    private var idx: Int? { Hisn.chapters.firstIndex { $0.n == n } }

    var body: some View {
        Group {
            if let i = idx {
                content(Hisn.chapters[i], i)
            } else {
                Text(L("تعذّر فتح الكتاب")).font(AppFont.ui(15)).foregroundColor(Palette.muted).padding(30)
            }
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .keepScreenOn()
    }

    private func content(_ c: HisnChapter, _ i: Int) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Hisn.groupName(c.g) + (c.n > 0 ? L(" · الباب ") + ar(c.n) : ""))
                            .font(AppFont.ui(12.5, 700)).foregroundColor(Palette.goldKey)
                        Text(c.plain).font(AppFont.ui(21, 700)).foregroundColor(Palette.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    let cs = counts.count == c.items.count ? counts : Hisn.progress(c)
                    let done = zip(cs, c.items).filter { $0.0 >= $0.1.count }.count
                    let total = c.items.reduce(0) { $0 + $1.count }
                    let sum = zip(cs, c.items).reduce(0) { $0 + min($1.0, $1.1.count) }
                    Text(L("أتممت ") + ar(done) + L(" من ") + ar(c.items.count)).font(AppFont.ui(13, 500)).foregroundColor(Palette.muted)
                    ProgressView(value: Double(sum), total: Double(max(1, total))).tint(Palette.gold)

                    ForEach(Array(c.items.enumerated()), id: \.offset) { k, it in
                        card(c, it, k, k < cs.count ? cs[k] : 0).id(k).padding(.top, 4)
                    }
                    if done == c.items.count && !c.items.isEmpty {
                        Label(L("تقبّل الله منك"), systemImage: "checkmark.seal.fill").font(AppFont.ui(15, 700))
                            .foregroundColor(Palette.goldDeep).frame(maxWidth: .infinity).padding(.top, 6)
                    }
                    Button { reset(c) } label: {
                        Text(L("إعادة العدّ")).font(AppFont.ui(14, 700)).foregroundColor(Palette.goldDeep).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    HStack {
                        if i > 0 {
                            NavigationLink(value: Screen.hisn(Hisn.chapters[i - 1].n)) {
                                Text(L("→ السابق")).font(AppFont.ui(14, 500)).foregroundColor(Palette.muted).frame(minHeight: 44)
                            }
                        }
                        Spacer()
                        if i < Hisn.chapters.count - 1 {
                            NavigationLink(value: Screen.hisn(Hisn.chapters[i + 1].n)) {
                                Text(L("التالي ←")).font(AppFont.ui(14, 700)).foregroundColor(Palette.ink).frame(minHeight: 44)
                            }
                        }
                    }
                    Text(L("من كتاب «حصن المسلم» للشيخ ") + Hisn.author + L(" رحمه الله"))
                        .font(AppFont.ui(12)).foregroundColor(Palette.muted).frame(maxWidth: .infinity).padding(.top, 6)
                }
                .padding(16)
            }
            .onChange(of: counts) { _ in
                guard lastTapped >= 0, lastTapped < counts.count, counts[lastTapped] >= c.items[lastTapped].count,
                      let next = counts.indices.first(where: { $0 > lastTapped && counts[$0] < c.items[$0].count }) else { return }
                withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(next, anchor: .top) }
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Hisn.toggleFav(c.n); fav = Hisn.favs.contains(c.n)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: { Image(systemName: fav ? "heart.fill" : "heart").foregroundColor(Palette.goldDeep) }
                .accessibilityLabel(fav ? L("في المفضلة") : L("أضف إلى المفضلة"))
            }
        }
        .onAppear { counts = Hisn.progress(c); fav = Hisn.favs.contains(c.n) }
    }

    private func card(_ c: HisnChapter, _ it: HisnItem, _ k: Int, _ v: Int) -> some View {
        let done = v >= it.count
        return VStack(alignment: .leading, spacing: 10) {
            Button { tap(c, k) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Spacer()
                        Text(done ? L("✓ تم") : ar(v) + " / " + ar(it.count))
                            .font(AppFont.ui(13, 700))
                            .foregroundColor(done ? Palette.logoBg : .white)
                            .padding(.horizontal, 12).padding(.vertical, 4)
                            .background(Capsule().fill(done ? AnyShapeStyle(Palette.gold) : AnyShapeStyle(Palette.primaryGrad)))
                    }
                    if !it.note.isEmpty {
                        Text(it.note).font(AppFont.ui(13, 700)).foregroundColor(Palette.goldKey)
                    }
                    it.display(it.plain.count > 1500 ? 17 : it.plain.count > 400 ? 18 : 21).foregroundColor(Palette.ink)
                        .lineSpacing(6).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    if it.count > 1 {
                        Text(Hisn.repLabel(it.count)).font(AppFont.ui(13, 500)).foregroundColor(Palette.muted)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(it.plain)
            .accessibilityValue(done ? L("تم") : ar(v) + L(" من ") + ar(it.count))
            .accessibilityHint(L("اضغط مرتين للعدّ"))

            if !it.fadl.isEmpty {
                Text(it.fadl).font(AppFont.ui(13, 500)).foregroundColor(Palette.goldKey).lineSpacing(3)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Palette.chip))
            }
            Rectangle().fill(Palette.ivoryBorder).frame(height: 1)
            HStack(spacing: 6) {
                Text(ar(it.source) + (it.grade.isEmpty ? "" : L(" · ") + it.grade))
                    .font(AppFont.ui(12)).foregroundColor(Palette.muted).lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                tool("doc.on.doc", L("نسخ")) {
                    UIPasteboard.general.string = it.plain + (it.source.isEmpty ? "" : "\n[" + it.source + "]")
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                tool("photo", L("مشاركة كصورة")) { shareImage(c, it) }
                tool("square.and.arrow.up", L("مشاركة")) { Share.present([Hisn.shareText(c, it)]) }
            }
        }
        .padding(16)
        .card(done ? Palette.chip : Palette.ivory, border: done ? Palette.gold : Palette.ivoryBorder, radius: 20)
    }

    private func tool(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 15, weight: .medium)).foregroundColor(Palette.ink)
                .frame(width: 44, height: 44).card(radius: 12)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func tap(_ c: HisnChapter, _ k: Int) {
        var cs = counts.count == c.items.count ? counts : Hisn.progress(c)
        guard cs[k] < c.items[k].count else { return }
        cs[k] += 1
        UIImpactFeedbackGenerator(style: cs[k] >= c.items[k].count ? .medium : .light).impactOccurred()
        lastTapped = k
        counts = cs
        Hisn.save(c, cs)
    }

    private func reset(_ c: HisnChapter) {
        lastTapped = -1
        counts = Array(repeating: 0, count: c.items.count)
        Hisn.save(c, counts)
    }

    @MainActor private func shareImage(_ c: HisnChapter, _ it: HisnItem) {
        let r = ImageRenderer(content: HisnShareCard(chapter: c, item: it).environment(\.layoutDirection, .rightToLeft))
        r.scale = 3
        if let img = r.uiImage { Share.present([img, Hisn.shareText(c, it)]) } else { Share.present([Hisn.shareText(c, it)]) }
    }
}

/** بطاقة المشاركة: عاجية بإطار مزدوج ونجوم في الأركان (٣٦٠×٤٥٠ بمقياس ٣ = ١٠٨٠×١٣٥٠ كما في أندرويد) */
struct HisnShareCard: View {
    let chapter: HisnChapter
    let item: HisnItem

    private func star() -> some View {
        ZStack {
            Circle().fill(Color(hex: 0xFFFDF8)).frame(width: 20, height: 20)
            Rectangle().fill(Color(hex: 0xC9A876)).frame(width: 10, height: 10)
            Rectangle().fill(Color(hex: 0xC9A876)).frame(width: 10, height: 10).rotationEffect(.degrees(45))
            Circle().fill(Color(hex: 0x123640)).frame(width: 4, height: 4)
        }
    }

    var body: some View {
        let len = item.plain.count
        let size: CGFloat = len > 420 ? 13 : len > 240 ? 16 : len > 120 ? 19 : 23
        ZStack {
            Color(hex: 0xFFFDF8)
            Rectangle().stroke(Color(hex: 0x123640), lineWidth: 2).padding(16)
            Rectangle().stroke(Color(hex: 0xC9A876), lineWidth: 0.8).padding(22)
            VStack { HStack { star(); Spacer(); star() }; Spacer(); HStack { star(); Spacer(); star() } }.padding(6)
            VStack(spacing: 10) {
                Text(L("من حصن المسلم")).font(AppFont.ui(11.5, 700)).foregroundColor(Color(hex: 0x8A6A33))
                Text(chapter.plain).font(AppFont.ui(14, 700)).foregroundColor(Color(hex: 0x16353D)).multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    Rectangle().fill(Color(hex: 0xC9A876)).frame(width: 36, height: 1)
                    Rectangle().stroke(Color(hex: 0xC9A876), lineWidth: 1).frame(width: 8, height: 8).rotationEffect(.degrees(45))
                    Rectangle().fill(Color(hex: 0xC9A876)).frame(width: 36, height: 1)
                }
                Spacer(minLength: 4)
                item.display(size).foregroundColor(Color(hex: 0x123640))
                    .multilineTextAlignment(.center).lineSpacing(size * 0.45).minimumScaleFactor(0.5)
                Spacer(minLength: 4)
                Text((item.count > 1 ? Hisn.repLabel(item.count) + L(" · ") : "") + ar(item.source))
                    .font(AppFont.ui(10)).foregroundColor(Color(hex: 0x5D747C)).multilineTextAlignment(.center).lineLimit(2)
                Rectangle().fill(Color(hex: 0xEFE4CF)).frame(height: 1)
                HStack(spacing: 6) {
                    HisnGlyph().stroke(Color(hex: 0x123640), style: StrokeStyle(lineWidth: 1.4, lineJoin: .round)).frame(width: 16, height: 16)
                    Text(L("القرآن حول العالم") + "  ·  7awlalaalam.com").font(AppFont.ui(11, 700)).foregroundColor(Color(hex: 0x16353D))
                }
            }
            .padding(.horizontal, 40).padding(.vertical, 44)
        }
        .frame(width: 360, height: 450)
    }
}
