import SwiftUI

// v136:#レンズを 長押し → 下から 出る 招待カード。自分の きのう(ぼかし)・ # ・ 名前 ・ @ID ・ リンク。
// ボタン:LINEで送る(ライム)/ ストーリー(カードを 縦長の 画像にして 共有シートへ)/ コピー。小さく「写真を変える」→ 今の INVITE 画面。

enum InviteCardRulesV136 {
    /// LINE の 送る 画面を ひらく URL。LINE が 入って いない 端末では nil(→ 共有シートへ)。
    static func lineURL(text: String) -> URL? {
        let enc = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "line://msg/text/\(enc)")
    }
    /// カードに 出す リンク(https:// は かくす)
    static func displayLink(_ url: URL) -> String {
        url.absoluteString.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "")
    }
    /// 段階22(F-Z-20 ・ 決まり5):ストーリーには 画像と 申請の リンクの 文だけ(すぐ友だちの 文は 入れない)
    static func storyItems(image: UIImage?, storyText: String?) -> [Any]? {
        let items: [Any] = [image as Any?, storyText as Any?].compactMap { $0 }
        return items.isEmpty ? nil : items
    }
    /// 名前が ない 人にも カードは 作れる
    static func shownName(_ name: String) -> String { name.trimmingCharacters(in: .whitespaces).isEmpty ? "Friend" : name }
}

/// v148 S6:Home の 招待カード = 自分の チェキ(写真・手書きの 名前・右下に 小さく Lattag)+ @ID + タグ3つ。
/// プロフィールの 写真・名前・@ID・タグを そのまま 読む(コピーを 持たない)。長い リンクは 見せない。
struct InviteCardArtV136: View {
    var name: String
    var handle: String
    var tags: [String] = []
    var photo: UIImage?
    var develop = false

    var body: some View {
        VStack(spacing: 0) {
            ProfileHeroCardV147(name: InviteCardRulesV136.shownName(name), initial: String(InviteCardRulesV136.shownName(name).prefix(1)), hue: AvatarHueV147.of(handle.isEmpty ? name : handle),
                                photo: photo.map(ChekiTexture.apply), photoDate: nil, width: 224, nameSize: 26, develop: develop)
                .overlay(alignment: .bottomTrailing) {
                    Image("LattagWordmark").renderingMode(.template).resizable().scaledToFit().frame(height: 13)
                        .foregroundStyle(Color(hex6: 0x2B2823)).opacity(0.42).padding(.trailing, 16).padding(.bottom, 20).accessibilityHidden(true)
                }
            if !handle.isEmpty { Text("@\(handle)").font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2).padding(.top, 16) }
            if !tags.isEmpty {
                HStack(spacing: 6) { ForEach(Array(tags.prefix(3).enumerated()), id: \.offset) { _, t in ProfileTagChipV147(text: t) } }.padding(.top, 10)
            }
        }
    }
}

/// ストーリー用の 画像(9:16 の 黒地に カード。ストーリーに 出す 時だけ 下に 1行 焼きこむ)
struct InviteCardStoryV148: View {
    var name: String; var handle: String; var tags: [String]; var photo: UIImage?
    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 22) {
                InviteCardArtV136(name: name, handle: handle, tags: tags, photo: photo)
                Text("あしたの 9:00 に、いっしょに見よう").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(.white.opacity(0.85))
            }
        }.frame(width: 270, height: 480)
    }
}

struct InviteCardSheetV136: View {
    var name: String
    var handle: String
    var link: URL
    var text: String
    /// 段階22(F-Z-20 ・ 決まり5):ストーリーに 貼る 時の 文(申請 → 承認の リンク)。nil = 画像だけ(すぐ友だちの リンクは 渡さない)
    var storyText: String? = nil
    /// LINE が ない 時の 共有シート:行き先で direct / story を 分ける 中身(nil = text)
    var shareItem: LattagShareItem? = nil
    var tags: [String] = []
    var photo: UIImage?
    var onChangePhoto: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.ltToast) private var toast
    @State private var shareItems: [Any]?
    @State private var copied = false
    @State private var appear = false

    var body: some View {
        VStack(spacing: 0) {
            InviteCardArtV136(name: name, handle: handle, tags: tags, photo: photo, develop: true)
                .scaleEffect(appear ? 1 : 0.94).offset(y: appear ? 0 : 30).opacity(appear ? 1 : 0)
                .padding(.top, 36)
                .accessibilityElement(children: .ignore).accessibilityLabel("\(InviteCardRulesV136.shownName(name))さんの招待カード")
            Spacer(minLength: 16)
            VStack(spacing: 8) {
                Button { LTHaptics.play(.tap); sendLine() } label: {
                    Label("LINEで送る", systemImage: "paperplane.fill").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                        .frame(maxWidth: .infinity).frame(height: 50).background(LTColor.lime, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
                }.buttonStyle(HVPress(scale: 0.97))
                HStack(spacing: 8) {
                    secondary("square.and.arrow.up", "ストーリー") { LTHaptics.play(.tap); shareStory() }
                    secondary(copied ? "checkmark" : "link", copied ? "コピーしました" : "コピー") {
                        LTHaptics.play(.posted); UIPasteboard.general.string = text; copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    }
                }
                Button { LTHaptics.play(.tap); onChangePhoto() } label: {
                    Text("写真を変える").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).frame(height: 44).frame(maxWidth: .infinity)
                }.buttonStyle(.plain)
            }.padding(.horizontal, 18).padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity).background(LTColor.sheet.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) { appear = true } }
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            ShareSheet(activityItems: shareItems ?? []) { done in
                shareItems = nil
                if done { NotifAskCenter.inviteSent() }
                if let t = InviteSentRulesV21.toast(completed: done) { toast(t, kind: .success) }      // F-D-18:送れた 時 だけ 1回
            }.presentationDetents([.medium, .large])
        }
    }

    private func secondary(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity).frame(height: 50).background(LTColor.surface3, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        }.buttonStyle(HVPress(scale: 0.97))
    }

    private func sendLine() {
        if let u = InviteCardRulesV136.lineURL(text: text), UIApplication.shared.canOpenURL(u) { UIApplication.shared.open(u, options: [:]) { ok in if ok { NotifAskCenter.shared.noteInviteHandOff() } } }   // F-A-12:LINE が ひらけた 時 だけ。もどった 時に 1回
        else { shareItems = [shareItem.map { $0 as Any } ?? text] }
    }

    /// カードを 1080×1920 の 画像にして 共有シートへ(Instagram の ストーリーも ここから)
    private func shareStory() {
        let img = LTExportImage.uiImage(scale: 4) { InviteCardStoryV148(name: name, handle: handle, tags: tags, photo: photo) }   // 段階26:字は 標準の 大きさ
        shareItems = InviteCardRulesV136.storyItems(image: img, storyText: storyText)
    }
}
