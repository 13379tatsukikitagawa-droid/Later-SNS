import SwiftUI
import SwiftData

// v143 Phase 4:Trip の QR の シート(見本 90)。紙の カード「LATTAG TRIP + コード」→ 本当に 読める QR → 行き先・期間・人数
// →「読みこんだ人は、このTripに参加できる」→ [コピー] [送る] [保存]。
// 中身は `TripLinkV143`(短い リンク H / 長い リンク M)。コードは 見せる ためだけ(参加の 判定には 使わない)。

struct TripQRSheetV143: View {
    let group: LaterGroup
    var me: UserProfile?
    var onClose: () -> Void = {}

    @Environment(\.modelContext) private var context
    @State private var resolved: TripLinkV143.Resolved?
    @State private var failed = false
    @State private var showShare = false
    @State private var toast: String?
    @State private var saved: UIImage?

    private var code: String { TripV143Rules.code(name: group.name, id: group.id) }
    private var range: String {
        let f = DateFormatter(); f.dateFormat = "M.d"
        guard let s = group.tripStart, let e = group.tripEnd else { return "\(group.members.count)人" }
        return "\(f.string(from: s)) – \(f.string(from: e)) · \(group.members.count)人"
    }

    var body: some View {
        VStack(spacing: 14) {
            card.padding(.top, 24)
            HStack(spacing: 8) {
                Image(systemName: "lock").font(.system(size: 13, weight: .semibold))
                Text("読みこんだ人は、このTripに参加できる").font(LTFont.ui(15, weight: .semibold))
            }.foregroundStyle(LTColor.ink2)
            if resolved?.isShort == true {
                Text("このQRは、開いてから24時間ひらけます。").font(LTFont.ui(12.5)).foregroundStyle(LTColor.ink2)
            }
            HStack(spacing: 10) {
                action("link", "コピー") { if let t = resolved?.text { UIPasteboard.general.string = t; LTHaptics.play(.tap); flash("コピーしました") } }
                action("paperplane", "送る") { if resolved != nil { LTHaptics.play(.tap); showShare = true } }
                action("arrow.down.to.line", "保存") { saveImage() }
            }.padding(.horizontal, 16).padding(.top, 6)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .background(Color(hex6: 0x0B0B0D).ignoresSafeArea())
        .overlay(alignment: .top) {
            if let toast { Text(toast).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 38).ltGlass(in: Capsule()).padding(.top, 8).transition(.opacity) }
        }
        .preferredColorScheme(.dark)
        .task { await load() }
        .sheet(isPresented: $showShare) {
            if let t = resolved?.text {
                ShareSheet(activityItems: [InviteConfig.shareMessage(groupName: group.name, url: URL(string: t) ?? URL(string: "https://\(AppLinks.workerHost)")!)]) { _ in showShare = false }
            }
        }
    }

    private var stubDates: String { TripStubRulesV144.dates(start: group.tripStart, end: group.tripEnd) }

    /// v144 F4:半券(発券の あとと 同じ 物。幅 292・右上は コード・QR の 下は「N人が参加中」)
    private func stub(_ r: TripLinkV143.Resolved) -> TripStubView {
        TripStubView(code3: TripV143Rules.destinationCode(group.name), destination: group.name, dates: stubDates, shortCode: code, joinLink: r.text, correction: r.correction,
                     style: .sheet(members: group.members.count), width: 292)
    }

    private var card: some View {
        Group {
            if let resolved { stub(resolved) }
            else if failed {
                VStack(spacing: 8) { Image(systemName: "wifi.exclamationmark").font(.system(size: 28)); Text("QRをつくれませんでした").font(LTFont.ui(14, weight: .heavy)) }
                    .foregroundStyle(LTColor.paperInk2).frame(width: 292, height: 300).background(LTColor.paper, in: TripStubShape())
            } else { ProgressView().tint(LTColor.paperInk).frame(width: 292, height: 300).background(LTColor.paper, in: TripStubShape()) }
        }
    }

    private func action(_ symbol: String, _ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 8) { Image(systemName: symbol); Text(title).lineLimit(1) }
                .font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 54)
                .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LTColor.hairline2, lineWidth: 1))
        }.buttonStyle(PressShrinkStyle()).disabled(resolved == nil)
    }

    private func load() async {
        if let r = await TripLinkV143.resolve(group: group, me: me, context: context) { resolved = r } else { failed = true }
    }

    @MainActor private func saveImage() {
        guard let resolved else { return }
        let r = ImageRenderer(content: stub(resolved).padding(24).background(Color(hex6: 0x0B0B0D)))
        r.scale = 3
        guard let img = r.uiImage else { return }
        UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
        LTHaptics.play(.tap)
        flash("保存しました")
    }

    private func flash(_ t: String) {
        withAnimation { toast = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation { toast = nil } }
    }
}
