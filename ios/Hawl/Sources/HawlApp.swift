import SwiftUI

@main
struct HawlApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state = AppState.shared
    @Environment(\.scenePhase) private var phase
    static var routeOpened = false

    init() {
        // شريط التبويب بخط التطبيق وألوانه
        let item = UITabBarItemAppearance()
        let f = UIFont(name: "Tajawal-Medium", size: 11) ?? .systemFont(ofSize: 11)
        let gold = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0xC9A876) : UIColor(hex: 0x9A7332) }
        let muted = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x8FA6AC) : UIColor(hex: 0x5D747C) }
        item.normal.titleTextAttributes = [.font: f, .foregroundColor: muted]
        item.normal.iconColor = muted
        item.selected.titleTextAttributes = [.font: f, .foregroundColor: gold]
        item.selected.iconColor = gold
        let tab = UITabBarAppearance()
        tab.configureWithDefaultBackground()
        tab.stackedLayoutAppearance = item
        tab.inlineLayoutAppearance = item
        tab.compactInlineLayoutAppearance = item
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        let nav = UINavigationBarAppearance()
        nav.configureWithDefaultBackground()
        if let t = UIFont(name: "Tajawal-Bold", size: 17) { nav.titleTextAttributes = [.font: t] }
        if let t = UIFont(name: "Tajawal-Bold", size: 30) { nav.largeTitleTextAttributes = [.font: t] }
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        WebConfig.prepareRules()
        CrashReports.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(state)
                .environment(\.layoutDirection, Lang.dir)
                .environment(\.locale, Lang.locale)
                .preferredColorScheme(state.colorScheme)
                .tint(Palette.goldDeep)
                .onOpenURL { url in state.open(url) }
        }
        .onChange(of: phase) { p in
            if p == .active { becameActive(); ScreenAwake.poke() }
            if p == .background { ScreenAwake.background(); Background.schedule(); SpeechService.shared.stopIfActive(); CloudSync.push() }
        }
    }

    private func becameActive() {
        WatchSync.shared.start()
        CloudSync.start()                            // نسحب ما في iCloud أولًا، ولا يُرفع شيء إلا إذا تغيّرت بيانات هذا الجهاز
        Task { await state.refreshVerse() }
        state.foreground()                           // نجدد التنبيهات القادمة ونحدّث الويدجت (مرة كل ٣٠ دقيقة على الأكثر)
        Announce.checkSoon()
        Stats.syncSoon()                 // لا يرسل شيئًا إلا بموافقة «الخريطة» أو رمز دعوة
        LocationService.shared.refreshIfStale()      // state.changed() أعلاه يحدّث نشاط الصلاة الحيّ أيضًا
        if let s = AppDelegate.pendingShortcut, let u = URL(string: s) {
            AppDelegate.pendingShortcut = nil
            state.handleDeepLink(u)
        }
        // لقطات المتجر الآلية: تُفتح الشاشة مباشرة من وسيط التشغيل (-open_route khatma) دون نافذة «فتح في…؟»
        if !HawlApp.routeOpened, let r = UserDefaults.standard.string(forKey: "open_route"), !r.isEmpty,
           let u = URL(string: "hawlapp://" + r) {
            HawlApp.routeOpened = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { state.handleDeepLink(u) }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        TabView(selection: $state.tab) {
            NavigationStack(path: $state.todayPath) {
                TodayView().navigationDestination(for: Screen.self) { ScreenView(screen: $0) }
            }
            .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
            .tabItem { Label(L("اليوم"), systemImage: "house") }
            .tag(AppState.Tab.today)

            NavigationStack { MushafScreen() }
                .tabItem { Label(L("المصحف"), systemImage: "book") }
                .tag(AppState.Tab.mushaf)

            NavigationStack(path: $state.listenPath) {
                ListenView().navigationDestination(for: Screen.self) { ScreenView(screen: $0) }
            }
                .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
                .tabItem { Label(L("الاستماع"), systemImage: "headphones") }
                .tag(AppState.Tab.listen)

            NavigationStack(path: $state.toolsPath) {
                ToolsView().navigationDestination(for: Screen.self) { ScreenView(screen: $0) }
            }
            .safeAreaInset(edge: .bottom) { MiniPlayerBar() }
            .tabItem { Label(L("الأدوات"), systemImage: "square.grid.2x2") }
            .tag(AppState.Tab.tools)
        }
        .overlay { ToastOverlay() }
        .sheet(isPresented: $state.showPrayerAzkar) {
            NavigationStack { PrayerAzkarView() }
                .environment(\.layoutDirection, Lang.dir)
        }
        .fullScreenCover(isPresented: $state.showWelcome) {
            WelcomeView()
                .environmentObject(state)
                .environment(\.layoutDirection, Lang.dir)
        }
        .sheet(isPresented: $state.showTour) {
            FeaturesView()
                .environment(\.layoutDirection, Lang.dir)
        }
    }
}

/** الشاشة المطلوبة بالقيمة (من الروابط والإشعارات والويدجت) */
struct ScreenView: View {
    let screen: Screen

    var body: some View {
        switch screen {
        case .web(let url, let title):
            if let native = NativeRoute.screen(for: url) { AnyView(ScreenView(screen: native)) } else { AnyView(WebScreen(title: title, url: url)) }
        case .khatma: KhatmaView()
        case .settings: SettingsView(notificationsOnly: false)
        case .notifications: SettingsView(notificationsOnly: true)
        case .qibla: QiblaView()
        case .tasbeeh: TasbeehView()
        case .mood(let m): MoodView(initial: m)
        case .downloads: DownloadsView()
        case .prayerTimes: PrayerTimesView()
        case .index: IndexView()
        case .prayerAzkar: PrayerAzkarView()
        case .dedicate: DedicateView()
        case .player(let url): PlayerView(url: url)
        case .journey: JourneyView()
        case .azkar(let s): AzkarView(section: s)
        case .hisn(let n):
            if let n { HisnChapterView(n: n).id(n) } else { HisnIndexView() }
        case .tafsir(let s, let a): TafsirView(surah: s, ayah: a)
        case .family(let id): FamilyListView(openID: id)
        case .reciter(let id): ReciterView(id: id)
        case .backup: BackupView()
        case .news: NewsView()
        case .articles: ArticlesView()
        case .article(let id, let url): ArticleView(id: id, url: url)
        case .hadith: HadithView()
        case .hadithBook(let k, let b): HadithView(key: k, bookID: b)
        case .hadithDetail(let k, let n): HadithDetailView(key: k, num: n)
        case .mosque: MosqueView()
        case .privacy: PrivacyView()
        case .adhanCheck: AdhanCheckView()
        case .impact: ImpactView()
        case .worldMap: WorldMapView()
        case .mosques: MosquesView()
        }
    }
}

/** تبويب المصحف: الصفحة المطلوبة أو حيث توقف القارئ */
struct MushafScreen: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var page: Int = 0
    @State private var extra = ""                  // «hifz=1» أو «find=1» مع رقم طلب ليُعاد التحميل كل مرة
    @State private var extraID = 0
    @State private var requestID = 0               // كل طلب صفحة صريح يُنفَّذ ولو كانت نفس الصفحة المطلوبة سابقًا

    var body: some View {
        // الصفحة تُحدَّد مرة عند الفتح أو عند طلب صريح (الفهرس، «أكمل القراءة»)؛ التنقل داخل المصحف لا يعيد تحميله
        MushafWebView(page: page == 0 ? Khatma.lastMushafPage() : page, night: scheme == .dark, zoom: state.textZoom,
                      extra: extra, extraID: extraID, requestID: requestID)
            .background(Palette.page.ignoresSafeArea())
            .navigationTitle(L("المصحف"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink { IndexView() } label: {
                        Label(L("الفهرس"), systemImage: "list.bullet").labelStyle(.titleAndIcon).font(AppFont.ui(15, 700))
                    }
                }
            }
            .keepScreenOn()
            .toolbar(state.mushafImmersive ? .hidden : .visible, for: .navigationBar)
            .toolbar(state.mushafImmersive ? .hidden : .visible, for: .tabBar)
            .statusBarHidden(state.mushafImmersive)
            .onAppear {
                if page == 0 { page = Khatma.lastMushafPage() }
                consumeRequest()
                AppDelegate.setOrientations(.allButUpsideDown)        // المصحف: يدور بالعرض لخط أكبر
            }
            .onChange(of: state.mushafRequest) { _ in consumeRequest() }
            .onChange(of: state.restoreToken) { _ in extra = ""; extraID += 1 }   // بعد الاستعادة: تُحمَّل الصفحة بحالتها
            // الانتقال إلى تبويب آخر لا يزيل صفحة المصحف: نوقف الميكروفون صراحة
            .onDisappear {
                SpeechService.shared.stopIfActive(); state.mushafImmersive = false
                AppDelegate.setOrientations(.portrait, rotateTo: .portrait)
            }
    }

    private func consumeRequest() {
        if let p = state.mushafRequest {
            page = p
            requestID += 1
            state.mushafRequest = nil
        }
        if let e = state.mushafExtra {
            extra = e
            extraID += 1
            state.mushafExtra = nil
        }
    }
}
