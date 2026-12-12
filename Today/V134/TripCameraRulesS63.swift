import SwiftUI
import SwiftData
import UIKit
import ImageIO

// 段階63:Trip の カメラ(ひらくと すぐ 撮れる ・ setlog の 形の Lattag 版)の 決まりと 保存。
// ・ひらく 先:期間中(出発日〜最終日 ・ 日にちの ない Trip は 作って 7日)= Trip カメラ。それ 以外は 今の 部屋
// ・1枚は その Trip の グループ だけに 入れる。owner は つけない = ME ・ プロフィール ・ フィルムの 数 ・ Recap ・ 日の 記録 ・
//   友だちの サーバーに 入らない。撮った 人は CloudKit の 名前(authorCloudKitUserRecordName)+ 端末の 記録(TripShotLedgerS63)で わかる
// ・写真は 窓と 同じ 9:16(まんなかで 切る)で 1回 だけ 焼く(チェキ ・ ShotEncoder と 同じ FilmLook)
// ・撮った 時に 画像も 送る(isPosted)。見えるのは 次の 9:00(PhotoDevelop)から ・「のせる / 自分だけ」の えらびは ない
// ・連写:押した 数だけ 順に 撮る(カメラは 1枚ずつ)→ 生の データを 先に 端末へ → 焼く ・ 保存は メインの 外で 1列

enum TripCameraPageS63: Hashable { case camera, album }

enum TripCameraRulesS63 {
    /// 窓と 写真の 比(幅 / 高さ)
    static let aspect: CGFloat = 9.0 / 16.0
    static let windowRadius: CGFloat = 36
    /// 窓の 左右の すきま(画面の フレーム 9pt の 内側)
    static let sideMargin: CGFloat = 10
    static let windowTopGap: CGFloat = 6
    static let windowBottomGap: CGFloat = 12
    /// 窓の 外の 下の 列(タイマー ・ カメラ | アルバム ・ 切りかえ)
    static let bottomRowHeight: CGFloat = 76
    static let roundButton: CGFloat = 48
    /// 窓の 左上の もどる(ガラスの 丸)
    static let backSize: CGFloat = 44
    /// シャッター:白い 円 + 細い 白い 輪
    static let shutterDisc: CGFloat = 80
    static let shutterRing: CGFloat = 94
    /// まんなかの 縦の 字(行き先の コード)
    static let codeSize: CGFloat = 40
    /// 押した けど まだ 撮れて いない 枚数の 上限(連写で 列を のばしすぎない ・ 熱 ・ メモリ)
    static let maxWaiting = 4

    enum OpenTarget: Equatable { case camera, room }

    /// Trip を ひらく 先(ME は nil = いつもの チャット)。期間中 = カメラ ・ これから / おわった = 部屋
    static func openTarget(isPersonal: Bool, start: Date?, end: Date?, created: Date, now: Date, cal: Calendar = .current) -> OpenTarget? {
        guard !isPersonal else { return nil }
        return isLive(start: start, end: end, created: created, now: now, cal: cal) ? .camera : .room
    }

    /// いま 期間中か(撮れる Trip)
    static func isLive(start: Date?, end: Date?, created: Date, now: Date, cal: Calendar = .current) -> Bool {
        TripHubRules.phase(start: start, end: end, created: created, now: now, cal: cal).phase == .live
    }

    /// 窓の 大きさ:9:16 の まま 入る いちばん 大きな 大きさ(左右に sideMargin を のこす ・ 背の 低い 画面では 細く なって まんなか)
    static func windowSize(in area: CGSize, sideMargin: CGFloat = sideMargin) -> CGSize {
        let w = min(max(0, area.width - sideMargin * 2), max(0, area.height) * aspect).rounded(.down)
        return CGSize(width: w, height: (w / aspect).rounded(.down))
    }

    /// のこり(みんなで 1日 23枚)= 23 − きょう 入った 枚数 − まだ 保存中 ・ 撮る 順番を 待つ 枚数
    static func remaining(todayCount: Int, pending: Int) -> Int { max(0, TripV143Rules.perDay - todayCount - pending) }

    /// 撮れない わけ(期間が おわった ・ 夜 0:00〜9:00 ・ 撮りきった ・ カメラが 使えない)。nil = 撮れる。
    /// live = いまも 期間中(ひらいた まま 日を またいで おわった Trip に 入れない)
    enum Refusal: Equatable { case ended, night, full, cameraOff }
    static func refusal(now: Date, remaining: Int, cameraReady: Bool, live: Bool = true, cal: Calendar = .current) -> Refusal? {
        if !live { return .ended }
        if DailyWindow.isNight(now, calendar: cal) { return .night }
        if remaining <= 0 { return .full }
        if !cameraReady { return .cameraOff }
        return nil
    }

    /// セルフタイマー(押すたびに なし → 3秒 → 10秒)
    enum SelfTimer: Int, CaseIterable, Equatable {
        case off = 0, three = 3, ten = 10
        var next: SelfTimer { switch self { case .off: .three; case .three: .ten; case .ten: .off } }
        var symbol: String { switch self { case .off: "timer"; case .three: "3.circle"; case .ten: "10.circle" } }
        var label: String { self == .off ? LTCopy.s63CameraTimerOff : LTCopy.s63CameraTimerOn(n: "\(rawValue)") }
    }

    /// 新しく ひらいた 写真の 数(前に アルバムを 見た 時は まだ で、今は ひらいて いる 物)。
    /// まだ 1回も 見て いない 時は「いちばん 近い 9:00 に ひらいた 物」だけ(前の 日の 分まで 数えない)
    static func newlyOpened(_ dates: [Date], lastSeen: Date?, now: Date, cal: Calendar = .current) -> Int {
        let base = lastSeen ?? lastOpening(before: now, cal: cal).addingTimeInterval(-1)
        return dates.reduce(0) { n, d in
            guard PhotoDevelop.isDeveloped(takenAt: d, now: now, calendar: cal) else { return n }
            return PhotoDevelop.isDeveloped(takenAt: d, now: base, calendar: cal) ? n : n + 1
        }
    }

    /// now 以前で いちばん 近い 9:00
    static func lastOpening(before now: Date, cal: Calendar = .current) -> Date {
        let nine = cal.date(bySettingHour: DailyExposureRules.openingHour, minute: 0, second: 0, of: now) ?? now
        return nine <= now ? nine : (cal.date(byAdding: .day, value: -1, to: nine) ?? nine)
    }

    /// 窓の 1回の 計算(写真を 1回 なめる だけ):きょうの 枚数 ・ きょうの 新しい 3枚 ・ 新しく ひらいた 数
    struct Shot: Equatable { let id: UUID; let captured: Date }
    struct Snapshot: Equatable {
        var todayCount = 0
        var todayNewest: [Shot] = []
        var newlyOpened = 0
    }
    static func snapshot(_ shots: [Shot], now: Date, lastSeen: Date?, cal: Calendar = .current) -> Snapshot {
        var out = Snapshot()
        var today: [Shot] = []
        for s in shots where cal.isDate(s.captured, inSameDayAs: now) { today.append(s) }
        out.todayCount = today.count
        out.todayNewest = Array(today.sorted { $0.captured > $1.captured }.prefix(3))
        out.newlyOpened = newlyOpened(shots.map(\.captured), lastSeen: lastSeen, now: now, cal: cal)
        return out
    }

    /// アルバムの 数の 丸 = 未読の トーク + 新しく ひらいた 写真
    static func albumBadge(unread: Int, newlyOpened: Int) -> Int { max(0, unread) + max(0, newlyOpened) }
    static func badgeText(_ n: Int) -> String { n > 99 ? "99+" : "\(n)" }

    /// 自分の 写真か:端末の 記録 → owner → 撮った 人の CloudKit の 名前 の 順(Trip カメラの 1枚は owner が ない)
    static func isMine(ownerID: UUID?, authorRecord: String?, photoID: UUID, myID: UUID?, myRecord: String?, ledger: Set<UUID>) -> Bool {
        if ledger.contains(photoID) { return true }
        if let ownerID { return ownerID == myID }
        if let authorRecord, let myRecord, !myRecord.isEmpty { return authorRecord == myRecord }
        return false
    }

    /// 写真を 切らずに 箱へ 入れる 大きさ(9:16 も 3:4 も)
    static func fit(_ size: CGSize, in box: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return box }
        let s = min(box.width / size.width, box.height / size.height)
        return CGSize(width: (size.width * s).rounded(), height: (size.height * s).rounded())
    }

    /// まんなかの 縦の 字(行き先が わからない 時は TRIP)
    static func centerCode(_ name: String) -> String {
        let c = TripV143Rules.destinationCode(name)
        return c == "TRP" ? "TRIP" : c
    }

    static func dayNumber(start: Date?, created: Date, now: Date, cal: Calendar = .current) -> Int {
        TripHubRules.dayNumber(start: start ?? created, now: now, cal: cal)
    }

    /// 上の 札「OSA 大阪・2日目」
    static func label(name: String, day: Int) -> String {
        LTCopy.s63CameraLabel(code: centerCode(name), name: name, day: "\(day)")
    }
}

// MARK: - 端末の 記録

/// 自分が Trip カメラで 撮った 写真の ID(owner を つけない ので「あなた」の 見分けに 使う ・ 端末の 中 だけ)
@MainActor
enum TripShotLedgerS63 {
    static let key = "s63.tripShotIDs"
    static let limit = 4000
    private static var cache: Set<UUID>?

    static var ids: Set<UUID> {
        if let cache { return cache }
        let s = Set((UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(UUID.init(uuidString:)))
        cache = s
        return s
    }

    static func contains(_ id: UUID) -> Bool { ids.contains(id) }

    static func add(_ id: UUID) {
        guard !contains(id) else { return }
        var list = UserDefaults.standard.stringArray(forKey: key) ?? []
        list.append(id.uuidString)
        if list.count > limit { list.removeFirst(list.count - limit) }
        UserDefaults.standard.set(list, forKey: key)
        cache = Set(list.compactMap(UUID.init(uuidString:)))
    }
}

/// アルバム(部屋)を さいごに 見た 時(数の 丸の「新しく ひらいた 写真」)
@MainActor
enum TripAlbumSeenS63 {
    static func key(_ id: UUID) -> String { "s63.albumSeen.\(id.uuidString)" }
    static func lastSeen(_ id: UUID) -> Date? { UserDefaults.standard.object(forKey: key(id)) as? Date }
    static func markSeen(_ id: UUID, now: Date = Date()) { UserDefaults.standard.set(now, forKey: key(id)) }
}

/// 気配(6×8 の 色)の 読みこみを 覚えて おく(部屋 ・ カメラの 束が 毎回 ディスクを 読まない)。無い 物は 3秒 だけ 覚える
@MainActor
enum TripLatentCacheS63 {
    private static var hits: [String: LatentGrid] = [:]
    private static var misses: [String: Date] = [:]
    private static var images: [String: CGImage] = [:]
    static let missTTL: TimeInterval = 3

    static func grid(_ key: String, now: Date = Date()) -> LatentGrid? {
        if let g = hits[key] { return g }
        if let t = misses[key], now.timeIntervalSince(t) < missTTL { return nil }
        if let g = LatentStore.load(id: key) { store(g, key: key); return g }
        misses[key] = now
        return nil
    }

    static func store(_ g: LatentGrid, key: String) {
        if hits.count > 400 { hits.removeAll(keepingCapacity: true); images.removeAll(keepingCapacity: true); misses.removeAll(keepingCapacity: true) }
        hits[key] = g
        misses[key] = nil
    }

    /// 小さな なめらかな 絵(束の チェキ)
    static func image(_ key: String) -> CGImage? {
        if let i = images[key] { return i }
        guard let g = grid(key), let cg = g.smoothImage() else { return nil }
        images[key] = cg
        return cg
    }
}

// MARK: - 焼く(メインの 外)

nonisolated struct TripEncodedShotS63: Sendable {
    let imageData: Data
    let filmVersion: Int?
    let mosaicTiny: Data?
}

nonisolated enum TripShotEncoderS63 {
    /// 9:16(TripCameraRulesS63.aspect と 同じ ・ テストで 見る)
    static let aspect: CGFloat = 9.0 / 16.0
    static let longEdge: CGFloat = 1440

    /// 生の データ → 9:16 の チェキ(1440px ・ EXIF なし)。焼けない 時は 9:16 に 切った ふつうの JPEG
    static func encode(sourceData: Data) -> TripEncodedShotS63? {
        if let baked = FilmLook.shared.chekiJPEG(from: sourceData, cropAspect: aspect, seed: FilmLook.seed(for: sourceData)) {
            return TripEncodedShotS63(imageData: baked, filmVersion: FilmLook.version, mosaicTiny: MosaicRenderer.makeTiny(from: baked))
        }
        guard let plain = croppedJPEG(sourceData) else { return nil }
        return TripEncodedShotS63(imageData: plain, filmVersion: nil, mosaicTiny: MosaicRenderer.makeTiny(from: plain))
    }

    static func croppedJPEG(_ data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 2560]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary),
              let cut = CapturedShot.cropToAspect(cg, aspect: aspect) else { return nil }
        let scale = min(1, longEdge / CGFloat(max(cut.width, cut.height)))
        let size = CGSize(width: (CGFloat(cut.width) * scale).rounded(), height: (CGFloat(cut.height) * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { _ in
            UIImage(cgImage: cut).draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

// MARK: - 保存を 待つ 1枚(端末の ファイル ・ 落ちても 次に ひらいた 時に 続ける)

nonisolated struct TripPendingShotS63: Codable, Sendable, Identifiable, Equatable {
    let id: UUID
    let tripID: UUID
    let captureDate: Date
}

nonisolated enum TripPendingStoreS63 {
    static var dir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TripPendingShotsS63", isDirectory: true)
    }
    private static func dataURL(_ id: UUID) -> URL { dir.appendingPathComponent("\(id.uuidString).raw") }
    private static func metaURL(_ id: UUID) -> URL { dir.appendingPathComponent("\(id.uuidString).json") }

    /// 生の データ → 札(札が ある = データも ある)
    @discardableResult
    static func write(_ meta: TripPendingShotS63, data: Data) -> Bool {
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var folder = dir
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
            try data.write(to: dataURL(meta.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            try JSONEncoder().encode(meta).write(to: metaURL(meta.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            remove(meta.id)
            return false
        }
    }

    static func read(_ id: UUID) -> Data? { try? Data(contentsOf: dataURL(id)) }

    static func remove(_ id: UUID) {
        try? FileManager.default.removeItem(at: metaURL(id))
        try? FileManager.default.removeItem(at: dataURL(id))
    }

    /// 前に 保存しきれなかった 物(古い 順)
    static func leftovers() -> [TripPendingShotS63] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        return names.filter { $0.hasSuffix(".json") }
            .compactMap { try? JSONDecoder().decode(TripPendingShotS63.self, from: Data(contentsOf: dir.appendingPathComponent($0))) }
            .sorted { $0.captureDate < $1.captureDate }
    }
}

/// 撮った 順に 1列で:① 生の データを 端末へ(すぐ ・ メモリを はなす)② 焼く(メインの 外 ・ 1枚ずつ)③ 保存(メイン)
nonisolated final class TripShotPipelineS63: @unchecked Sendable {
    typealias Sink = @Sendable (TripPendingShotS63, TripEncodedShotS63?) async -> Void
    private let io = DispatchQueue(label: "lattag.s63.tripshot.io", qos: .userInitiated)
    private let continuation: AsyncStream<TripPendingShotS63>.Continuation
    private let lock = NSLock()
    /// 端末に 書けなかった 時 だけ(焼く まで もつ)
    private var memory: [UUID: Data] = [:]

    init(sink: @escaping Sink) {
        let (stream, cont) = AsyncStream.makeStream(of: TripPendingShotS63.self)
        continuation = cont
        Task.detached(priority: .utility) { [weak self] in
            for await meta in stream {
                let data = TripPendingStoreS63.read(meta.id) ?? self?.takeMemory(meta.id)
                let encoded = data.flatMap { d in autoreleasepool { TripShotEncoderS63.encode(sourceData: d) } }
                await sink(meta, encoded)
            }
        }
    }

    func submit(_ meta: TripPendingShotS63, shot: CapturedShot) {
        io.async { [self] in
            let data = shot.sourceData ?? autoreleasepool { shot.full.jpegData(compressionQuality: 0.95) }
            if let data, !TripPendingStoreS63.write(meta, data: data) { putMemory(meta.id, data) }
            continuation.yield(meta)
        }
    }

    /// 前に のこった 物(ファイルは もう ある)
    func resubmit(_ meta: TripPendingShotS63) {
        io.async { [self] in continuation.yield(meta) }
    }

    private func putMemory(_ id: UUID, _ data: Data) { lock.lock(); memory[id] = data; lock.unlock() }
    private func takeMemory(_ id: UUID) -> Data? { lock.lock(); defer { lock.unlock() }; return memory.removeValue(forKey: id) }
}

/// Trip カメラの 保存(アプリで 1つ。カメラを 閉じても 最後まで 続ける)
@MainActor @Observable
final class TripShotSaverS63 {
    static let shared = TripShotSaverS63()

    /// 保存を 待って いる 1枚(Trip ごと ・ 古い 順)
    private(set) var pending: [UUID: [TripPendingShotS63]] = [:]
    /// 撮れなかった(焼けない ・ 保存できない)たびに ふえる(画面が 知らせる)
    private(set) var failureToken = 0
    @ObservationIgnored private var contexts: [UUID: ModelContext] = [:]
    @ObservationIgnored private var uploads: [UUID: Bool] = [:]
    private let pipeline = TripShotPipelineS63 { meta, encoded in
        await TripShotSaverS63.shared.finish(meta, encoded)
    }

    func pendingCount(_ tripID: UUID) -> Int { pending[tripID]?.count ?? 0 }
    func pendingShots(_ tripID: UUID) -> [TripPendingShotS63] { pending[tripID] ?? [] }

    /// 撮れた 1枚を 列に 入れる(押した 時刻 = 撮った 時刻)。id は 押した 時の もの(束の 1枚が 保存の あとも 同じ id)
    func add(_ shot: CapturedShot, id: UUID = UUID(), tripID: UUID, at date: Date, context: ModelContext, upload: Bool) {
        let meta = TripPendingShotS63(id: id, tripID: tripID, captureDate: date)
        pending[tripID, default: []].append(meta)
        contexts[meta.id] = context
        uploads[meta.id] = upload
        pipeline.submit(meta, shot: shot)
    }

    /// 前に 保存しきれなかった 物を 続ける(起動 ・ カメラを ひらいた 時)
    func resumeLeftovers(context: ModelContext) {
        let known = Set(pending.values.flatMap { $0 }.map(\.id))
        for meta in TripPendingStoreS63.leftovers() where !known.contains(meta.id) {
            pending[meta.tripID, default: []].append(meta)
            contexts[meta.id] = context
            pipeline.resubmit(meta)
        }
    }

    func finish(_ meta: TripPendingShotS63, _ encoded: TripEncodedShotS63?) {
        let context = contexts.removeValue(forKey: meta.id) ?? LaterApp.sharedModelContainer.mainContext
        let upload = uploads.removeValue(forKey: meta.id) ?? true
        defer {
            TripPendingStoreS63.remove(meta.id)
            pending[meta.tripID]?.removeAll { $0.id == meta.id }
            if pending[meta.tripID]?.isEmpty == true { pending[meta.tripID] = nil }
        }
        let pid = meta.id, tid = meta.tripID
        // 前の 起動で 保存は できて いた(ファイルを 消す 前に 落ちた)
        var existing = FetchDescriptor<LaterPhoto>(predicate: #Predicate { $0.id == pid })
        existing.fetchLimit = 1
        if let n = try? context.fetchCount(existing), n > 0 { return }
        guard let encoded, let group = (try? context.fetch(FetchDescriptor<LaterGroup>(predicate: #Predicate { $0.id == tid })))?.first else {
            if encoded == nil { failureToken += 1 }
            return
        }
        let me = UserProfile.current(from: (try? context.fetch(FetchDescriptor<UserProfile>())) ?? [])
        do {
            try TripShotStoreS63.insert(encoded, id: meta.id, captureDate: meta.captureDate, group: group, author: me, context: context, upload: upload)
        } catch {
            failureToken += 1
        }
    }
}

/// Trip カメラの 1枚を その Trip の グループ だけに 入れる
@MainActor
enum TripShotStoreS63 {
    @discardableResult
    static func insert(_ shot: TripEncodedShotS63, id: UUID = UUID(), captureDate: Date, group: LaterGroup, author: UserProfile?, context: ModelContext, upload: Bool) throws -> LaterPhoto {
        // owner は つけない(UserProfile.photos = ME ・ プロフィール ・ フィルムの 数 に 入らない)
        let photo = LaterPhoto(imageData: shot.imageData, captureDate: captureDate, unlockDate: captureDate, owner: nil)
        photo.id = id
        photo.authorCloudKitUserRecordName = CloudKitManager.current?.currentUserRecordName ?? author?.cloudKitUserRecordName
        photo.authorNameCache = author?.name
        photo.groupID = group.id
        photo.groupNameCache = group.name
        photo.mosaicTiny = shot.mosaicTiny
        photo.filmVersion = shot.filmVersion
        if shot.filmVersion == FilmLook.version { photo.isColorGraded = true }   // 焼きずみ(ひらく 前に もう 焼かない)
        // 位置の 共有を「撮った 場所」に した Trip だけ、丸めた 位置を 添える(ふだんの Trip の 写しと 同じ)
        GroupLocationService.stamp(photo, groupID: group.id, isPersonalSpace: group.isPersonalSpace)
        // 撮った 時に 画像も 送る。見えるのは 次の 9:00 から(受け手の 画面は PhotoDevelop で 見る)
        photo.isPosted = true
        context.insert(photo)
        group.photos.append(photo)
        do {
            try context.save()
        } catch {
            context.delete(photo)
            throw error
        }
        TripShotLedgerS63.add(photo.id)
        LatentService.record(imageData: shot.imageData, key: LatentKey.of(photo))
        if upload, let cloud = CloudKitManager.current {
            Task {
                await cloud.markForUpload(photo: photo, in: group)
                cloud.markGroupDirty(group.id)
                scheduleSend(cloud)
            }
        }
        return photo
    }

    /// 連写の 間は まとめて 送る(さいごの 1枚から 1.2秒)
    private static var sendTask: Task<Void, Never>?
    private static func scheduleSend(_ cloud: CloudKitManager) {
        sendTask?.cancel()
        sendTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            await cloud.sendPendingChangesNow()
        }
    }
}
