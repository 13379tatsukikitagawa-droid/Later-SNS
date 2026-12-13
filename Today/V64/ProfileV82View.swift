import SwiftUI
import SwiftData

// 自分の プロフィールの 値(ProfileV82Data)と、本物の データを つなぐ 入れ物(ProfileV82Host → ProfileV143View)。
// 数え方は `ProfileArchiveRules`。きょうの マスは 写真を 出さない ・ 9:00 まえは きのうの マスも 鍵。
// 段階60:前の アーカイブの 画面(ProfileV82View ・ チェキの 頭 ・ 日の 写真)は DEBUG からしか ひらけなかったので 消した。

struct ProfileV82Data {
    var name = ""
    var username = ""
    var avatar: UIImage?
    var tags: [String] = []
    var since = ""
    /// v149 P1:SINCE の 月(はじめた 月)
    var sinceDate = Date()
    /// v134:れんぞくは 出さない(データは のこす)。「見ないで待った」= 自分だけに 見える 数字
    var streak = 0
    var waitedHours = 0
    var waitedPerDay: [Double] = []
    var waitedMonth = 0
    var todayIndex = 0
    var shots = 0
    var opened = 0
    var cells: [ProfileDayCell] = []
    var covers: [Date: UIImage] = [:]
    var recordName: String?
    /// v161:カバー写真・名前の となりの 絵文字・アイコンの 写真を のせた 日
    var coverImage: UIImage?
    var nameEmoji = ""
    var avatarDate: Date?
}

/// 本物の データを つなぐ(今ある ProfileShelfView は ☀ と ME ・ 7 DAYS から ひらく)
struct ProfileV82Host: View {
    var onBack: () -> Void
    var onShoot: () -> Void
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]
    @State private var editing = false
    @State private var showsSettings = false
    @State private var toasts = LTToastCenter()      // 段階60:自前の 1行を やめて 共通の 知らせへ
    @Query private var blocked: [BlockedUser]
    @State private var showsIcon = false
    @State private var showsQR = false
    @State private var showsScan = false
    @State private var shareItems: [Any]?
    @State private var viewer: MemoriesViewerRequestS104?          // S104:日を 押すと Memories と 同じ ビューア
    @Namespace private var memZoom                                  // S116A:ビューアは 日の マスから ズームで ひらき、下へ はらうと もどる
    @State private var memZoomSource = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsHandle = false
    @State private var showsRecap = false          // v152 Phase 4
    @State private var coverDevelop = 0            // v161:カバーを かえて 保存 → +1(現像)
    @State private var showsFriends = false         // 2026-12-09:右上の［友だち］→ Friends(BeReal と 同じ ・ プロフィールの 上に ひらく ・ × で もどる)
    @State private var friendsList: [HomeFriend] = []
    @State private var friendsDot = FriendsDotV74.cached()

    private var me: UserProfile? { UserProfile.current(from: profiles) }
    private var recordName: String? { CloudKitManager.current?.currentUserRecordName }

    var body: some View {
        // 段階65:日の マスごとに 全部の 写真を 見て いたので、日ごとの 写真を 先に 1回 まとめる
        let days = ProfileDayIndexS65(photos: me?.photos ?? [])
        ProfileV143View(data: data, dayInfo: { dayInfo($0, days: days) }, onBack: onBack, onSettings: { showsSettings = true }, onEdit: { editing = true }, onShare: share,  onQR: { showsQR = true }, onChooseID: { showsHandle = true }, onCopyID: { UIPasteboard.general.string = me?.username; LTHaptics.play(.success); toasts.show(String(localized: "IDをコピーしました"), kind: .success) }, onDay: { openDay($0) }, memoriesZoomNS: memZoom, onFriends: { openFriends() }, onOpenFriends: { openFriends() }, friendsDot: friendsDot, onDevelop: { onBack(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { NotificationCenter.default.post(name: .openDevelopingV148, object: nil) } }, onScan: { showsScan = true }, onPhoto: { LTHaptics.play(.sheet); showsIcon = true }, onRecap: { showsRecap = true }, coverDevelopToken: coverDevelop)
            .ltToastHost(.aboveBars(LTToastRules.homeBottom), center: toasts)
            .task { await refreshFriendsDot() }
            .fullScreenCover(isPresented: $showsFriends, onDismiss: { Task { await refreshFriendsDot() } }) {
                FriendsV68View(myName: me?.name ?? "", myAvatarData: me?.profileImageData, friends: friendsList, groups: [], onClose: { showsFriends = false }, knowsShots: false)
            }
            .sheet(isPresented: $showsSettings) {
                SettingsV143Sheet(name: me?.name ?? "", username: me?.username ?? "", avatar: me?.profileImageData.flatMap { UIImage(data: $0) }, blockedCount: blocked.count, groupCount: me?.groups.count ?? 0, onEdit: { showsSettings = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { editing = true } }, onPhoto: { showsSettings = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showsIcon = true } }, onClose: { showsSettings = false }, onLoggedOut: { showsSettings = false })
                    .ltSheet(fit: false)                                   // 段階59:シートの 形は 1つ(地 LTColor.sheet)
            }
            .sheet(isPresented: $editing) {
                ProfileEditSheetV143(name: me?.name ?? "", username: me?.username ?? "", tags: me?.selfTags ?? [], avatar: me?.profileImageData.flatMap { UIImage(data: $0) },
                                     covers: coverChoices(), coverID: me?.coverPhotoID, nameEmoji: me?.nameEmoji ?? "", libraryCover: me?.coverPhotoID == CoverUploadS96.id ? CoverUploadS96.image() : nil,
                                     onPhoto: { showsIcon = true }, onID: { showsHandle = true }, onSave: { saveProfile($0, $1, coverID: $2, emoji: $3, picked: $4) }, onClose: { editing = false })
                    .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
            }
            .sheet(isPresented: $showsHandle) { HandleChangeHost { _ in showsHandle = false } }
            .fullScreenCover(isPresented: $showsRecap) {
                // 12.31 9:00 に ひらく。数は 撮った 時刻と タグだけの 記録(RecapTallyV152)から つくる
                let year = RecapRulesV152.year()
                let cover = recapCover(year: year)
                RecapV152View(stats: RecapStatsV152.make(entries: Array(RecapTallyV152.entries.values), year: year), year: year, keptImages: cover, coverImages: cover, handle: me?.username ?? "", onClose: { showsRecap = false })
            }
            .onAppear { RecapTallyV152.fold((me?.photos ?? []).map { ($0.id.uuidString, $0.captureDate, $0.tags) }) }
            .fullScreenCover(isPresented: $showsScan) { FriendQRScanView(myName: me?.name ?? "", friendCount: 0) }
            // v144 F3:自分の QR は 前の チェキの 演出(SelfQRChekiV92View)に もどした。中身は 今の 自分の リンク
            .fullScreenCover(isPresented: $showsQR) { SelfQRChekiHost(onScan: { showsQR = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showsScan = true } }, onClose: { showsQR = false }) }
            .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) { ShareSheet(activityItems: shareItems ?? []) { _ in shareItems = nil }.presentationDetents([.medium, .large]) }
            .fullScreenCover(item: $viewer) { r in
                let v = MemoriesDayViewerS104(title: r.title, prints: r.prints, startID: r.start,
                                              onDelete: { MemoriesDeleteS104.delete($0, photos: me?.photos ?? [], context: modelContext) },
                                              onCurrent: { memZoomSource = MemoriesPrintRulesS104.zoomID(dayKey: $0.dayKey) },
                                              onClose: { viewer = nil })
                if reduceMotion { v } else { v.navigationTransition(.zoom(sourceID: memZoomSource, in: memZoom)) }
            }
            .sheet(isPresented: $showsIcon) {
                let cur = me?.profileImageData.flatMap { UIImage(data: $0) }
                let recent = IconPickerV81Sheet.recent(from: me?.photos ?? [])          // F-E-02:ひらいた 写真だけ(まだの 分は 鍵)
                IconPickerV81Sheet(name: me?.name ?? "", current: cur, recent: recent, onSave: { saveIcon($0) }, onClose: { showsIcon = false }).ltSheet(fit: false)
            }
    }

    /// Friends を プロフィールの 上に ひらく(友だちの 並び ・ 右上の［友だち］の 2つの 入口で 同じ 画面)
    private func openFriends() {
        friendsList = FriendsV68Rules.fromPeople(PeopleStoreV147.shared.friends)
        showsFriends = true
    }

    /// 右上の［友だち］の 赤い 点:来た 申請が ある 時(読めない 時は 前の まま)
    private func refreshFriendsDot() async {
        if let list = await FriendRequests.incomingResult() { friendsDot = !list.isEmpty }
    }

    /// S104 → S116A:日を 押すと その 日の 1枚目から ビューア(ひらいた 写真 だけ ・ 日を またいで めくれる ・ 無ければ 前の 版の 写し)
    private func openDay(_ day: Date) {
        let all = MemoriesPrintRulesS104.all(photos: me?.photos ?? [])
        guard let start = MemoriesPrintRulesS104.startID(in: all, day: day, start: nil) else { return }
        memZoomSource = MemoriesPrintRulesS104.zoomID(dayKey: ExposureDayStore.dayKey(for: day))
        viewer = .init(title: ProfileCalendarRulesV143.dayTitle(day), prints: all, start: start)
    }

    /// 月の カレンダーの 1マス(段階87:決まりは Memories と 1か所 = MemoriesRulesS87.dayInfo)
    private func dayInfo(_ day: Date, days: ProfileDayIndexS65) -> ProfileDayInfoV143 { MemoriesRulesS87.dayInfo(day, days: days) }

    private var data: ProfileV82Data {
        var d = ProfileV82Data()
        guard let me else { d.name = String(localized: "ゲスト"); d.cells = ProfileArchiveRules.cells([], now: Date()); return d }
        d.name = me.name; d.username = me.username; d.avatar = AvatarImageCacheS65.image(me.profileImageData); d.tags = me.selfTags      // 段階65:同じ データの 間は 前の 絵
        let now = Date()
        let photos = me.photos
        let dates = photos.map(\.captureDate)
        d.shots = photos.count
        d.streak = ProfileArchiveRules.streak(dates, now: now)   // データは のこす(画面には 出さない)
        let w = HomeV134Rules.waitedTotals(captures: dates, month: now)
        d.waitedHours = w.hours; d.waitedPerDay = w.perDay
        d.waitedMonth = Calendar.current.component(.month, from: now); d.todayIndex = Calendar.current.component(.day, from: now) - 1
        d.since = ProfileArchiveRules.sinceLabel(dates.min(), now: now)
        d.sinceDate = dates.min() ?? now
        d.cells = ProfileArchiveRules.cells(dates, now: now)
        d.opened = ProfileArchiveRules.openedDays(d.cells)
        for c in d.cells where c.kind == .opened {
            if let i = c.coverIndex { d.covers[c.day] = V64Images.image(key: "pc\(photos[i].id)", data: photos[i].imageData, maxPixel: 360) }
        }
        d.recordName = recordName
        // v161:カバー(自分が のせた 写真の 中から えらんだ 1枚)・名前の となりの 絵文字・アイコンの 写真を のせた 日
        if me.coverPhotoID == CoverUploadS96.id { d.coverImage = CoverUploadS96.image() }       // 段階96:写真から えらんだ カバー
        else if let cid = me.coverPhotoID, let ph = me.photos.first(where: { $0.id.uuidString == cid }), ph.isPosted { d.coverImage = V64Images.image(key: "cv\(ph.id)", data: ph.imageData, maxPixel: 1400) }
        d.nameEmoji = CoverRulesV161.isValidEmoji(me.nameEmoji) ? me.nameEmoji : ""
        d.avatarDate = me.avatarSetAt ?? (me.profileImageData == nil ? nil : me.profileUpdatedAt)
        return d
    }

    /// 編集シートの「カバー」に 並べる 写真:自分が のせた(posted)写真の 新しい 順 18枚。自分だけ・のせて いない 写真は 出さない(F-E-01)。
    /// サーバーに 届いて いない 写真は えらべない(API モード)
    private func coverChoices() -> [CoverChoiceV161] {
        let cal = Calendar.current, now = Date()
        var seen = Set<Int>()
        return (me?.photos ?? []).filter { CoverVisibilityRulesV170.isCoverCandidate(isPosted: $0.isPosted, takenAt: $0.captureDate, now: now, calendar: cal) }
            .filter { seen.insert(Int($0.captureDate.timeIntervalSince1970)).inserted }
            .filter { !LattagFriends.on || LattagShotMap.serverID(forClient: QueuedShot.clientID(for: $0.captureDate)) != nil }
            .sorted { $0.captureDate > $1.captureDate }.prefix(18)
            .compactMap { p in V64Images.image(key: "cvt\(p.id)", data: p.imageData, maxPixel: 480).map { CoverChoiceV161(id: p.id.uuidString, image: $0) } }
    }

    /// その 日の ひらいた 写真(古い 順 ・ 表示用に 縮めた 物)
    private func photos(on day: Date) -> [UIImage] {
        let cal = Calendar.current, now = Date()
        return (me?.photos ?? []).filter { cal.isDate($0.captureDate, inSameDayAs: day) && OwnReveal.isOpen(takenAt: $0.captureDate, now: now, calendar: cal) }   // F-E-05
            .sorted { $0.captureDate < $1.captureDate }
            .compactMap { V64Images.image(key: "pd\($0.id)", data: $0.imageData, maxPixel: 1200) }
    }

    /// のこした 1枚(新しい 順に 3枚)
    /// その 年に のこした 1枚(新しい 順に 3枚まで)
    private func recapKept(year: Int) -> [UIImage] {
        Array(MEPickStore.picks.keys.filter { $0.hasPrefix("\(year)-") }.sorted(by: >).lazy.compactMap { MEPickStore.image(day: $0) }.prefix(3))     // 段階68:読むのは 3枚 だけ
    }
    /// F-E-07:カードの 3コマ。のこした 1枚が 足りなければ、その 年に ひらいた 写真(端末に ある 分)で うめる
    private func recapCover(year: Int) -> [UIImage] {
        var out = recapKept(year: year)
        guard out.count < 3, let me else { return out }
        let cal = Calendar.current, now = Date()
        var seen = Set<Int>()
        let opened = me.photos.filter { cal.component(.year, from: $0.captureDate) == year && OwnReveal.isOpen(takenAt: $0.captureDate, now: now, calendar: cal) }   // S106:きのうは 撮った 枚数だけ
            .sorted { $0.captureDate > $1.captureDate }
            .filter { seen.insert(Int($0.captureDate.timeIntervalSince1970)).inserted }
        for p in opened where out.count < 3 {
            if let img = V64Images.image(key: "rc\(p.id)", data: p.imageData, maxPixel: 600) { out.append(img) }
        }
        return out
    }

    /// v162:API モードは 招待リンク(`/i/<コード>`)を 作って から 共有シートを ひらく。作れなければ メッセージ(古い リンクには 落とさない)
    private func share() {
        guard SocialBackend.isAPI || recordName != nil else { return }
        let name = me?.name ?? "", rn = recordName ?? me?.username ?? ""
        Task { @MainActor in
            if let it = await FriendRules.shareItemAsync(myName: name, recordName: rn) { shareItems = [it] }     // v164:カードも 上げて から
            else { LTHaptics.play(.warning); toasts.show(FriendRules.linkFailedMessage, kind: .error) }
        }
    }

    private func saveProfile(_ name: String, _ tags: [String], coverID: String?, emoji: String, picked: UIImage? = nil) {
        guard let p = me else { return }
        if coverID == CoverUploadS96.id { saveLibraryCover(p, name, tags, emoji: emoji, picked: picked); return }
        if p.coverPhotoID == CoverUploadS96.id { CoverUploadS96.clear() }          // 段階96:写真の カバーを やめた(サーバーは PATCH で 消す)
        let coverChanged = coverID != p.coverPhotoID
        let previousCover = p.coverPhotoID                                   // F-E-01:サーバーが 受けつけない 時は これに もどす(サーバーは 前の カバーの まま)
        p.name = name; p.selfTags = tags; p.profileUpdatedAt = Date()
        p.coverPhotoID = coverID; p.nameEmoji = CoverRulesV161.isValidEmoji(emoji) ? emoji : ""
        try? modelContext.save()
        // サーバーにも そろえる(自分が のせた 写真だけ・絵文字は 決まった 6つだけ。サーバーが 受けつけない 時は 端末の 表示だけ のこす)
        let cid = coverID.flatMap { id in p.photos.first { $0.id.uuidString == id } }.map { QueuedShot.clientID(for: $0.captureDate) }
        let emo = p.nameEmoji
        let waitsForServer = LattagFriends.on && coverChanged && cid != nil
        Task { @MainActor in
            let r = await LattagFriends.syncCover(coverClientID: cid, nameEmoji: emo)
            if r == .coverRejected, cid != nil {
                // F-E-01:サーバーは 前の カバーの まま。端末も 前の カバーに もどす(この あとに 別の カバーを えらんで いたら さわらない)
                guard p.coverPhotoID == coverID else { return }
                p.coverPhotoID = previousCover; try? modelContext.save()
                LTHaptics.play(.warning); toasts.show(CoverVisibilityRulesV170.rejectedNote, kind: .error)
            } else if waitsForServer, p.coverPhotoID == coverID {
                coverDevelop += 1                                            // 受けつけられた カバーだけ 現像する
            }
        }
        if coverChanged && !waitsForServer { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { coverDevelop += 1 } }      // シートが とじてから カバーを 現像(振動は chekiSet)
        if let cloud = CloudKitManager.current { for g in p.groups { cloud.markForUpload(userProfile: p, in: g) } }
        Task { await UserDirectoryService.publish(p) }
        withAnimation(.easeOut(duration: 0.25)) { editing = false }
        toasts.show(String(localized: "プロフィールを保存しました"), kind: .success)
    }

    /// 段階96:写真(ライブラリ)から えらんだ カバー。端末に 置いて すぐ 出す → サーバーへ 送る(PUT /v1/me/cover)。
    /// 絵文字 ・ 名前 ・ タグは いつもの 道(カバーの ID は 送らない = サーバーの 写真の カバーを 消さない)。送れなければ 1行 で 知らせる
    private func saveLibraryCover(_ p: UserProfile, _ name: String, _ tags: [String], emoji: String, picked: UIImage?) {
        let jpeg = picked.flatMap(CoverUploadS96.jpeg)
        if let jpeg { CoverUploadS96.save(jpeg) }
        let hasCover = jpeg != nil || CoverUploadS96.data() != nil
        let coverChanged = jpeg != nil || p.coverPhotoID != CoverUploadS96.id
        p.name = name; p.selfTags = tags; p.profileUpdatedAt = Date()
        if hasCover { p.coverPhotoID = CoverUploadS96.id }
        p.nameEmoji = CoverRulesV161.isValidEmoji(emoji) ? emoji : ""
        try? modelContext.save()
        let emo = p.nameEmoji
        Task { @MainActor in
            await LattagFriends.syncCover(coverClientID: nil, nameEmoji: emo, includesCover: false)
            guard let jpeg else { return }
            if await LattagFriends.uploadCover(jpeg) || !LattagFriends.on { coverDevelop += 1 }
            else { LTHaptics.play(.warning); toasts.show(LTCopy.s96EditCoverFailed, kind: .error) }
        }
        if coverChanged && jpeg == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { coverDevelop += 1 } }
        if let cloud = CloudKitManager.current { for g in p.groups { cloud.markForUpload(userProfile: p, in: g) } }
        Task { await UserDirectoryService.publish(p) }
        withAnimation(.easeOut(duration: 0.25)) { editing = false }
        toasts.show(String(localized: "プロフィールを保存しました"), kind: .success)
    }

    private func saveIcon(_ data: Data?) {
        guard let user = me else { return }
        let changed = data != nil && data != user.profileImageData
        user.profileImageData = data; user.profileUpdatedAt = Date(); if changed { user.avatarSetAt = Date() }; try? modelContext.save()
        // v161:アイコンは 小さな 丸に なった ので、前の ななめの チェキの 現像は 出さない(段階60 で 関数も 消した)。現像は カバーを かえた 時に 出す
        if let cloud = CloudKitManager.current { for g in user.groups { cloud.markForUpload(userProfile: user, in: g) } }
        Task { await UserDirectoryService.publish(user) }
        if changed { Task { await FriendFeedStore.shared.syncMyAvatarNow() } }     // 段階79:友だちに 見える アイコンを すぐ サーバーへ(Home の 取りなおしを 待たない)
    }
}

/// 段階65:自分の 写真を 日(startOfDay)ごとに 1回 まとめた 表。カレンダーの マスが それぞれ 全部の 写真を 見ない ように
struct ProfileDayIndexS65 {
    private let byDay: [Date: [LaterPhoto]]

    init(photos: [LaterPhoto], calendar: Calendar = .current) {
        var m: [Date: [LaterPhoto]] = [:]
        for p in photos { m[calendar.startOfDay(for: p.captureDate), default: []].append(p) }
        byDay = m
    }

    /// その 日の 写真(dayStart は calendar.startOfDay の 値)
    func photos(on dayStart: Date) -> [LaterPhoto] { byDay[dayStart] ?? [] }
}

/// 段階96:写真(端末の ライブラリ)から えらんだ カバー。端末に 1枚 だけ 置き、サーバー(PUT /v1/me/cover ・ R2 ・ Exif なし ・ 2MB まで)へ 送る。
/// 友だちは 今までの カバーと 同じ 道(GET /v1/users/<uid> の coverUrl)で 受けとる(本人と Friend だけ)
enum CoverUploadS96 {
    /// UserProfile.coverPhotoID に 入る 印(写真の ID では ない)
    static let id = "library"
    /// 送る 大きさ(長い 辺)・ 上限
    static let maxSide: CGFloat = 1440
    static let maxBytes = 1_900_000

    private static var url: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Profile", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("cover_library.jpg")
    }

    /// まんなかを 3:4(たて長)に 切って、長い 辺を maxSide まで に 縮める
    static func centerCrop(_ image: UIImage, maxSide: CGFloat = maxSide) -> UIImage {
        let s = image.size
        guard s.width > 0, s.height > 0 else { return image }
        let target: CGFloat = 3.0 / 4.0
        let crop: CGSize = s.width / s.height > target ? CGSize(width: s.height * target, height: s.height) : CGSize(width: s.width, height: s.width / target)
        let scale = min(1, maxSide / crop.height)
        let out = CGSize(width: (crop.width * scale).rounded(), height: (crop.height * scale).rounded())
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: out, format: f).image { _ in
            let k = out.height / crop.height
            image.draw(in: CGRect(x: -(s.width - crop.width) / 2 * k, y: -(s.height - crop.height) / 2 * k, width: s.width * k, height: s.height * k))
        }
    }

    /// JPEG に(maxBytes に 入るまで 質を 下げる)
    static func jpeg(_ image: UIImage) -> Data? {
        for q in [0.85, 0.75, 0.62, 0.5] as [CGFloat] {
            if let d = image.jpegData(compressionQuality: q), d.count <= maxBytes { return d }
        }
        return nil
    }

    @MainActor static func save(_ data: Data) { try? data.write(to: url, options: .atomic); cached = nil }
    @MainActor static func clear() { try? FileManager.default.removeItem(at: url); cached = nil }
    static func data() -> Data? { try? Data(contentsOf: url) }
    @MainActor private static var cached: UIImage?
    @MainActor static func image() -> UIImage? {
        if let cached { return cached }
        cached = data().flatMap(UIImage.init(data:))
        return cached
    }
}
