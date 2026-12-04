import SwiftUI

/// 招待リンク(/i/<コード>)を ひらいた 時の カード。名前・@ID・[Friend に なる]。押すと その場で Friend(招待した 人に 通知)。
struct InviteLinkSheetV153: View {
    let code: String
    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase = .loading
    @State private var busy = false
    enum Phase: Equatable { case loading, ready(name: String, handle: String, story: Bool), done(name: String), requested(name: String), missing, limited, failed }

    var body: some View {
        VStack(spacing: 14) {
            Capsule().fill(.white.opacity(0.2)).frame(width: 36, height: 4).padding(.top, 8)
            switch phase {
            case .loading: ProgressView().tint(.white).padding(.vertical, 40)
            case .missing:
                Text("リンクの 期限が 切れました").font(Typo.ui(800, 17)).foregroundStyle(.white).padding(.top, 20)
                Text("もう一度 送って もらって ください").font(Typo.ui(500, 13)).foregroundStyle(HV.gray)
            case .limited:
                Text("しばらく してから、もう一度").font(Typo.ui(800, 17)).foregroundStyle(.white).padding(.top, 20)
            case .failed:
                Text("つながりませんでした").font(Typo.ui(800, 17)).foregroundStyle(.white).padding(.top, 20)
                Button("もう一度") { Task { await load() } }.font(Typo.ui(700, 14)).foregroundStyle(HV.lime).frame(height: 44)
            case .ready(let name, let handle, let story):
                avatar(name)
                Text(name).font(Typo.ui(800, 20)).foregroundStyle(.white)
                Text("@\(handle)").font(Typo.ui(600, 14)).foregroundStyle(HV.gray)
                Text(story ? "に 申請して 友だちに なろう" : "から Friend の 招待").font(Typo.ui(500, 13)).foregroundStyle(HV.gray)
                // v165b:ストーリーの リンクは 申請制(承認されると 友だち)。LINE などの リンクは 今までどおり 即 Friend
                PopButton(title: busy ? "…" : (story ? "申請する" : "Friend に なる"), kind: .lime) { Task { await accept(name: name) } }.padding(.horizontal, 20).disabled(busy)
            case .requested(let name):
                avatar(name)
                Text("\(name)さんに申請しました").font(Typo.ui(800, 17)).foregroundStyle(.white)
                Text("承認されると 友だちに なります").font(Typo.ui(500, 13)).foregroundStyle(HV.gray)
            case .done(let name):
                avatar(name)
                Text("\(name)と友だちになりました").font(Typo.ui(800, 17)).foregroundStyle(.white)
            }
            Button("とじる") { dismiss() }.font(Typo.ui(700, 14)).foregroundStyle(HV.gray).frame(height: 44)
            Spacer(minLength: 8)
        }
        .frame(maxWidth: .infinity).background(Color(hex: "141516")).presentationDetents([.height(380)])
        .task { await load() }
    }

    private func avatar(_ name: String) -> some View {
        Text(String(name.prefix(1))).font(Typo.ui(800, 30)).foregroundStyle(HV.ink).frame(width: 84, height: 84).background(Color(hex: "C8F25A"), in: Circle()).padding(.top, 10)
    }

    private func load() async {
        phase = .loading
        switch await LattagInvite.preview(code: code) {
        case .found(let n, let h):
            let story = (await LattagInvite.previewFull(code: code))?.kind == .story
            phase = .ready(name: n, handle: h, story: story)
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "debugAutoAcceptInvite") { await accept(name: n) }        // 確認用:起動引数 -debugAutoAcceptInvite YES
            #endif
        case .notFound: phase = .missing
        case .failed: phase = .failed
        }
    }

    private func accept(name: String) async {
        busy = true; defer { busy = false }
        switch await LattagInvite.accept(code: code) {
        case .friends:
            LTHaptics.play(.posted); phase = .done(name: name)
            Task { await FriendFeedStore.shared.refreshRoster(announce: false); await FriendFeedStore.shared.refresh("招待を うけた") }       // v165:Friends に すぐ 出す(あとで もう一度 知らせない)
        case .requested: LTHaptics.play(.posted); phase = .requested(name: name)
        case .notFound: phase = .missing
        case .rateLimited: phase = .limited
        case .failed: phase = .failed
        }
    }
}
