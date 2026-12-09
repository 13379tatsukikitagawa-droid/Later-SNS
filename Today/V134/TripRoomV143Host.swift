import SwiftUI
import SwiftData

// v143 Phase 4:Trip の 中(`TripRoomV143View`)に、QR の シート・写真ビューア・Recap を つなぐ。
// 段階63:データは 中身が 変わった 時 だけ 作りなおす(TripRoomMemoS63)。Trip カメラの 2ページ目(アルバム)でも 使う(onShoot = nil で レンズを 出さない)。

struct TripRoomV143Host: View {
    let group: LaterGroup
    var me: UserProfile?
    var unread: Int
    /// 段階58:下の トークの バーの 1行
    var lastChat: TripRoomV143Data.LastChat? = nil
    var onClose: () -> Void
    /// 段階63:nil = 「Trip で 撮る」を 出さない(Trip カメラの アルバムの ページ)
    var onShoot: (() -> Void)?
    var onChat: () -> Void
    var onSettings: () -> Void
    /// 段階58:「…」の ぬける(長押しの 確認へ 直接)
    var onLeave: () -> Void = {}

    @State private var showQR = false
    @State private var showMine = false
    @State private var viewer: ViewerRequest?
    @State private var recap: RecapRequest?
    @State private var toast: String?
    @State private var memo = TripRoomMemoS63()

    private struct ViewerRequest: Identifiable { let id = UUID(); let day: Int; let index: Int }
    private struct RecapRequest: Identifiable { let id = UUID(); let day: Int? }

    private var data: TripRoomV143Data { memo.data(group: group, me: me, now: Date(), unread: unread, lastChat: lastChat) }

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
            withAnimation { toast = String(localized: "Recapは、1日目の写真がひらく朝にできます") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation { toast = nil } }
            return
        }
        recap = RecapRequest(day: day)
    }

    private func recapView(for r: RecapRequest, data d: TripRoomV143Data) -> some View {
        let f = TripRoomFormatS63.monthDay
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

/// 段階63:部屋の データを 覚えて おく(写真 ・ メンバー ・ 日にち ・ 9:00 が 変わった 時 だけ 作りなおす)。
/// 見張りの ため 毎回 さわるのは 写真の 小さな 値 だけ(画像の 本体は 作りなおす 時 だけ 読む)
@MainActor
final class TripRoomMemoS63 {
    private var key: Int?
    private var cached: TripRoomV143Data?

    func data(group: LaterGroup, me: UserProfile?, now: Date, unread: Int, lastChat: TripRoomV143Data.LastChat?, cal: Calendar = .current) -> TripRoomV143Data {
        let k = Self.signature(group: group, me: me, now: now, unread: unread, lastChat: lastChat, cal: cal)
        if k == key, let cached { return cached }
        let d = TripRoomV143Builder.data(group: group, me: me, now: now, unread: unread, lastChat: lastChat, cal: cal)
        key = k
        cached = d
        return d
    }

    static func signature(group: LaterGroup, me: UserProfile?, now: Date, unread: Int, lastChat: TripRoomV143Data.LastChat?, cal: Calendar = .current) -> Int {
        var h = Hasher()
        h.combine(group.name)
        h.combine(group.tripStart)
        h.combine(group.tripEnd)
        h.combine(group.creationDate)
        h.combine(me?.id)
        h.combine(unread)
        h.combine(lastChat?.name)
        h.combine(lastChat?.text)
        h.combine(cal.startOfDay(for: now))
        h.combine(TripCameraRulesS63.lastOpening(before: now, cal: cal))
        for m in group.members { h.combine(m.id); h.combine(m.name); h.combine(m.profileImageData?.count) }
        for p in group.photos {
            h.combine(p.id); h.combine(p.captureDate); h.combine(p.isPosted); h.combine(p.isColorGraded)
            h.combine(p.authorNameCache); h.combine(p.locationName)
            // 届いた レコードが かわった(あとから 画像 ・ 動画が 来た 時も)。画像の 本体は 読まない
            h.combine(p.ckRecordChangeTag); h.combine(p.isUnlocked); h.combine(p.durationSeconds); h.combine(p.videoFileName)
        }
        return h.finalize()
    }
}

/// 段階63:日付の 字(毎回 DateFormatter を 作らない)
@MainActor
enum TripRoomFormatS63 {
    static let monthDay: DateFormatter = { let f = DateFormatter(); f.dateFormat = "M.d"; return f }()
    static let monthDayPadded: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MM.dd"; return f }()
    static let yearMonthDay: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy.MM.dd"; return f }()
    static let monthDayShort: DateFormatter = { let f = DateFormatter(); f.dateFormat = "M.dd"; return f }()
}

