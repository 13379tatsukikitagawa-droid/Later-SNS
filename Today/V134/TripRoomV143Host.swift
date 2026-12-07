import SwiftUI
import SwiftData

// v143 Phase 4:Trip の 中(`TripRoomV143View`)に、QR の シート・写真ビューア・Recap を つなぐ。
// データは 今の LaterGroup から 毎回 作る(中の 仕組みは 変えない)。

struct TripRoomV143Host: View {
    let group: LaterGroup
    var me: UserProfile?
    var unread: Int
    /// 段階58:下の トークの バーの 1行
    var lastChat: TripRoomV143Data.LastChat? = nil
    var onClose: () -> Void
    var onShoot: () -> Void
    var onChat: () -> Void
    var onSettings: () -> Void
    /// 段階58:「…」の ぬける(長押しの 確認へ 直接)
    var onLeave: () -> Void = {}

    @State private var showQR = false
    @State private var showMine = false
    @State private var viewer: ViewerRequest?
    @State private var recap: RecapRequest?
    @State private var toast: String?

    private struct ViewerRequest: Identifiable { let id = UUID(); let day: Int; let index: Int }
    private struct RecapRequest: Identifiable { let id = UUID(); let day: Int? }

    private var data: TripRoomV143Data { TripRoomV143Builder.data(group: group, me: me, now: Date(), unread: unread, lastChat: lastChat) }

    var body: some View {
        let d = data
        TripRoomV143View(
            // 段階58:メンバーを 追加 = この Trip の 新しい QR(古い「TRIP PASS」の 券へは 行かない)
            data: d, onClose: onClose, onShoot: onShoot, onChat: onChat, onInvite: { showQR = true }, onSettings: onSettings, onLeave: onLeave,
            onQR: { showQR = true },
            onRecap: { day in openRecap(day, data: d) },
            onOpenPhoto: { day, index in viewer = ViewerRequest(day: day, index: index) },
            onOpenMyProfile: { showMine = true }
        )
        .overlay(alignment: .top) {
            if let toast { Text(toast).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink).padding(.horizontal, 16).frame(minHeight: 38).ltGlass(in: Capsule()).padding(.top, 70).transition(.opacity) }
        }
        .fullScreenCover(isPresented: $showMine) { ProfileV82Host(onBack: { showMine = false }, onShoot: { showMine = false }) }       // v147 S12:自分の 顔 → 自分の Profile(もどると 同じ 日・同じ 場所)
        .fullScreenCover(isPresented: $showQR) { TripQRChekiHostV147(group: group, me: me) { showQR = false } }       // v147 S13:プロフィール QR と 同じ 全画面
        .fullScreenCover(item: $viewer) { v in
            // Trip の 写真は ストーリーではなく この ビューア
            let photos = d.days.first { $0.number == v.day }?.photos.filter(\.developed) ?? []
            TripPhotoViewerV143(dayNumber: v.day, photos: photos, startIndex: v.index, onClose: { viewer = nil },
                                onTalk: { _ in viewer = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onChat() } })
        }
        .fullScreenCover(item: $recap) { r in
            recapView(for: r, data: d)
        }
    }

    /// Recap は 1日目の 写真が ひらく 朝から できる。それより 前は「できない」
    private func openRecap(_ day: Int?, data d: TripRoomV143Data) {
        let ready = d.days.contains { $0.state == .opened && $0.photos.contains(where: \.developed) }
        guard ready else {
            LTHaptics.play(.warning)
            withAnimation { toast = "Recapは、1日目の写真がひらく朝にできます" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation { toast = nil } }
            return
        }
        recap = RecapRequest(day: day)
    }

    private func recapView(for r: RecapRequest, data d: TripRoomV143Data) -> some View {
        let f = DateFormatter(); f.dateFormat = "M.d"
        let source = d.days.filter { $0.state == .opened && (r.day == nil || $0.number == r.day) }
        let days = source.map { day -> (number: Int, date: Date, photos: [RecapPhotoV143]) in
            let ps = day.photos.filter(\.developed).map { p in
                RecapPhotoV143(id: p.id, image: V64Images.image(key: "trp\(p.id)", data: p.imageData, maxPixel: 900), takenBy: p.author, place: p.place ?? "", time: HomeV134Rules.clock(p.captured))
            }
            return (day.number, day.date, ps)
        }.filter { !$0.photos.isEmpty }
        let scenes = RecapSceneV143.build(days: days, oneDay: r.day != nil)
        let range = [d.start, d.end].compactMap { $0 }.map { f.string(from: $0) }.joined(separator: " – ")
        return TripRecapV143View(destCode: d.destCode, name: d.name, range: range, people: d.members.count, scenes: scenes) { recap = nil }
    }
}
