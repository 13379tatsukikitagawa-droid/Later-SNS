import SwiftUI

// v136 → v172:［友だちをよぶ］の シート(4行の リスト)。ストーリーに 貼る 画像は 自分の カード(InviteCardArtV136)を 縦長に した 物。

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

/// v172 C2:封筒を 押した 時の シート = 4行の リスト(LINEで送る / QRを見せる / リンクをコピー / ストーリーに貼る + あとで)。
/// 中の 動き(direct と story の リンクの 分け方 ・ ストーリーの 画像 ・ LINE が 無い 時の 共有シート ・ 送れた 時の トースト)は v136 の まま。
/// 決まり5:LINE ・ QR ・ リンク = すぐ友だち(direct)、ストーリー = 申請 → 承認(story)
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
    /// QR を 見せる(シートを 閉じて 自分の QR の 全画面へ)
    var onShowQR: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.ltToast) private var toast
    @State private var shareItems: [Any]?
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule().fill(Color.white.opacity(0.25)).frame(width: 38, height: 5).frame(maxWidth: .infinity).padding(.top, 10).accessibilityHidden(true)
            // v172 C2:見出しは 英語の セリフ(読み上げは「友だちをよぶ」)
            Text(LTCopy.inviteSheetHeading).font(Typo.title(34)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 16)
                .accessibilityLabel(LTCopy.inviteSheetTitle).accessibilityAddTraits(.isHeader)
            Text(LTCopy.inviteSheetSub).font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(LTColor.ink2).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 8).padding(.bottom, 4)
            group(LTCopy.inviteSheetDirect)
            row(title: LTCopy.inviteSheetLine, note: LTCopy.inviteSheetDirect, id: "invite.line") { lineMark } action: { LTHaptics.play(.tap); sendLine() }
            row(title: LTCopy.inviteSheetQr, note: LTCopy.inviteSheetDirect, id: "invite.qr") { icon("qrcode") } action: { LTHaptics.play(.tap); onShowQR() }
            row(title: copied ? LTCopy.inviteSheetCopied : LTCopy.inviteSheetLink, note: LTCopy.inviteSheetDirect, id: "invite.link", last: true) { icon(copied ? "checkmark" : "link") } action: {
                LTHaptics.play(.posted); UIPasteboard.general.string = text; copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            }
            group(LTCopy.inviteSheetApprove)
            row(title: LTCopy.inviteSheetStory, note: LTCopy.inviteSheetApprove, id: "invite.story", last: true) { icon("plus.rectangle.portrait") } action: { LTHaptics.play(.tap); shareStory() }
            Button { LTHaptics.play(.tap); dismiss() } label: {
                Text(LTCopy.inviteSheetLater).font(LTFont.ui(14, weight: .black)).foregroundStyle(LTColor.ink2).padding(.horizontal, 20).frame(minHeight: 44)
            }.buttonStyle(.plain).frame(maxWidth: .infinity).padding(.top, 6)
        }
        .padding(.horizontal, 22).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .preferredColorScheme(.dark)
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
            ShareSheet(activityItems: shareItems ?? []) { done in
                shareItems = nil
                if done { NotifAskCenter.inviteSent() }
                if let t = InviteSentRulesV21.toast(completed: done) { toast(t, kind: .success) }      // F-D-18:送れた 時 だけ 1回
            }.presentationDetents([.medium, .large])
        }
    }

    /// 行の まとまりの 見出し(「すぐ友だち」「承認してから」+ 点線)
    private func group(_ t: String) -> some View {
        HStack(spacing: 8) {
            Text(t).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2).fixedSize()
            Line().stroke(LTColor.hairline, style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1)
        }
        .padding(.top, 14).padding(.bottom, 2)
        .accessibilityHidden(true)                                    // 各 行の 値で 読む
    }

    private struct Line: Shape { func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p } }

    private func row<I: View>(title: String, note: String, id: String, last: Bool = false, @ViewBuilder icon: () -> I, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                icon().frame(width: 28, height: 28)
                Text(title).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.8)
                    .contentTransition(.opacity)
                Spacer(minLength: 8)
                Image(systemName: "arrow.right").font(LTFont.fixed(15, weight: .regular)).foregroundStyle(LTColor.ink2).accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .overlay(alignment: .bottom) { if !last { Rectangle().fill(LTColor.hairline).frame(height: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleV147(scale: 0.98))
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(note).accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(id)
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(LTFont.fixed(19, weight: .regular)).foregroundStyle(.white).frame(width: 28, height: 28)
    }

    private var lineMark: some View {
        Image(systemName: "message.fill").font(LTFont.fixed(13, weight: .bold)).foregroundStyle(.white)
            .frame(width: 28, height: 28).background(LTColor.lineV172, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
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
