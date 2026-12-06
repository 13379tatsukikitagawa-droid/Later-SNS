#if DEBUG
import SwiftUI
import SwiftData
import UIKit

/// DEBUG だけ:`lattag://debug/<名前>?t=<秒>` で 画面を 直接 出す(シミュレータで スクショを 撮って 見本と 比べる ため)。
/// 例:`xcrun simctl openurl booted "lattag://debug/opening?t=2.0"` / `lattag://debug/hide`
@MainActor
enum DebugRouter {
    private static weak var host: UIViewController?

    /// 処理したら true
    static func handle(_ url: URL) -> Bool {
        guard Brand.isOurScheme(url), url.host == "debug" else { return false }
        let name = url.lastPathComponent
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let t = q.first(where: { $0.name == "t" })?.value.flatMap(Double.init)
        switch name {
        case "hide": hide()
        case "opening": show(OpeningV72View(variant: .full, start: Date(), onFinish: { hide() }).environment(\.scenePhase, .active)); OpeningDebug.frozenT = t   // 窓に じかに 置く ので scenePhase が 来ない(来ないと 時間が 止まった まま)
        case "home": show(HomeV64Preview())
        case "yesterday": show(YesterdayV64Preview())
        case "yesterday64": showRaw(YesterdayV64View(input: YesterdayV64Preview.makeInput()))   // F-Z-03 ・ LOCKED(3):きのうの 画面(Friends タブ ・ 0人の「Friendを よぶ」は -debugFriendsMode nofriends)
        case "develop": show(DevelopV64View(count: 3, times: ["11:57", "12:30", "14:02"], now: Calendar.current.date(bySettingHour: 11, minute: 57, second: 0, of: Date()) ?? Date()))
        case "developing": showRaw(DevelopingDebugV145.view())
        case "friendprofile": showRaw(FriendProfileDebugV147.view())
        case "profilebereal": showRaw(ProfileDebugV161.me())
        case "tripinside": showRaw(TripInsideDebugV147.view())
        case "tripqr": showRaw(SelfQRChekiV92View(name: "大阪", username: "", link: "https://later-social.later-social.workers.dev/t/abcdEFGH1234", photo: nil, tags: [], trip: .init(dest: "大阪", code: "OSA-LDNE", code3: "OSA", range: "11.25 → 11.27", members: ["あなた", "ようこ", "れな", "かい"].map { .init(name: $0, avatar: nil) }, days: ["1日目 11.25", "2日目 11.26", "3日目 11.27"]), onClose: {}))
        case "friends": showRaw(FriendsV68Preview())
        case "trip": showRaw(TripV83Preview())
        case "pop": showRaw(PopPreview())
        case "triphome": showRaw(TripHomeV83Preview())
        case "tripchat": showRaw(TripChatV129Preview())
        case "tripsettings": showRaw(TripSettingsPreviewV106())
        case "invitepass":   // F-Z-03:今の Tripの 券(InviteQROverlay)。KEY は 手元の 合言葉 だけ(人の Trip に して 通信しない)
            let g = LaterGroup(name: "大阪")
            g.inviteCode = "peach-meadow-river-3827"; g.ckZoneName = "debug"; g.ckZoneOwnerName = "debug_other"
            showRaw(InviteQROverlay(group: g, url: InviteConfig.joinLink(shareURL: URL(string: "https://www.icloud.com/share/0abcDEF123#Later")!), auraIndex: 1, memberCount: 4, onClose: {})
                .modelContainer(for: [UserProfile.self, LaterGroup.self], inMemory: true))
        case "tripend": showRaw(TripLeavePreviewV106())
        case "me": showRaw(MEV86Preview())
        case "friendcard": showRaw(ZStack { Color.black.opacity(0.62).ignoresSafeArea();  FriendCardV82Sheet(name: "れな", avatar: SampleData.photo("d"), tag: "雨の日", city: nil, times: ["08:14", "12:40"], mosaics: [SampleData.photo("d"), SampleData.photo("d")]).padding(8).frame(maxHeight: .infinity, alignment: .bottom) })
        case "dm": showRaw(DirectMessageView(friendID: "x", friendName: "れな", yesterdayCount: 4, injected: [.init(id: "1", senderID: "れな", text: "きのうの 写真 みた?", createdAt: Date()), .init(id: "2", senderID: "れな", text: "わたしの 帰り道", createdAt: Date())]))
        case "profile": showRaw(ProfileDebugV132.view())
        case "teaser": showRaw(TeaserDebugV152.view())
        case "cksharelab": showRaw(CKShareLabView())
        case "lattaglab": showRaw(LattagLabView())
        case "serverreveal": NotificationCenter.default.post(name: .lattagRevealCheck, object: nil, userInfo: ["force": true])
        case "friendfeed": showRaw(FriendFeedDebugV153())
        case "recap": showRaw(RecapV152View(stats: RecapStatsV152.make(entries: (0..<60).map { i in
            RecapTallyV152.Entry(at: Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 1 + i % 28, hour: [9, 16, 16, 17, 22, 16][i % 6], minute: 12))!.timeIntervalSince1970, tags: [["エモい", "帰り道", "放課後"][i % 3]]) }),
                                            keptImages: ["d", "a", "b"].compactMap { SampleData.photo($0) }, onClose: {}))
        case "boarding": showRaw(BoardingGateV111(tripName: "修学旅行", colorIndex: 1, seatIndex: 1, memberLimit: 8, occupied: 1, myName: "たつき", myAvatar: SampleData.photo("f"), onDone: {}))
        case "framecolor": showRaw(ScreenFrameColorSheet(onClose: {}).frame(maxHeight: .infinity, alignment: .bottom).background(Color.black))
        case "notifask": showRaw(NotifAskSheetV111(why: .friend, onOK: {}, onLater: {}).frame(maxHeight: 500).frame(maxHeight: .infinity, alignment: .bottom).background(Color.black))
        case "notifsettings": showRaw(NotifSettingsV111View(onClose: {}))
        case "iconpicker": showRaw(IconPickerV81Sheet(name: "ゆい", current: SampleData.photo("f"),     // F-E-02:今日の 分は 鍵(押せない)・ひらいた 写真だけ えらべる
                                                       recent: [(id: "t0", image: nil, label: ProfileRevealRulesV170.developingNote, locked: true), (id: "t1", image: nil, label: ProfileRevealRulesV170.lockedNote, locked: true)]
                                                           + ["d", "a", "b", "c", "e", "f"].enumerated().map { (id: "o\($0.offset)", image: SampleData.photo($0.element), label: $0.offset == 0 ? "きのう" : nil, locked: false) },
                                                       onSave: { _ in }, onClose: {}))
        case "profileedit": showRaw(ProfileEditV88View(name: "ゆい", tags: ["カフェ", "音楽", "夜型"], avatar: SampleData.photo("f"), onPhoto: {}, onSave: { _, _ in }, onClose: {}))
        case "music": showRaw(MusicSheet(current: nil, onDone: { _ in }))
        case "reveal": showRaw(ReleaseRevealV89View(image: SampleData.photo("d"), ordinal: 1, count: 2, tag: "放課後", time: "17:42", place: "鎌倉市", playsReveal: true, onFinish: { _ in }))
        case "reveal0": showRaw(ReleaseRevealV89View(image: SampleData.photo("d"), ordinal: 1, count: 2, tag: "放課後", time: "17:42", place: "鎌倉市", playsReveal: false, noFriends: true, onFinish: { _ in }))   // F-B-07:友だち 0人の ひらいた 画面(ひらいた あとの 下の 段)
        case "qr": showRaw(SelfQRChekiV92View(name: "ゆい", username: "yui_0612", link: "https://later-app-f2606.firebaseapp.com/u/yui_0612", photo: SampleData.photo("f"), tags: ["カフェ", "音楽", "夜型"], onClose: {}))
        case "shutter": showRaw(HStack(spacing: 8) { ForEach([0.0, 0.4, 0.75, 1.0], id: \.self) { k in ShutterIconV94(progress: k, holding: k > 0, video: false, recording: false, dead: false, late: false, snapToken: 0).frame(width: 104, height: 104) } }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black))
        case "trippass": showRaw(TripPassView(data: DebugTripV98.pass, newlyMade: UserDefaults.standard.object(forKey: "debugNew") as? Bool ?? true, onStart: {}, onClose: {}))
        case "tripboard": showRaw(TripBoardingView(name: "京都 2泊3日", date: "11/18", key: "meadow95", cover: SampleData.photo("d"), me: "ゆい", people: [TripSeatPerson(id: "1", name: "ゆい", image: SampleData.photo("f"))], onSend: {}, onQR: {}))
        case "tripseats": showRaw(VStack { TripSeatMap(people: DebugTripV98.people, small: true).padding(16) }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: "111113")))
        case "intro": showRaw(IntroStoryView(kind: IntroKind(rawValue: UserDefaults.standard.string(forKey: "debugIntroKind") ?? "") ?? .friends, startAt: UserDefaults.standard.double(forKey: "debugIntroAt"), onClose: { _ in }))
        case "widgetguide": showRaw(WidgetGuideV96Sheet(firstTime: true, onClose: {}))
        case "usage": showRaw(UsageGuideV105Sheet(onClose: {}))
        case "widgethowto": showRaw(WidgetHowToV104(choice: .lens, sample: WidgetGuideV96.sample(), onBack: {}))
        case "live": showRaw(DebugLiveView())
        case "widgets": showRaw(DebugWidgetsView())
        case "settings": showRaw(SettingsV87Sheet(name: "ゆい", username: "yui_0612", avatar: SampleData.photo("f"), blockedCount: 0))
        case "settings143": showRaw(SettingsV143Sheet(name: "ゆい", username: "yui_0612", avatar: SampleData.photo("f"), blockedCount: 0, groupCount: 1))   // F-Z-03:今の 設定(版の 表示の 字)
        case "tripnew143": showRaw(TripNewV143View(friends: [("a", "れな"), ("b", "あや"), ("c", "そら")].map { GroupCreateFriend(id: $0.0, name: $0.1, avatarData: nil, seed: UUID()) }, myAvatar: SampleData.photo("f"), onClose: {})
            .modelContainer(for: [UserProfile.self, LaterGroup.self], inMemory: true))   // F-Z-03:今の Trip を つくる
        case "capture": showRaw(CaptureDebugV134())
        // F-C-04:撮った 直後に ひらく 1枚を 待つ 幕(撮った チェキの ぼかし + 届けています)
        case "revealwait": showRaw(ZStack { Color.black.ignoresSafeArea(); RevealWaitCurtainV14(blur: SampleData.photo("d").map { V64Images.blurred(key: "debug-revealwait", source: $0, radius: 10) }) })
        case "onbq": showRaw(ZStack(alignment: .top) { Color.black.ignoresSafeArea(); OBQuestionV134 { _ in }.padding(.top, 56); OBProgressV134(filled: 1, onBack: {}) }.preferredColorScheme(.dark))
        case "onbwhy": showRaw(ZStack(alignment: .top) { Color.black.ignoresSafeArea(); OBWhyV134 {}.padding(.top, 56); OBProgressV134(filled: 2, onBack: {}) }.preferredColorScheme(.dark))
        case "onbgo": showRaw(ZStack(alignment: .top) { Color.black.ignoresSafeArea(); OBGoV134(onProgress: { _ in }, onFinish: {}).padding(.top, 56); OBProgressV134(filled: 5, onBack: {}) }.preferredColorScheme(.dark))
        case "friendnotice165": showRaw(FriendNoticeDebugV165())
        case "invitelink170": showRaw(InviteLinkDebugV170.view())   // 段階9:招待リンクを ひらいた 側(`-debugInviteLinkPhase direct|story|own|requested|joined|unusable|failed`)
        case "inbox": showRaw(InboxDebugV108.view())               // F-D-02:お知らせ(申請の 承認 ・ Trip の 招待)`-debugFriendAction busy|fail`
        case "myyesterday": showRaw(MyYesterdayDebugV143.view())   // F-B-02:自分の きのうの ビューア(見本の 3枚)
        case "friendlink": showRaw(FriendLinkDebugV108.view())     // F-D-02:/u/<ID> の カード(`-debugLinkIncoming YES` = 承認 ・ `-debugFriendAction busy|fail|ok`)
        case "sharecardv164": showRaw(ShareCardDebugV164())
        case "sharecard": showRaw(ShareCardScreenV134(image: SampleData.photo("d"), captured: Calendar.current.date(bySettingHour: 17, minute: 12, second: 0, of: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()) ?? Date(), tag: "帰り道", onClose: {}))
        case "invite": showRaw(InviteV134View(name: "たつき", photos: ["d", "a", "b", "c"].map { SampleData.photo($0) }, onSend: {}, onCopy: {}, onQR: {}, onClose: {}))
        case "tag": showRaw(TagDebugHostV153(initial: UserDefaults.standard.bool(forKey: "debugTags") ? ["エモい", "天気よすぎ"] : []).background(Color.black).preferredColorScheme(.dark))
        default: return false
        }
        return true
    }

    /// 起動引数:`simctl launch booted <BID> -debugRoute opening -debugT 2.0`(確認ダイアログが 出る URL の かわり)
    static func runLaunchRoute() {
        DebugSeed.runIfRequested()
        let d = UserDefaults.standard
        guard let route = d.string(forKey: "debugRoute") else { return }
        var comps = URLComponents(string: "lattag://debug/\(route)")!
        if d.object(forKey: "debugT") != nil { comps.queryItems = [URLQueryItem(name: "t", value: String(d.double(forKey: "debugT")))] }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { _ = handle(comps.url!) }
    }

    /// 状態メニューの「オープニングを もう一度」:今の 画面の 上で 最初から(おわったら 取りのぞく)
    static func playOpening() {
        OpeningDebug.frozenT = nil
        show(OpeningV72View(variant: .full, start: Date(), onFinish: { hide() }))
    }

    /// 見本画像と くらべる ため だけ:モックが かいている 端末の わく(ダイナミックアイランド ・ 時計 ・ 電波 ・ 電池 ・ 丸い かど)を 重ねる。本番には 入らない
    static func show<V: View>(_ view: V) {
        showRaw(ZStack { view; DebugMockChrome() })
    }

    static func showRaw<V: View>(_ view: V) {
        // 注意:`UITextField.appearance().keyboardAppearance` / `UITextView.appearance()` は 使わない。keyboardAppearance は UIAppearance の 対象では なく、
        // 日本語入力などで キーボードの 中の 非表示の UITextView が つくられた 時に NSInternalInconsistencyException で アプリが 落ちる(iOS 26)。
        // 暗い キーボードは 下の `overrideUserInterfaceStyle = .dark` で 出す
        hide()
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow) else { return }
        let vc = UIHostingController(rootView: view)
        vc.view.frame = window.bounds
        vc.view.backgroundColor = .clear
        vc.overrideUserInterfaceStyle = .dark
        window.addSubview(vc.view)
        host = vc
        // 親 VC に つなぐ(SwiftUI の 環境が 動くように)
        window.rootViewController?.addChild(vc)
        vc.didMove(toParent: window.rootViewController)
    }

    static func hide() {
        OpeningDebug.frozenT = nil
        host?.willMove(toParent: nil)
        host?.view.removeFromSuperview()
        host?.removeFromParent()
        host = nil
    }
}

/// オープニングの 時間を 止めて 撮る ための 値
enum OpeningDebug {
    nonisolated(unsafe) static var frozenT: Double?
}

/// DEBUG:Home(V64)を 起動引数の 状態で 直接 出す。
/// 例:`-debugRoute home -debugShots 2 -debugFriends 3 -debugRequests 1 -debugHint 1 -debugBackdrop 1`
struct HomeV64Preview: View {
    var body: some View {
        let d = UserDefaults.standard
        var input = HomeV64Input()
        input.shotsUsed = d.integer(forKey: "debugShots")
        input.isNight = d.bool(forKey: "debugNight")
        input.isFirstDay = d.bool(forKey: "debugFirstDay")
        let friends = d.integer(forKey: "debugFriends")
        input.friendCount = friends
        input.requestCount = d.integer(forKey: "debugRequests")
        input.showHint = d.bool(forKey: "debugHint")
        input.pressedFocus = d.bool(forKey: "debugFocus")
        input.spotlight = d.bool(forKey: "debugVeil")
        input.openLiveAtStart = d.bool(forKey: "debugLive")
        input.debugClock = d.bool(forKey: "debugLive") ? Calendar.current.date(bySettingHour: 11, minute: 54, second: 59, of: Date()) : nil
        // v68 の 見本は 朝 7:33:50(ひらくまで 1:26:10)。-debugMock 1 で 見本と 同じ 時刻 ・ 同じ アバターに する
        if d.bool(forKey: "debugMock") {
            // v82 の 見本は 12:39:22(消灯まで 11:20:38)。夜は -debugNight 1(7:33:50)
            input.debugClock = d.bool(forKey: "debugNight") ? Calendar.current.date(bySettingHour: 7, minute: 33, second: 50, of: Date()) : Calendar.current.date(bySettingHour: 12, minute: 39, second: 22, of: Date())
            input.avatar = SampleData.photo("f")
            input.avatarName = "たつき"
        }
        input.avatarBadge = d.object(forKey: "debugBadge") == nil ? true : d.bool(forKey: "debugBadge")
        input.faces = SampleData.faces(count: d.integer(forKey: "debugFaces"))
        if d.bool(forKey: "debugBackdrop") {
            let k = d.string(forKey: "debugPhoto") ?? "d"
            input.backdrop = [SampleData.photo(k) ?? SampleData.blurryPhoto(seed: 1)]
            input.yesterdayPhoto = SampleData.photo("a") ?? SampleData.blurryPhoto(seed: 2)
        }
        input.page = d.integer(forKey: "debugPage")
        if d.string(forKey: "debugTrips") != "none" {
            let cal = Calendar.current, today = cal.startOfDay(for: Date())
            func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: today) ?? today }
            func ti(_ name: String, _ s: Int, _ e: Int, _ color: Int, _ cover: String, shots: Int = 0) -> TripHubItem {
                TripHubItem.debugSample(id: UUID(), name: name, members: 3, memberImages: [SampleData.photo("a"), SampleData.photo("b"), SampleData.photo("c")], memberNames: ["よ", "れ", "か"], cover: SampleData.photo(cover), start: day(s), end: day(e), created: day(s - 5), color: color, shotsToday: shots, photoCount: 20)
            }
            input.tripItems = [ti("大阪", -1, 1, 0, "e", shots: 14), ti("部活の 合宿", 4, 6, 2, "c"), ti("京都", -28, -26, 3, "a")]
        }
        let names = ["あや", "れな", "そら"], cols = [Color(hex: "61DD7A"), Color(hex: "7FB0FF"), Color(hex: "6FCB8C")]
        input.friends = (0..<min(3, friends)).map { HomeV64Friend(id: "fr\($0)", name: names[$0], color: cols[$0], image: SampleData.photo(["b", "b", "f"][$0]), avatar: SampleData.photo(["b", "b", "f"][$0]), shots: [3, 2, 0][$0], time: ["17:05", "12:40", nil][$0]) }
        input.friendsCardPhoto = friends > 0 ? SampleData.photo("b") : nil
        if input.requestCount > 0 {
            let rn = friends > 0 ? [("ひなた", "@hinata_3304", "1h", "a"), ("りこ", "@riko_6982", "2h", "c"), ("さき", "@saki_6611", "5h", "b")] : [("りこ", "@riko_6982", "2h", "c"), ("さき", "@saki_6611", "5h", "b")]
            input.requests = rn.enumerated().map { i, r in HomeV64Request(id: "rq\(i)", name: r.0, handle: r.1, ago: r.2, color: Color(hex: "7FB0FF"), image: SampleData.photo(r.3)) }
        }
        input.requestFaces = SampleData.faces(count: input.requestCount > 0 ? 3 : 0)
        input.yesterdayThumbs = true ? [HomeV64Thumb(id: "t0", image: SampleData.photo("a"), time: "18:42"), HomeV64Thumb(id: "t1", image: SampleData.photo("b"), time: "16:05"), HomeV64Thumb(id: "t2", image: SampleData.photo("c"), time: "21:13")] : []
        input.tripSamples = ["f", "c", "e"].compactMap { SampleData.photo($0) }
        if d.bool(forKey: "debugTrip") {
            let faces = [("ゆ", "F4F1EA"), ("れ", "7FB0FF"), ("あ", "61DD7A"), ("そ", "61D278")].map { HomeV64Face(id: $0.0, initial: $0.0, color: Color(hex: $0.1)) }
            input.trip = HomeV64TripInfo(id: UUID(), name: "Kyoto", members: faces, frames: [0, 1, 2, 1, 3, 2, 0, 1] + [Int?](repeating: nil, count: 15), cover: SampleData.photo("b"), sub: "京都 2泊3日 ・ 11.16 — 11.18", dayText: "DAY 2 / 3", unread: 2)
        }
        input.debugScroll = CGFloat(d.integer(forKey: "debugScroll"))
        input.debugSection = d.string(forKey: "debugSection")
        var low = HomeV64LowerData()
        let P = SampleData.photo
        low.today = { let c = Calendar.current; let ds = [(9, 12), (13, 40), (20, 43)].compactMap { c.date(bySettingHour: $0.0, minute: $0.1, second: 0, of: Date()) }
            return .init(thumbs: [P("c"), P("a"), P("e")], times: ["09:12", "13:40", "20:43"], dates: ds) }()
        low.hero = .init(photo: P("d"), tag: "#朝", tagColor: Color(hex: "9ED8FF"), dateLabel: "11/15", moments: 6, people: 4, daysLeft: 6)
        low.tiles = [.init(photo: P("d"), name: "あや", time: "17:05"), .init(photo: P("b"), name: "you", time: "16:05", own: true), .init(photo: P("d"), name: "れな", time: "12:40"), .init(photo: P("e"), name: "そら", time: "09:12")]
        low.albums = (1...6).map { k in let lf = HVL.albumLeft(daysLeft: 7 - k, date: Calendar.current.date(byAdding: .day, value: -k, to: Date()) ?? Date()); return .init(label: "Nov \(16 - k)", left: lf.text, tiles: [[P("c"), P("d"), P("e")], [P("e"), P("f"), nil], [P("a"), P("b"), P("c")], [P("d"), P("e"), P("f")], [P("a"), P("c"), P("e")], [P("b"), P("d"), P("f")]][k - 1], more: [8, 5, 12, 3, 9, 6][k - 1], hot: lf.hot) }
        low.onThisDay = (P("c"), 335, "'26 10 17")
        if d.bool(forKey: "debugTrip") { low.trips = [(id: UUID(), name: "Kyoto", sub: "京都 2泊3日", cover: SampleData.photo("b"), day: "DAY 2 / 3", unread: 2)] }
        input.lower = low
        // -debugHour 7 で 9:00 まえ(きのうの カードは ぼかし + 鍵)
        input.now = Calendar.current.date(bySettingHour: d.object(forKey: "debugHour") == nil ? 11 : d.integer(forKey: "debugHour"), minute: 54, second: 0, of: Date()) ?? Date()
        return HomeV64View(input: input).background(Color.black).ignoresSafeArea()
    }
}

extension SampleData {
    /// DEBUG(シミュレータ)だけ:モックから 取り出した 見本写真(`/tmp/lattag_ph/<a-f>.jpg`)。無ければ nil
    static func photo(_ key: String) -> UIImage? { UIImage(contentsOfFile: "/tmp/lattag_ph/\(key).jpg") }

    static func faces(count: Int) -> [HomeV64Face] {
        let colors = [Color(hex: "EE5E9C"), Color(hex: "9ED8FF"), LattagPalette.lime]
        return (0..<min(3, count)).map { HomeV64Face(id: "f\($0)", initial: ["あ", "ケ", "ゆ"][$0], color: colors[$0], image: photo(["d", "c", "b"][$0])) }
    }

    /// 見本の 写真の かわり(ぼかして 使う 色の 面)
    static func blurryPhoto(seed: Int) -> UIImage {
        let size = CGSize(width: 260, height: 356)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let palettes: [[UIColor]] = [[UIColor(red: 0.62, green: 0.45, blue: 0.42, alpha: 1), UIColor(red: 0.2, green: 0.26, blue: 0.55, alpha: 1), UIColor(red: 0.06, green: 0.07, blue: 0.14, alpha: 1)],
                                         [UIColor(red: 0.95, green: 0.6, blue: 0.3, alpha: 1), UIColor(red: 0.3, green: 0.18, blue: 0.2, alpha: 1), UIColor(red: 0.5, green: 0.35, blue: 0.5, alpha: 1)]]
            let p = palettes[seed % palettes.count]
            let g = CGGradient(colorsSpace: nil, colors: p.map(\.cgColor) as CFArray, locations: [0, 0.55, 1])!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width * 0.4, y: size.height), options: [])
            for i in 0..<4 {
                let c = p[i % p.count].withAlphaComponent(0.7)
                c.setFill()
                ctx.cgContext.fillEllipse(in: CGRect(x: CGFloat(i * 53 % 200), y: CGFloat(i * 97 % 280), width: 120, height: 120))
            }
        }
    }
}

/// DEBUG:Lattag yesterday(`-debugShots 2 -debugTab 1 -debugNotices 1 -debugMine 1 -debugFilter 帰り道`)
struct YesterdayV64Preview: View {
    var body: some View {
        let d = UserDefaults.standard
        let y = Self.makeInput()
        if !d.bool(forKey: "debugGM") { GoodMorningStore.markShown(now: y.now) } else { UserDefaults.standard.removeObject(forKey: GoodMorningStore.key) }
        return HomeV134View(input: y, startTab: d.integer(forKey: "debugTab"))
    }

    /// きのうの 画面の 見本の 中身(`yesterday` と `yesterday64` で 同じ もの)
    static func makeInput() -> YesterdayV64Input {
        let d = UserDefaults.standard
        var y = YesterdayV64Input()
        let ph = { (k: String) in SampleData.photo(k) }
        y.shotsUsed = d.object(forKey: "debugShots") == nil ? 2 : d.integer(forKey: "debugShots")
        y.startTab = d.integer(forKey: "debugTab")
        y.startViewing = d.string(forKey: "debugViewing")
        y.requestCount = d.integer(forKey: "debugRequests")
        y.avatar = ph("f"); y.avatarName = "you"
        y.openNotices = d.bool(forKey: "debugNotices")
        y.openMine = d.bool(forKey: "debugMine")
        if d.object(forKey: "debugScrollY") != nil { y.debugScrollY = CGFloat(d.double(forKey: "debugScrollY")) }
        y.mineIndex = d.object(forKey: "debugMineIndex") == nil ? 1 : d.integer(forKey: "debugMineIndex")
        y.now = Calendar.current.date(bySettingHour: 12, minute: 3, second: 0, of: Date()) ?? Date()
        y.mine = [.init(id: "m1", image: ph("b"), time: "09:12", tag: "帰り道"), .init(id: "m2", image: ph("d"), time: "13:40", tag: "放課後"), .init(id: "m3", image: ph("e"), time: "18:05", tag: "夕焼け")]
        let rx: [UIImage?] = [ph("d"), ph("a"), ph("f")]
        y.posts = [
            .init(id: "rena", name: "れな", avatar: ph("d"), place: "鎌倉市", when: "きのう 17:00", photos: [.init(id: "r1", image: ph("a"), time: "17:00", tag: "夕焼け"), .init(id: "r2", image: ph("b"), time: "13:10", tag: "おやつ"), .init(id: "r3", image: ph("c"), time: "09:30", tag: "電車")], caption: nil, reactors: rx, friendID: "rena"),
            .init(id: "aya", name: "あや", avatar: ph("a"), place: "横浜市", when: "きのう 18:05", photos: [.init(id: "a1", image: ph("e"), time: "18:05", tag: "おやつ"), .init(id: "a2", image: ph("f"), time: "12:40", tag: "教室"), .init(id: "a3", image: ph("a"), time: "17:30", tag: "夕焼け")], caption: "この 自販機 すき", reactors: [ph("d"), ph("a"), ph("e")], friendID: "aya"),
            .init(id: "hina", name: "ひなた", avatar: ph("b"), photos: [.init(id: "h1", image: ph("f"), time: "", tag: nil)], caption: nil, published: false, friendID: "hina"),
            .init(id: "sora", name: "そら", avatar: ph("c"), place: "藤沢市", when: "きのう 09:12", photos: [.init(id: "s1", image: ph("c"), time: "09:12", tag: "電車"), .init(id: "s2", image: ph("d"), time: "16:00", tag: "帰り道")], caption: nil, reactors: [ph("a")], friendID: "sora"),
            .init(id: "yui", name: "ゆい", avatar: ph("e"), photos: [.init(id: "y1", image: ph("a"), time: "", tag: nil)], caption: nil, published: false, friendID: "yui"),
        ]
        y.cells = [.init(id: "a1", photo: ph("a"), name: "あや", time: "17:05", tag: "夕焼け"), .init(id: "m", photo: ph("a"), name: "鎌倉市", time: nil, tag: "夕焼け")]
        y.notices = [
            .init(id: "n1", name: "あや", avatar: ph("a"), text: "あなたの #夕焼け に リアクション", time: "2分", isNew: true),
            .init(id: "n2", name: "れな", avatar: ph("c"), text: "コメント「この 空 すき」", time: "14分", isNew: true),
            .init(id: "n3", name: "ひなた", avatar: ph("b"), text: "Friend申請が とどきました", time: "1時間", isNew: true, approveID: "r1"),
            .init(id: "n4", kind: .lattag, name: "Lattag", avatar: nil, text: "きのうの 3枚が ひらきました", time: "9:00"),
            .init(id: "n6", name: "そら", avatar: ph("d"), text: "あなたの #帰り道 に リアクション", time: "きのう"),
        ]
        switch d.string(forKey: "debugFriendsMode") ?? "" {
        case "first": y.mine = []; y.posts = []; y.friendCount = 0
        case "nofriends": y.posts = []; y.friendCount = 0
        case "noown": y.mine = []; y.friendCount = 3
        default: y.friendCount = 3
        }
        if d.string(forKey: "debugTrips") != "none" {
            let cal = Calendar.current, today = cal.startOfDay(for: Date())
            func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: today) ?? today }
            func item(_ name: String, _ s: Int, _ e: Int, _ color: Int, cover: String, members: Int = 3, shots: Int = 0, photos: Int = 0) -> TripHubItem {
                TripHubItem.debugSample(id: UUID(), name: name, members: members, memberImages: [ph("a"), ph("b"), ph("c")], memberNames: ["よ", "れ", "か"], cover: ph(cover), start: day(s), end: day(e), created: day(s - 5), color: color, shotsToday: shots, photoCount: photos)
            }
            y.trips = [item("大阪", -1, 1, 0, cover: "e", shots: 14), item("部活の 合宿", 4, 6, 2, cover: "c", members: 5), item("沖縄", 13, 16, 1, cover: "d"),
                       item("京都", -28, -26, 3, cover: "a", photos: 41), item("伊豆", -50, -48, 1, cover: "b", photos: 18)]
        }
        // v134:撮った 時刻(きのう)と ひらいた 状態
        let cal0 = Calendar.current
        func yd(_ h: Int, _ m: Int) -> Date { cal0.date(bySettingHour: h, minute: m, second: 0, of: cal0.date(byAdding: .day, value: -1, to: y.now) ?? y.now) ?? y.now }
        let hrs = [(9, 12), (13, 40), (18, 5)]
        for i in y.mine.indices { y.mine[i].captured = yd(hrs[i % 3].0, hrs[i % 3].1); y.mine[i].opened = i < d.integer(forKey: "debugOpened") }
        for pi in y.posts.indices { for k in y.posts[pi].photos.indices { y.posts[pi].photos[k].captured = yd(16 + k, 42 - k * 7) } }
        y.shotTimes = (0..<min(3, y.shotsUsed)).map { _ in y.now.addingTimeInterval(-3600) }
        y.requestItems = [.init(id: "r1", name: "りこ", sub: "@riko_6982 · 共通の友だち ようこ"), .init(id: "r2", name: "さき", sub: "@saki_6611 · 同じTrip")].prefix(d.integer(forKey: "debugRequests")).map { $0 }
        y.tripBadge = 1
        if d.object(forKey: "debugHour") != nil { y.now = cal0.date(bySettingHour: d.integer(forKey: "debugHour"), minute: 30, second: 0, of: y.now) ?? y.now }
        return y
    }
}

/// DEBUG:Trip を つくる(`-debugStep 0〜3 -debugPass 1 -debugTripName "京都 2泊3日"`)
struct TripV83Preview: View {
    var body: some View {
        let d = UserDefaults.standard
        let ph = { (k: String) in SampleData.photo(k) }
        let cal = Calendar.current
        let y = cal.component(.year, from: Date())
        var draft = TripDraft()
        draft.name = d.string(forKey: "debugTripName") ?? ""
        draft.start = cal.date(from: DateComponents(year: y, month: 11, day: 17)) ?? Date()
        draft.end = cal.date(from: DateComponents(year: y, month: 11, day: 19)) ?? Date()
        draft.invited = ["a", "b"]
        let step = d.integer(forKey: "debugStep")
        draft.coverIndex = step == 3 && !d.bool(forKey: "debugPass") ? 3 : 0
        let friends = [("a", "れな"), ("b", "あや"), ("c", "そら"), ("d", "ひなた")].map { GroupCreateFriend(id: $0.0, name: $0.1, avatarData: nil, seed: UUID()) }
        return TripNewV83View(friends: friends, photos: ["a", "b", "c", "d", "e", "f"].map { ph($0) }, myAvatar: ph("f"), startStep: step, startDraft: draft, onClose: {}, previewPass: d.bool(forKey: "debugPass"), todayOverride: draft.start)
            .modelContainer(for: [UserProfile.self, LaterGroup.self], inMemory: true)
    }
}

/// DEBUG:Trip の ホーム(`-debugScrollY 400`)
struct TripHomeV83Preview: View {
    var body: some View {
        let d = UserDefaults.standard
        let ph = { (k: String) in SampleData.photo(k) }
        let ms: [TripRoomData.Member] = [.init(id: "me", name: "you", avatar: ph("f")), .init(id: "a", name: "れな", avatar: nil), .init(id: "b", name: "あや", avatar: nil), .init(id: "c", name: "そら", avatar: nil)]
        var data = TripRoomData(name: "Kyoto", sub: "京都 2泊3日 ・ 11/20 〜 11/22", dayNumber: 2, dayTotal: 3, colorIndex: 1, cover: ph("b"), members: ms, shotsToday: 7, shooters: Array(ms.prefix(3)))
        let all = ["b", "c", "d", "e", "f", "a", "b", "c"].map { ph($0) }
        data.days = [.init(id: "d1", number: 1, date: "11/20(金)", opened: 23, photos: all), .init(id: "d2", number: 2, date: "11/21(土)", opened: 7, photos: all, isToday: true), .init(id: "d3", number: 3, date: "11/22(日)", opened: 0, photos: Array(repeating: nil, count: 4), isFuture: true)]
        data.chat = .init(name: "れな", text: "あと そらだけ。はよ 撮って", face: ms[1])
        data.unread = 2
        return TripRoomView(data: data, debugScrollY: d.object(forKey: "debugScrollY") == nil ? nil : CGFloat(d.double(forKey: "debugScrollY")))
    }
}

/// DEBUG:Trip の チャット(`-debugTray photos|stickers`)。見本の メッセージ + 見本の 写真
struct TripChatV129Preview: View {
    @State private var container: ModelContainer = {
        let schema = Schema([LaterPhoto.self, LaterGroup.self, UserProfile.self, PhotoVote.self, BlockedUser.self, ExposureDay.self])
        return try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }()
    var body: some View {
        let cal = Calendar.current
        let day0 = cal.startOfDay(for: cal.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        func t(_ d: Int, _ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: cal.date(byAdding: .day, value: d, to: day0) ?? day0) ?? day0 }
        let g = LaterGroup(name: "Kyoto")
        g.creationDate = day0; g.tripColor = 1; g.tripStart = day0; g.tripEnd = cal.date(byAdding: .day, value: 2, to: day0)
        let names = [("me", "ゆい"), ("rena", "れな"), ("aya", "あや"), ("sora", "そら")]
        for (rn, n) in names { let u = UserProfile(name: n, username: rn); u.cloudKitUserRecordName = rn; g.members.append(u) }
        for (i, k) in ["b", "c", "d", "e"].enumerated() {
            if let img = SampleData.photo(k), let data = img.jpegData(compressionQuality: 0.8) {
                let p = LaterPhoto(imageData: data, captureDate: t(0, 10 + i, 0), unlockDate: t(1, 9, 0)); p.ckRecordName = "ph\(i + 1)"; g.photos.append(p)
            }
        }
        // きょう 撮った 写真(一覧に 出ては いけない)
        if let img = SampleData.photo("f"), let data = img.jpegData(compressionQuality: 0.8) {
            let p = LaterPhoto(imageData: data, captureDate: Date(), unlockDate: t(2, 9, 0)); p.ckRecordName = "today"; g.photos.append(p)
        }
        let gid = g.id
        func m(_ id: String, _ who: String, _ at: Date, _ kind: ChatMessage.Kind = .text, text: String = "", sticker: String? = nil, photo: String? = nil) -> ChatMessage {
            ChatMessage(id: id, groupID: gid, senderId: who, kind: kind, text: text, stickerId: sticker, photoRecordName: photo, sentAt: at, expiresAt: at.addingTimeInterval(86400 * 7))
        }
        let msgs = [m("s", "rena", t(0, 8, 1), .system, text: "れなが 乗りました"), m("1", "rena", t(0, 8, 2), text: "のった〜!"), m("2", "aya", t(0, 8, 3), .sticker, sticker: "star-sun"),
                    m("3", "me", t(0, 8, 10), text: "あした 9:00 に ひらくの 楽しみ"), m("4", "aya", t(1, 10, 24), .photo, photo: "ph1"), m("5", "rena", t(1, 10, 31), text: "あと そらだけ。はよ 撮って"),
                    m("6", "rena", t(1, 10, 32), text: "さむい"), m("7", "me", t(1, 13, 4), text: "まって 今 京都タワー"), m("8", "sora", t(1, 13, 4), text: "えらい")]
        return TripChatV129View(group: g, onClose: {}, readCount: { $0.senderId == "me" ? 3 : 0 }, debugMessages: msgs, debugMe: "me", debugTray: UserDefaults.standard.string(forKey: "debugTray"))
            .modelContainer(container)
    }
}

/// DEBUG:ME(`-debugMeState ready|seen -debugMeScroll 700 -debugMeDay 2026-11-16 -debugMePlay 1 -debugMePlayT 0.8`)
struct MEV86Preview: View {
    var body: some View {
        let d = UserDefaults.standard
        let cal = RecapRules.calendar()
        let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 17, hour: 12, minute: 39, second: 22)) ?? Date()
        let keys = ["a", "b", "c", "d", "e", "f"]
        let tags = ["夕焼け", "帰り道", "おやつ", "教室", "電車", "自販機"]
        var shots: [MEV86Shot] = []
        let perDay = [2, 0, 2, 2, 1, 3, 2, 0, 2, 3, 3, 3, 3, 2, 3, 3]
        var n = 0
        for back in stride(from: 80, through: 1, by: -1) {
            guard let day = cal.date(byAdding: .day, value: -back, to: cal.startOfDay(for: now)) else { continue }
            let dayN = cal.component(.day, from: day)
            let count = back <= 16 && cal.component(.month, from: day) == 11 ? perDay[min(15, dayN - 1)] : [1, 0, 0, 1, 0, 1, 0][back % 7]
            for k in 0..<count {
                let t = cal.date(bySettingHour: 9 + k * 4, minute: 12 + back % 40, second: 0, of: day) ?? day
                shots.append(MEV86Shot(id: "p\(n)", date: t, tag: tags[(n + k) % 6], kept: (n % 3 == 0), image: SampleData.photo(keys[(n * 5 + k) % 6])))
                n += 1
            }
        }
        var recaps = RecapRules.missing(now: now, shots: shots.map { RecapShot(id: $0.id, date: $0.date, tag: $0.tag, kept: $0.kept) }, existing: [])
        recaps.sort { $0.start > $1.start }
        recaps = Array(recaps.prefix(9))
        if let i = recaps.firstIndex(where: { $0.kind == .week }) {
            let seen = (d.string(forKey: "debugMeState") ?? "seen") == "seen"
            recaps[i].state = seen ? .seen : .ready
            recaps[i].cover = recaps[i].photoIDs.first ?? ""
        }
        for i in recaps.indices where i > 1 { recaps[i].state = .seen }
        var data = MEV86Data(shots: shots, recaps: recaps, now: now)
        data.shots = shots
        var day: Date? = nil
        if let s = d.string(forKey: "debugMeDay") { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; day = f.date(from: s) }
        return MEV86View(data: data, startDay: day, startPlay: d.bool(forKey: "debugMePlay"), startPlayT: d.object(forKey: "debugMePlayT") == nil ? nil : d.double(forKey: "debugMePlayT"),
                         startScrollY: d.object(forKey: "debugMeScroll") == nil ? nil : CGFloat(d.double(forKey: "debugMeScroll")), startScrub: d.object(forKey: "debugMeScrub") == nil ? nil : d.integer(forKey: "debugMeScrub"))
    }
}

struct DebugMockChrome: View {
    var clock: String = UserDefaults.standard.string(forKey: "debugClockText") ?? "11:55"
    var dark = false
    var body: some View {
        GeometryReader { g in
            let ink = Color(hex: "111111")
            ZStack(alignment: .topLeading) {
                // 丸い かど
                Canvas { ctx, size in
                    var p = Path(CGRect(origin: .zero, size: size))
                    p.addRoundedRect(in: CGRect(origin: .zero, size: size), cornerSize: CGSize(width: 50, height: 50), style: .continuous)
                    ctx.fill(p, with: .color(Color(hex: "0D0D0F")), style: FillStyle(eoFill: true))
                }
                Text(clock).font(Typo.ui(700, 16)).foregroundStyle(UserDefaults.standard.bool(forKey: "debugChromeLight") ? .white : ink).offset(x: 42, y: 19)
                Capsule().fill(.black).frame(width: 122, height: 35).offset(x: (g.size.width - 122) / 2, y: 11)
                Image(systemName: "cellularbars").font(.system(size: 13, weight: .bold)).foregroundStyle(UserDefaults.standard.bool(forKey: "debugChromeLight") ? .white : ink).offset(x: 310, y: 21)
                RoundedRectangle(cornerRadius: 4).stroke(UserDefaults.standard.bool(forKey: "debugChromeLight") ? .white : ink, lineWidth: 1).frame(width: 25, height: 12).offset(x: 333, y: 23).opacity(0.9)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }
}

/// DEBUG:Friends 画面(`-debugRoute friends -debugFriends 3 -debugRequests 1`)
struct FriendsV68Preview: View {
    private static func data(_ k: String) -> Data? { try? Data(contentsOf: URL(fileURLWithPath: "/tmp/lattag_ph/\(k).jpg")) }
    private var screen: FriendsV68View {
        let d = UserDefaults.standard
        let n = d.integer(forKey: "debugFriends")
        let names = ["あや", "れな", "そら"], shots = [true, true, false], keys = ["b", "b", "f"]
        let friends = (0..<min(3, n)).map { HomeFriend(id: "fr\($0)", name: names[$0], avatarData: Self.data(keys[$0]), seed: UUID(), hasShot: shots[$0], city: nil, mosaicTiny: Self.data(keys[$0]), mosaicKey: "m\($0)", tag: nil, knockOff: false, isMe: false, groupIDs: []) }
        let reqs: [FriendRequests.Request] = d.integer(forKey: "debugRequests") > 0
            ? [FriendRequests.Request(id: "r0", fromUserID: "u0", toUserID: "me", fromName: "りこ", createdAt: Date().addingTimeInterval(-7200), fromUsername: "riko_6982"),
               FriendRequests.Request(id: "r1", fromUserID: "u1", toUserID: "me", fromName: "さき", createdAt: Date().addingTimeInterval(-18000), fromUsername: "saki_6611")] : []
        return FriendsV68View(myName: "you", friends: friends, groups: [], onClose: {}, injectedRequests: reqs)
    }
    var body: some View { screen }
}

#endif


#if DEBUG
enum DebugTripV98 {
    static var people: [TripSeatPerson] { [("ゆい", "f"), ("れな", "d"), ("そら", "f"), ("みお", "d")].enumerated().map { TripSeatPerson(id: "\($0.offset)", name: $0.element.0, image: SampleData.photo($0.element.1)) } }
    static var pass: TripPassData {
        TripPassData(name: "京都 2泊3日", sub: "Kyoto trip", from: "NOV 18", to: "NOV 20", days: 3, key: "meadow95", link: "https://later-app-f2606.firebaseapp.com/t/meadow95",
                     cover: SampleData.photo("d"), members: people.map(\.image), names: people.map(\.name))
    }
}
#endif


#if DEBUG
/// DEBUG:Trip の 設定(`-debugRoute tripsettings`)。保存は 動かさない(見た目だけ)
struct TripSettingsPreviewV106: View {
    @State private var group: LaterGroup = {
        let g = LaterGroup(name: "Kyoto")
        g.iconImageData = SampleData.photo("d")?.jpegData(compressionQuality: 0.8)
        return g
    }()
    var body: some View { TripSettingsV106Sheet(group: group, isHost: true) }
}

/// DEBUG:おわる 確認(`-debugRoute tripend`)
struct TripLeavePreviewV106: View {
    @State private var snap: LeaveSnapshot = {
        let g = LaterGroup(name: "大阪"); g.iconImageData = SampleData.photo("d")?.jpegData(compressionQuality: 0.8)
        return LeaveSnapshot(group: g, user: UserProfile(name: "me", username: "me"))
    }()
    var body: some View { GroupLeaveOverlay(snapshot: snap, haptics: ExposureHaptics(), perform: { try await Task.sleep(for: .seconds(0.3)) }, onCancel: {}, onHome: {}, isEndingTrip: true) }
}
#endif

#if DEBUG
extension TripHubItem {
    /// DEBUG:ひらいた 写真の 行の 見本(いまの Trip だけ ・ 4枚 + 鍵)
    static func debugSample(id: UUID, name: String, members: Int, memberImages: [UIImage?], memberNames: [String], cover: UIImage?, start: Date?, end: Date?, created: Date, color: Int, shotsToday: Int, photoCount: Int = 0) -> TripHubItem {
        var t = TripHubItem(id: id, name: name, members: members, memberImages: memberImages, memberNames: memberNames, cover: cover, start: start, end: end, created: created, color: color, shotsToday: shotsToday, photoCount: photoCount)
        t.openedThumbs = ["a", "b", "c", "d"].map { SampleData.photo($0) }
        t.openedDay = 1; t.openedCount = 18; t.hasLocked = shotsToday > 0
        t.lockedThumb = SampleData.photo("e").map { V64Images.blurred(key: "dbglock", source: $0, maxPixel: 48, radius: 8, saturation: 0.6) }
        return t
    }
}

/// DEBUG:プロフィール(`-debugRoute profile -debugProfileDays 13|0 -debugProfileLock 1 -debugTab 1 -debugScrollY 400`)
enum ProfileDebugV132 {
    @MainActor static func view() -> some View {
        let d = UserDefaults.standard
        let days = d.object(forKey: "debugProfileDays") == nil ? 13 : d.integer(forKey: "debugProfileDays")
        let lockYesterday = d.bool(forKey: "debugProfileLock")
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        var data = ProfileV82Data()
        data.name = "たつき"; data.username = "later_6sd6dr7v"
        data.avatar = d.bool(forKey: "debugNoPhoto") ? nil : SampleData.photo("f")
        data.tags = ["朝型", "散歩"]; data.since = "2026年11月 から"
        // v161:カバー(顔の 写らない 見本の 景色)・名前の 絵文字・アイコンの 日付(`-debugNoCover 1` で カバーなし・`-debugEmoji 🌷`)
        data.coverImage = d.bool(forKey: "debugNoCover") ? nil : UIImage(named: "SampleScene_a")
        data.nameEmoji = d.string(forKey: "debugEmoji") ?? "🌙"
        data.avatarDate = cal.date(from: DateComponents(year: 2026, month: 11, day: 1))
        data.sinceDate = cal.date(from: DateComponents(year: 2026, month: 11, day: 1)) ?? Date(); data.kept = 6
        data.streak = days > 0 ? 14 : 1; data.shots = days > 0 ? 38 : 2; data.opened = days
        data.waitedHours = days > 0 ? 312 : 0; data.waitedMonth = 11; data.todayIndex = 25
        data.waitedPerDay = (0..<30).map { n -> Double in days > 0 && n < 25 ? Double(8 + (n * 7) % 13) : 0 }
        data.cells = [ProfileDayCell(day: today, kind: .today, count: days > 0 ? 2 : 0, coverIndex: nil)]
        let keys = ["d", "a", "b", "c", "e", "f"]
        for i in 0..<days {
            let day = cal.date(byAdding: .day, value: -(i + 1), to: today) ?? today
            if i == 0 && lockYesterday { data.cells.append(ProfileDayCell(day: day, kind: .locked, count: 3, coverIndex: nil)); continue }
            data.cells.append(ProfileDayCell(day: day, kind: .opened, count: i % 3 == 1 ? 2 : 3, coverIndex: 0))
            data.covers[day] = SampleData.photo(keys[i % keys.count])
        }
        data.opened = data.cells.filter { $0.kind == .opened }.count
        data.trips = [ProfileTripRow(id: UUID(), name: "大阪", range: "11/22 〜 11/24", count: 14, cover: SampleData.photo("e")), ProfileTripRow(id: UUID(), name: "京都", range: "10/27 〜 10/29", count: 41, cover: SampleData.photo("a"))]
        return ProfileV82View(data: data, debugScrollY: d.object(forKey: "debugScrollY") == nil ? nil : CGFloat(d.double(forKey: "debugScrollY")), debugTab: d.integer(forKey: "debugTab"))
    }
}


/// v161:プロフィールの 頭(自分)の 確認用(`-debugRoute profilebereal -debugScrollY 380 -debugNoCover 1 -debugNoPhoto 1 -debugEmoji 🌷`)。写真は 顔の 写らない 見本の 景色
enum ProfileDebugV161 {
    @MainActor static func me() -> some View {
        let d = UserDefaults.standard, cal = Calendar.current
        var data = ProfileV82Data()
        data.name = d.string(forKey: "debugName") ?? "たつき"; data.username = d.string(forKey: "debugUsername") ?? "tatsuki_1130"; data.tags = ["朝型", "散歩", "カフェ"]
        data.avatar = d.bool(forKey: "debugNoPhoto") ? nil : UIImage(named: "SampleScene_f")
        data.coverImage = d.bool(forKey: "debugNoCover") ? nil : UIImage(named: "SampleScene_a")
        data.nameEmoji = d.string(forKey: "debugEmoji") ?? "🌙"
        data.avatarDate = cal.date(from: DateComponents(year: 2026, month: 11, day: 1))
        data.sinceDate = cal.date(from: DateComponents(year: 2026, month: 11, day: 1)) ?? Date()
        data.shots = 38; data.kept = 6; data.waitedHours = 412; data.waitedMonth = 12; data.todayIndex = 2
        // v165b:友だちの 並びの 確認(`-debugFriendsRow 5 -debugNewFriends 2`:友だち 5人・うち 2人に NEW)
        if d.object(forKey: "debugFriendsRow") != nil {
            let names = [("れな", "d"), ("あや", "a"), ("そら", "c"), ("ひなた", "b"), ("ゆい", "e"), ("かい", "f")]
            let n = d.integer(forKey: "debugFriendsRow")
            for (i, f) in names.prefix(n).enumerated() { var p = PersonV147(id: "dbgf\(i)", name: f.0, handle: "dbg\(i)", avatar: SampleData.photo(f.1), tags: [], relation: .friend); p.cover = nil; PeopleStoreV147.shared.upsert(p) }
            d.set(Array((0..<min(n, d.integer(forKey: "debugNewFriends"))).map { "dbgf\($0)" }), forKey: FriendAnnounceStoreV165.newKey)
        }
        // F-E-05:`-debugLockedDay YES` で きのうを「撮った けれど まだ ひらいて いない」(鍵)に
        let lockedYesterday = d.bool(forKey: "debugLockedDay")
        return ProfileV143View(data: data, dayInfo: { d in cal.isDateInToday(d) ? .init(kind: .today) : (lockedYesterday && cal.isDateInYesterday(d)) ? .init(kind: .locked) : (cal.component(.day, from: d) % 3 == 0 ? .init(kind: .photo, cover: nil, count: 2) : .init(kind: .empty)) },
                               debugScrollY: d.object(forKey: "debugScrollY") == nil ? nil : CGFloat(d.double(forKey: "debugScrollY")))
    }
}

/// DEBUG:撮影画面の 見た目(`-debugRoute capture`)。カメラ映像は シミュレータには ない。
/// F-C-01:`-debugCameraStatus denied|failed` で 許可なし / 起動できない 時の 案内
struct CaptureDebugV134: View {
    @StateObject private var camera = CaptureCameraModel()
    @State private var mode: CaptureMode = .photo
    var body: some View {
        GeometryReader { g in
            CaptureScreenV21(camera: camera, layout: CaptureLayout(size: g.size, safeTop: g.safeAreaInsets.top, safeBottom: g.safeAreaInsets.bottom),
                             tags: ["エモい", "天気よすぎ"], place: "目黒区", left: 2, mode: $mode, onBack: {}, onEditTags: {}, onPhoto: { _ in }, onRecorded: { _ in })
        }.ignoresSafeArea().background(Color.black).preferredColorScheme(.dark)
        .onAppear {
            switch UserDefaults.standard.string(forKey: "debugCameraStatus") {
            case "denied": camera.debugForce(.denied)
            case "failed": camera.debugForce(.failed)
            default: break
            }
        }
    }
}
#endif


#if DEBUG
import SwiftUI

/// v145 D3/D4:現像中の 画面・ひらく 所の 確認用(`-debugRoute developing -debugHour 12`)。写真が なくても 動く 色の グラデーションの 気配
enum DevelopingDebugV145 {
    static func grid(_ k: Int) -> LatentGrid {
        let palettes: [[(Float, Float, Float)]] = [[(0.95, 0.62, 0.35), (0.25, 0.35, 0.60)], [(0.30, 0.65, 0.45), (0.85, 0.80, 0.55)], [(0.90, 0.45, 0.55), (0.15, 0.15, 0.30)]]
        let p = palettes[k % 3]
        var rgb = [Float]()
        for r in 0..<8 { for c in 0..<6 {
            let f = Float(r) / 7 * 0.8 + Float(c) / 5 * 0.2
            rgb += [p[0].0 + (p[1].0 - p[0].0) * f, p[0].1 + (p[1].1 - p[0].1) * f, p[0].2 + (p[1].2 - p[0].2) * f]
        } }
        return LatentGrid(rgb: rgb)
    }

    @MainActor static func view() -> some View {
        let d = UserDefaults.standard
        let hour = d.object(forKey: "debugHour") != nil ? d.integer(forKey: "debugHour") : 12
        let n = d.object(forKey: "debugShots") != nil ? d.integer(forKey: "debugShots") : 3
        let cal = Calendar.current
        let now = cal.date(bySettingHour: hour, minute: 12, second: 0, of: Date()) ?? Date()
        let base = hour < 9 ? (cal.date(byAdding: .day, value: -1, to: now) ?? now) : now
        let shots = (0..<n).map { i -> DevelopingShot in
            let at = cal.date(bySettingHour: [9, 12, 15][i % 3], minute: 12, second: 0, of: base) ?? base
            return DevelopingShot(id: "dbg\(i)", shotAt: at, opensAt: DevelopingRulesV143.nextOpen(after: at), tags: [["散歩", "朝型"], ["カフェ"], []][i % 3], place: "目黒区", stamp: HomeV134Rules.stamp(at), latent: grid(i))
        }.filter { $0.shotAt < now }
        return DevelopingView(shots: shots, remaining: max(0, 3 - shots.count), nowOverride: now)
    }
}

/// v147 S6/S7:Friend の プロフィールの 確認用(`-debugRoute friendprofile -debugRel friend|none|incoming -debugPins 3`)。ピンは DEBUG だけの 見本
enum FriendProfileDebugV147 {
    @MainActor static func view() -> some View {
        let d = UserDefaults.standard
        // F-E-03:`-debugProfileLoad loading|failed`:手元に ない 人を ひらいた 時(読みこみ中 / 読めなかった)。どちらも 上に「もどる」
        if let mode = d.string(forKey: "debugProfileLoad"), !mode.isEmpty {
            let failed = mode == "failed"
            return AnyView(FriendProfileV147View(personID: "debug-not-loaded", loader: { _ in
                if !failed { try? await Task.sleep(for: .seconds(3600)) }
                return false
            }, deadline: failed ? ProfileLoaderV153.timeout : nil, onClose: {}).environment(SeenPinsV147.shared))
        }
        let rel = d.string(forKey: "debugRel") ?? "friend"
        let n = d.object(forKey: "debugPins") != nil ? d.integer(forKey: "debugPins") : 3
        let r: RelationV147 = rel == "none" ? .none : rel == "incoming" ? .incoming : rel == "requested" ? .requested : .friend
        let pins = (0..<n).map { PinnedPhotoV147(id: "dbg-pin-\($0)", takenAt: Date().addingTimeInterval(-Double($0 + 4) * 86400), waited: 58_800 + Double($0) * 3000, tags: [["放課後", "ケーキ"], ["散歩"], ["夜型", "カフェ"]][$0 % 3]) }
        var yoko = PersonV147(id: "yoko", name: "ようこ", handle: "yoko_0918", avatar: d.bool(forKey: "debugNoPhoto") ? nil : SampleData.photo("f"), tags: ["カフェ", "音楽", "夜型"], relation: r, since: Date().addingTimeInterval(-86400 * 80), pins: r == .friend ? pins : [])
        // v161:カバー(顔の 写らない 見本の 景色)・名前の 絵文字・記録(Friend だけ)。`-debugNoCover 1` で カバーなし
        yoko.cover = d.bool(forKey: "debugNoCover") ? nil : UIImage(named: "SampleScene_c"); yoko.nameEmoji = d.string(forKey: "debugEmoji") ?? "🫧"
        yoko.avatarDate = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 1)); yoko.shots = 31; yoko.kept = 4
        if r != .friend { yoko.mutual = [.init(id: "m1", name: "りこ", avatar: nil), .init(id: "m2", name: "れな", avatar: nil)] }     // F-D-15:友だち前も 共通の 友だちの 顔
        PeopleStoreV147.shared.upsert(yoko)
        // F-D-02:`-debugFriendAction busy|fail|ok`:申請する・承認するを 押した あと(busy = 読みこみ中 ・ fail = 失敗の 1行 ・ ok = 0.8秒で 成功)
        let action = d.string(forKey: "debugFriendAction") ?? ""
        var a = FriendProfileActionsV147()
        let answer: (String) async -> Bool = { _ in try? await Task.sleep(for: .seconds(0.8)); return action == "ok" }
        a.request = answer; a.accept = answer; a.decline = answer
        return AnyView(FriendProfileV147View(personID: "yoko", hasNewStory: rel == "friend", actions: a, debugScrollY: d.object(forKey: "debugScrollY") == nil ? nil : CGFloat(d.double(forKey: "debugScrollY")), onClose: {})
            .environment(SeenPinsV147.shared).environment(\.friendActionDebugV165, action))
    }
}

/// v147 S12:Trip の 中の 確認用(`-debugRoute tripinside -debugDay 2`)。写真は 気配(色)だけの 見本
enum TripInsideDebugV147 {
    @MainActor static func view() -> some View {
        let d = UserDefaults.standard
        let dayNo = d.object(forKey: "debugDay") != nil ? d.integer(forKey: "debugDay") : 2
        let cal = Calendar.current
        let today = Date()
        let names = ["あなた", "ようこ", "れな", "かい"]
        let members = names.enumerated().map { TripRoomV143Data.Member(id: "m\($0.offset)", name: $0.element, avatar: nil, index: $0.offset, profileID: $0.offset == 0 ? "" : "u\($0.offset)", isMe: $0.offset == 0) }
        let counts = [3, 4, 4, 3]
        var photos: [TripRoomV143Data.Photo] = []
        var k = 0
        for (mi, c) in counts.enumerated() { for j in 0..<c {
            let t = cal.date(bySettingHour: 9 + (k % 10), minute: 10 + j * 7, second: 0, of: today) ?? today
            let key = "dbgtrip-\(k)"
            try? LatentStore.save(DevelopingDebugV145.grid(k), id: key)
            photos.append(.init(id: key, captured: t, author: names[mi], authorIndex: mi, place: ["心斎橋", "道頓堀", "新世界"][k % 3], imageData: nil, developed: false, latentKey: key, isMine: mi == 0))
            k += 1
        } }
        let states: [TripV143Rules.DayState] = [.opened, .today, .tomorrow]
        let days = (0..<3).map { i in TripRoomV143Data.Day(number: i + 1, date: cal.date(byAdding: .day, value: i - 1, to: today) ?? today, state: states[i], photos: i == 1 ? photos : []) }
        let nine = cal.date(bySettingHour: 9, minute: 0, second: 0, of: cal.date(byAdding: .day, value: 1, to: today) ?? today) ?? today
        let data = TripRoomV143Data(id: UUID(), name: "大阪", code: "OSA-LDNE", destCode: "OSA", start: days[0].date, end: days[2].date, dayTotal: 3, dayNumber: dayNo, members: members, days: days, unread: 2, nextOpen: nine)
        return TripRoomV143View(data: data)
    }
}
#endif

#if DEBUG
/// DEBUG:予告(`-debugRoute teaser`)
enum TeaserDebugV152 {
    @MainActor static func view() -> some View {
        var rgb: [Float] = []
        for i in 0..<48 { rgb += [0.8 - 0.01 * Float(i % 6), 0.5 + 0.005 * Float(i), 0.35] }
        let shot = DevelopingShot(id: "t", shotAt: Date().addingTimeInterval(-3 * 3600), opensAt: Date().addingTimeInterval(20 * 3600), tags: ["帰り道", "エモい"], place: "目黒区", stamp: "'26 12 01", latent: LatentGrid(rgb: rgb))
        return TeaserScreenV152(shot: shot, handle: "tatsuki", startKind: UserDefaults.standard.string(forKey: "debugTeaserKind") == "guess" ? .guess : .sealed, onClose: {})   // F-C-07:`-debugTeaserKind guess`
    }
}

/// タグ画面の 確認用:タグが 本当に ふえる ように 状態を もつ(前は `.constant` で、追加しても チップが 出なかった)
struct TagDebugHostV153: View {
    @State var tags: [String]
    init(initial: [String]) { _tags = State(initialValue: initial) }
    var body: some View { TagScreenV134(left: 3, tags: $tags, placeProvider: CapturePlaceProvider()) }
}
#endif

#if DEBUG
/// F-D-02:お知らせの 確認用(`-debugRoute inbox`)。友だちの 申請 1つ + Trip の 招待 1つ。
/// `-debugFriendAction busy` = 承認を 押した あとの 読みこみ中 ・ `fail` = 送れなかった 時の 1行
enum InboxDebugV108 {
    @MainActor static func view() -> some View {
        let action = UserDefaults.standard.string(forKey: "debugFriendAction") ?? ""
        let rows = [
            InboxV108View.row(request: FriendRequests.Request(id: "r0", fromUserID: "u0", toUserID: "me", fromName: "りこ", createdAt: Date().addingTimeInterval(-7200), fromUsername: "riko_6982",
                                                              mutual: [.init(uid: "m1", handle: "", name: "ようこ", avatarUrl: nil), .init(uid: "m2", handle: "", name: "れな", avatarUrl: nil)])),   // F-D-15:共通の 友だちの 顔
            InboxV108View.row(card: FriendInviteCard(id: "debug-card", fromName: "ようこ", groupName: "大阪", memberCount: 3, shareURL: URL(string: "https://www.icloud.com/share/0debugInvite"), status: .pending)),
        ]
        return InboxV108View(myName: "you", injectedRows: rows).environment(\.friendActionDebugV165, action)
    }
}

/// 段階9(F-D-10 ・ F-D-11 ・ F-G-05):招待リンクを ひらいた 側の シート(本物の InviteLinkSheetV153 を サーバーに 聞かずに 出す)
enum InviteLinkDebugV170 {
    @MainActor static func view() -> some View {
        let phase: InviteLinkSheetV153.Phase
        switch UserDefaults.standard.string(forKey: "debugInviteLinkPhase") ?? "" {
        case "story": phase = .ready(name: "たつき", handle: "tatsuki_1204", story: true)
        case "own": phase = .own(name: "たつき", handle: "tatsuki_1204")
        case "requested": phase = .requested(name: "たつき")
        case "joined": phase = .joined(name: "たつき")
        case "unusable": phase = .unusable
        case "failed": phase = .failed
        default: phase = .ready(name: "たつき", handle: "tatsuki_1204", story: false)
        }
        return Color.black.ignoresSafeArea()
            .sheet(isPresented: .constant(true)) { InviteLinkSheetV153(code: "debugdebug00", debugPhase: phase) }
    }
}

/// F-D-02:`/u/<ID>` の カードの 確認用(`-debugRoute friendlink`)。さがさずに 見本の 人を 出す(本物の シートと 同じ 高さ 380)。
/// `-debugLinkIncoming YES` = 相手から 申請が 来て いる(承認)・ `-debugFriendAction busy|fail|ok` = 押した あと(読みこみ中 ・ 失敗の 1行 ・ 0.8秒で 成功)
enum FriendLinkDebugV108 {
    @MainActor static func view() -> some View {
        let d = UserDefaults.standard
        let sample = FriendLinkSheetV108.DebugSample(name: "りこ", incoming: d.bool(forKey: "debugLinkIncoming"))
        return Color.black.ignoresSafeArea()
            .sheet(isPresented: .constant(true)) {
                FriendLinkSheetV108(handle: "riko_6982", myName: "you", myUsername: "", debugSample: sample)
            }
    }
}

/// F-B-02:自分の きのうの ビューアの 確認用(`-debugRoute myyesterday`)。見本の 3枚(2枚 のせた ・ 1枚 自分だけ)
enum MyYesterdayDebugV143 {
    @MainActor static func view() -> some View {
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        func at(_ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: yesterday) ?? yesterday }
        let items: [MyYesterdayViewerV143.Item] = [
            .init(id: "dbg-m1", image: SampleData.photo("b"), captured: at(16, 40), tag: "帰り道", place: "目黒区", posted: true),
            .init(id: "dbg-m2", image: SampleData.photo("d"), captured: at(17, 12), tag: "放課後", place: nil, posted: true),
            .init(id: "dbg-m3", image: SampleData.photo("e"), captured: at(18, 5), tag: "夕焼け", place: nil, posted: false),
        ]
        return MyYesterdayViewerV143(user: nil, now: Date(), onClose: {}, debugItems: items)
    }
}
#endif
