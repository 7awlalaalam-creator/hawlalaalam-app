// يُضاف إلى نسخة التصوير على GitHub فقط (سير العمل ios-shots)، ولا يدخل في التطبيق المنشور.
import SwiftUI
import UIKit

@MainActor
enum ShotHelper {
    static func run() {
        let s = UserDefaults.standard.string(forKey: "shot") ?? ""
        switch s {
        case "khatma":
            var p = Khatma.Plan()
            p.days = 30
            Khatma.start(p)
            for pg in 1...46 { Khatma.onPage(pg) }
        case "player":
            Task { @MainActor in
                let c = ListenCatalog.shared
                await c.load()
                guard let r = c.reciters.first(where: { $0.name.contains("ماهر") }) ?? c.reciters.first,
                      let m = r.moshaf.first else { return }
                let t = ListenCatalog.tracks(r, m)
                let i = t.firstIndex(where: { $0.surah == 36 }) ?? 0
                AudioPlayer.shared.play(queue: t, start: i)
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                present(NowPlayingView().environment(\.layoutDirection, Lang.dir))
            }
        case "versecard":
            Task { @MainActor in
                let v = await AppState.fetchVerse() ?? AppState.cachedVerse()
                guard let v else { return }
                present(ZStack {
                    Color(hex: 0x0E2C31).ignoresSafeArea()
                    VerseShareCard(verse: v).environment(\.layoutDirection, .rightToLeft)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                        .padding(22)
                }, full: true)
            }
        default: break
        }
    }

    static func present<V: View>(_ v: V, full: Bool = false) {
        guard let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first,
              var top = w.rootViewController else { return }
        while let p = top.presentedViewController { top = p }
        let h = UIHostingController(rootView: v)
        if full { h.modalPresentationStyle = .fullScreen }
        top.present(h, animated: false)
    }
}
