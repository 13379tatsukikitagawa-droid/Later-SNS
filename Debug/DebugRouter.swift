#if DEBUG
import SwiftUI
import SwiftData
import UIKit

/// DEBUG だけ:`lattag://debug/<名前>?t=<秒>` で 画面を 直接 出す(シミュレータで スクショを 撮って 見本と 比べる ため)。
/// 例:`xcrun simctl openurl booted "lattag://debug/opening?t=2.0"` / `lattag://debug/hide`
@MainActor
enum DebugRouter {
    private static weak var host: UIViewController?
    /// S117G:`-debugRoute deco` の デコの 見本(この 起動 だけ)
    static var decoSample = false

    /// 処理したら true
    static func handle(_ url: URL) -> Bool {
        guard Brand.isOurScheme(url), url.host == "debug" else { return false }
        let name = url.lastPathComponent
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let t = q.first(where: { $0.name == "t" })?.value.flatMap(Double.init)
        switch name {
        case "hide": hide()
        case "opening": show(OpeningV72View(variant: .full, start: Date(), onFinish: { hide() }).environment(\.scenePhase, .active)); OpeningDebug.frozenT = t   // 窓に じかに 置く ので scenePhase が 来ない(来ないと 時間が 止まった まま)
        case "typespec": showRaw(TypeSpecimenS118())   // S118H:BeReal と 字を くらべる 見本(測る ため)
        case "yesterday": show(YesterdayV64Preview())
        case "deco": decoSample = true; show(YesterdayV64Preview())   // S117G:のこさない(前は 端末に 書きのこし、あとの 起動 ・ UI テストの Home にも デコが 出た)     // 段階109:デコの 見本(`-debugPostSheet deco|decotext|decopen|peek|chip`)
        case "developing": showRaw(DevelopingDebugV145.view())
        case "friendprofile": showRaw(FriendProfileDebugV147.view())
        case "profilebereal": showRaw(ProfileDebugV161.me())
        case "pinpicker": showRaw(PinPickerDebugV147.view())      // ピンを えらぶ 画面(見本の 写真)
        case "tripinside": showRaw(TripInsideDebugV147.view())
        case "tripqr": showRaw(SelfQRChekiV92View(name: "大阪", username: "", link: "https://later-social.later-social.workers.dev/t/abcdEFGH1234", photo: nil, tags: [], trip: .init(dest: "大阪", code: "OSA-LDNE", code3: "OSA", range: "11.25 → 11.27", members: ["あなた", "ようこ", "れな", "かい"].map { .init(name: $0, avatar: nil) }, days: ["1日目 11.25", "2日目 11.26", "3日目 11.27"]), onClose: {}))
        case "friends": showRaw(FriendsV68Preview())
        case "pop": showRaw(PopPreview())
        case "tripchat": showRaw(TripChatV129Preview())      // `-debugTray photos|stickers` ・ `-debugChatEmpty YES` ・ `-debugOffline YES` ・ `-debugChatFocus YES` ・ `-debugChatMany YES`
        case "roomchat": showRaw(GroupChatRoomPreviewS61())  // 段階61:個人の 部屋(Trip で ない 部屋)の チャット
        case "tripsettings": showRaw(TripSettingsPreviewV106())
        case "invitepass":   // 段階58:古い 券(InviteQROverlay)は 消した。今の Trip の QR を 出す
            showRaw(SelfQRChekiV92View(name: "大阪", username: "", link: "https://later-social.later-social.workers.dev/t/abcdEFGH1234", photo: nil, tags: [], trip: .init(dest: "大阪", code: "OSA-LDNE", code3: "OSA", range: "11.25 → 11.27", members: ["あなた", "ようこ", "れな", "かい"].map { .init(name: $0, avatar: nil) }, days: ["1日目 11.25", "2日目 11.26", "3日目 11.27"]), onClose: {}))
        case "tripend": showRaw(TripLeavePreviewV106())
        case "me": showRaw(MEV86Preview())
        case "friendcard": showRaw(ZStack { Color.black.opacity(0.62).ignoresSafeArea();  FriendCardV82Sheet(name: "れな", avatar: SampleData.photo("d"), tag: "雨の日", city: nil, times: ["08:14", "12:40"], mosaics: [SampleData.photo("d"), SampleData.photo("d")]).clipShape(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous)) })   // 段階57:長押しの 早見(まんなか)
        case "dm": showRaw(DirectMessageView(friendID: "x", friendName: "れな", friendAvatar: SampleData.iconSample("f"), friendHandle: "rena_0612",   // 段階61 → 81:見本(送らない)。`-debugChatEmpty YES` = 0件(あいさつ)
                                             injected: UserDefaults.standard.bool(forKey: "debugChatEmpty") ? [] : DirectMessagePreviewS61.messages, debugMe: "me"))
        case "profile": showRaw(ProfileDebugV161.me())   // 段階62:古い プロフィール(ProfileV82View)を 消した。今の プロフィールの 見本
        case "teaser": showRaw(TeaserDebugV152.view())
        case "cksharelab": showRaw(CKShareLabView())
        case "lattaglab": showRaw(LattagLabView())
        case "serverreveal": NotificationCenter.default.post(name: .lattagRevealCheck, object: nil, userInfo: ["force": true])
        case "recap": showRaw(RecapV152View(stats: RecapStatsV152.make(entries: (0..<60).map { i in
            RecapTallyV152.Entry(at: Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 1 + i % 28, hour: [9, 16, 16, 17, 22, 16][i % 6], minute: 12))!.timeIntervalSince1970, tags: [["エモい", "帰り道", "放課後"][i % 3]]) }),
                                            keptImages: ["d", "a", "b"].compactMap { SampleData.photo($0) }, onClose: {}))
        case "boarding": showRaw(BoardingGateV111(tripName: "修学旅行", colorIndex: 1, seatIndex: 1, memberLimit: 8, occupied: 1, myName: "たつき", myAvatar: SampleData.photo("f"), onDone: {}))
        case "notifask": showRaw(NotifAskSheetV111(why: .friend, onOK: {}, onLater: {}).frame(maxHeight: 500).frame(maxHeight: .infinity, alignment: .bottom).background(Color.black))
        case "notifsettings": showRaw(NotifSettingsV111View(onClose: {}))
        case "notifsheet": showRaw(DebugSheetHostS50 { NotifSettingsV111View(onClose: {}).ltSheet() })      // 段階77:設定から 出す 形(中身の 高さの シート)
        case "iconpicker": showRaw(IconPickerV81Sheet(name: "ゆい", current: SampleData.iconSample("f"),     // F-E-02:今日の 分は 鍵(押せない)・ひらいた 写真だけ えらべる
                                                       recent: [(id: "t0", image: nil, label: ProfileRevealRulesV170.developingNote, locked: true), (id: "t1", image: nil, label: ProfileRevealRulesV170.lockedNote, locked: true)]
                                                           + ["d", "a", "b", "c", "e", "f"].enumerated().map { (id: "o\($0.offset)", image: SampleData.iconSample($0.element), label: $0.offset == 0 ? "昨日" : nil, locked: false) },
                                                       onSave: { _ in }, onClose: {}))
        // アイコンを 撮る カメラ(シミュレータには 映像が ない ので 見本の 写真を 出す ・ `-debugCameraStatus denied|failed` = 案内)
        case "iconcamera": showRaw(IconCameraView(debugStill: UserDefaults.standard.string(forKey: "debugCameraStatus") == nil ? SampleData.iconSample("f") : nil, done: { _ in }))
        case "music": showRaw(MusicSheet(current: nil, onDone: { _ in }))
        case "caption98": showRaw(DebugSheetHostS50 { CaptionSheetS98(current: UserDefaults.standard.string(forKey: "debugCaptionText"), onDone: { _ in }) })   // 段階98:ひとことの シート
        case "reveal": showRaw(ReleaseRevealV89View(image: SampleData.photo("d"), ordinal: 1, count: 2, tag: "放課後", time: "17:42", place: "鎌倉市", playsReveal: true, captured: Calendar.current.date(byAdding: .minute, value: -(15 * 60 + 18), to: Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()), onFinish: { _ in }))
        case "reveal1": showRaw(ReleaseRevealV89View(image: SampleData.photo("d"), ordinal: 2, count: 3, tag: "放課後", time: "18:25", place: "鎌倉市", playsReveal: false, captured: Calendar.current.date(byAdding: .minute, value: -(14 * 60 + 34), to: Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()), onFinish: { _ in }))   // 段階96:ひらいた あと(友だち あり)の 下の 段
        case "editsheet96": showRaw(DebugSheetHostS50 {      // 段階96:プロフィールの 編集(カバー ・ タグ ・ 名前の となり)
            ProfileEditSheetV143(name: "ゆい", username: "yui_0612", tags: ["sleepy", "sweettooth", "nightowl"], avatar: SampleData.iconSample("f"),
                                 covers: ["d", "a", "b"].enumerated().compactMap { i, k in SampleData.photo(k).map { CoverChoiceV161(id: "c\(i)", image: $0) } }, coverID: "c0", nameEmoji: "🌙",
                                 onPhoto: {}, onID: {}, onSave: { _, _, _, _, _ in }, onClose: {})
                .presentationDetents([.large]).presentationCornerRadius(LTRadius.sheet).presentationBackground(LTColor.sheet)
        })
        case "revealRub", "revealRubbing":   // S118J:こすって 現像(はじめての 1行 / こすって いる 所。時計を 止めて 撮る)
            showRaw(ReleaseRevealV89View(image: SampleData.photo("d"), ordinal: 1, count: 2, tag: "放課後", time: "17:42", place: "鎌倉市", playsReveal: true, debugRub: name == "revealRub" ? .hint : .rubbing, onFinish: { _ in }))
        case "reveal0": showRaw(ReleaseRevealV89View(image: SampleData.photo("d"), ordinal: 1, count: 2, tag: "放課後", time: "17:42", place: "鎌倉市", playsReveal: false, noFriends: true, onFinish: { _ in }))   // F-B-07:友だち 0人の ひらいた 画面(ひらいた あとの 下の 段)
        case "qr": showRaw(SelfQRChekiV92View(name: "ゆい", username: "yui_0612", link: "https://later-app-f2606.firebaseapp.com/u/yui_0612", photo: SampleData.photo("f"), tags: ["カフェ", "音楽", "夜型"], onClose: {}))
        case "shutter": showRaw(HStack(spacing: 8) { ForEach([0.0, 0.4, 0.75, 1.0], id: \.self) { k in ShutterIconV94(progress: k, holding: k > 0, video: false, recording: false, dead: false, late: false, snapToken: 0).frame(width: 104, height: 104) } }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black))
        case "tripboard": showRaw(TripBoardingView(name: "京都 2泊3日", date: "11/18", key: "meadow95", cover: SampleData.photo("d"), me: "ゆい", people: [TripSeatPerson(id: "1", name: "ゆい", image: SampleData.photo("f"))], onSend: {}, onQR: {}))
        case "tripseats": showRaw(VStack { TripSeatMap(people: DebugTripV98.people, small: true).padding(16) }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: "111113")))
        case "intro": showRaw(IntroStoryView(kind: IntroKind(rawValue: UserDefaults.standard.string(forKey: "debugIntroKind") ?? "") ?? .friends, startAt: UserDefaults.standard.double(forKey: "debugIntroAt"), onClose: { _ in }))
        case "widgetguide": showRaw(WidgetGuideV96Sheet(firstTime: true, onClose: {}))
        case "widgethowto": showRaw(WidgetHowToV104(choice: .lens, sample: WidgetGuideV96.sample(), onBack: {}))
        case "live": showRaw(DebugLiveView())
        case "widgets": showRaw(DebugWidgetsView())
        case "visibility":       // 段階47:鍵 / 公開 の シート(`-debugVisTarget public|private` = 確認まで ひらく ・ `-debugVisibility public` = 今が 公開)
            let target = UserDefaults.standard.string(forKey: "debugVisTarget").flatMap(AccountVisibilityS47.init(rawValue:))
            showRaw(ZStack(alignment: .bottom) {
                Color.black.ignoresSafeArea()
                VisibilitySheetS47(current: MyVisibilityS47.shared.value, send: { v, _ in try? await Task.sleep(for: .seconds(0.6)); return .done(v) }, startTarget: target)
                    .background(LTColor.sheet, in: UnevenRoundedRectangle(topLeadingRadius: LTRadius.sheet, topTrailingRadius: LTRadius.sheet))
            }.ignoresSafeArea(edges: .bottom))
        case "follows":          // 段階47:フォロワー / フォロー中 の 一覧(`-debugFollowMode following`)
            let mode: FollowListS47.Mode = UserDefaults.standard.string(forKey: "debugFollowMode") == "following" ? .following : .followers
            showRaw(FollowListS47(mode: mode, injected: [("c1", "ちか", "chika_02"), ("c2", "みお", "mio.photo"), ("c3", "はると", "haruto_11")].map { .init(uid: $0.0, handle: $0.2, name: $0.1, avatarUrl: nil, followedAt: nil) }))
        // 段階50(審査の 穴):通報(`-debugReportFail YES` = 送れない)・ 問い合わせ(`-debugContactFail YES`)・ 生まれ年 ・ 退会の 確認(`-debugDeleteFail YES`)・ ブロックした人(`-debugBlocked empty|fail`)
        case "report": showRaw(DebugSheetHostS50 { ReportSheet(subject: ReportSubjectS50(ownerID: "u1", ownerName: "れな", shots: ["d", "f", "d"].enumerated().map { .init(id: "s\($0.offset)", image: SampleData.photo($0.element)) }, startShotID: "s1"),
                                                                send: { _, _, _ in try? await Task.sleep(for: .seconds(0.6)); return UserDefaults.standard.bool(forKey: "debugReportFail") ? .failed : .sent }) })
        case "contact": showRaw(DebugSheetHostS50 { ContactSheetS50(onSent: {}, send: { _, _ in try? await Task.sleep(for: .seconds(0.6)); return UserDefaults.standard.bool(forKey: "debugContactFail") ? .failed : .sent }) })
        case "agegate":
            AgeGateS50.clear()
            showRaw(ZStack(alignment: .bottom) {
                Color.black.ignoresSafeArea()
                VisibilitySheetS47(current: .private, send: { v, _ in try? await Task.sleep(for: .seconds(0.6)); return .done(v) }, serverBirthYear: { nil }, startAskingYear: true)
                    .background(LTColor.sheet, in: UnevenRoundedRectangle(topLeadingRadius: LTRadius.sheet, topTrailingRadius: LTRadius.sheet))
            }.ignoresSafeArea(edges: .bottom))
        case "deleteaccount": showRaw(DebugSheetHostS50 {
            AccountDeletionView(groupCount: 1, onDeleted: {}, delete: { _, _ in      // `-debugDeleteRevoke YES` = Apple の 失効で 止まった 時の 文
                try? await Task.sleep(for: .seconds(0.8))
                if UserDefaults.standard.bool(forKey: "debugDeleteRevoke") { throw AccountDeletionFlowS50.Failure.failed(.revoke) }
                throw UserDefaults.standard.bool(forKey: "debugDeleteFail") ? AccountDeletionFlowS50.Failure.failed(.server) : AccountDeletionFlowS50.Failure.cancelled
            }).modelContainer(for: [UserProfile.self], inMemory: true)
        })
        case "blocked":
            let mode = UserDefaults.standard.string(forKey: "debugBlocked") ?? ""
            showRaw(BlockedListS50(onClose: {}, load: {
                try? await Task.sleep(for: .seconds(0.5))
                if mode == "fail" { return nil }
                return mode == "empty" ? [] : [("b1", "ちか", "chika_02"), ("b2", "みお", "mio.photo")].map { BlockedRowS50(id: $0.0, name: $0.1, handle: $0.2) }
            }, unblock: { _ in try? await Task.sleep(for: .seconds(0.5)); return mode != "unblockfail" }, usesServer: true).modelContainer(for: [BlockedUser.self], inMemory: true))
        case "settings143": showRaw(SettingsV143Sheet(name: "ゆい", username: "yui_0612", avatar: SampleData.photo("f"), blockedCount: 0, groupCount: 1))   // F-Z-03:今の 設定(版の 表示の 字)
        case "tripnew143": showRaw(TripNewV143View(friends: [("a", "れな"), ("b", "あや"), ("c", "そら")].map { GroupCreateFriend(id: $0.0, name: $0.1, avatarData: nil, seed: UUID()) }, myAvatar: SampleData.photo("f"), onClose: {})
            .modelContainer(for: [UserProfile.self, LaterGroup.self, BlockedUser.self], inMemory: true))   // F-Z-03:今の Trip を つくる
        // 段階80:「だれと行く?」の 段(サーバーの 友だち n人 ・ n=0 は 0人の 文)。例 `lattag://debug/tripnewwho?n=4`
        case "tripnewwho":
            let n = q.first(where: { $0.name == "n" })?.value.flatMap(Int.init) ?? 4
            let roster = TripNewWhoDebugS80.roster(n)
            showRaw(TripNewV143View(friends: [], myAvatar: SampleData.photo("f"), onClose: {}, rosterOverride: roster, avatarOverride: TripNewWhoDebugS80.avatar,
                                    startStep: 2, startName: String(localized: "大阪"))
                .modelContainer(for: [UserProfile.self, LaterGroup.self, BlockedUser.self], inMemory: true))
        case "capture": showRaw(CaptureDebugV134())
        case "tripcamera": showRaw(TripCameraDebugS63View())   // 段階63:Trip の カメラ(`-debugTripPage album` = アルバムの ページ)
        case "videoshot": showRaw(VideoShotDebugV40())        // 段階40:動画の 部品(`-debugVideoStory YES` = ストーリー)
        // F-C-04:撮った 直後に ひらく 1枚を 待つ 幕(撮った チェキの ぼかし + 届けています)
        case "revealwait": showRaw(ZStack { Color.black.ignoresSafeArea(); RevealWaitCurtainV14(blur: SampleData.photo("d").map { V64Images.blurred(key: "debug-revealwait", source: $0, radius: 10) }) })
        case "onbgo": showRaw(ZStack(alignment: .top) { Color.black.ignoresSafeArea(); OBShutterGoS114(onFinish: {}).padding(.top, 56); OBProgressV134(filled: OBProgressRulesS59.total, onBack: {}).padding(.top, 4) }.preferredColorScheme(.dark))   // S114:# の シャッターを ながおし
        case "friendnotice165": showRaw(FriendNoticeDebugV165())
        case "invitelink170": showRaw(InviteLinkDebugV170.view())   // 段階9:招待リンクを ひらいた 側(`-debugInviteLinkPhase direct|story|own|requested|joined|unusable|failed`)
        case "chats": showRaw(ChatListDebugS87.view())              // 段階87:チャットの 一覧(`-debugChatsEmpty YES` = 0人)
        case "rollreveal", "rollsealed", "rollsheet", "rollcomplete", "memoriesrolls": DebugRollsS118.route(name)   // S118K:フィルム1本(ひらく 演出 ・ まだの コマ ・ 見る ・ 9:00 まえの 本 ・ Memories の 列)
        case "memories": showPresented(MemoriesDebugS87.view())         // 段階87:Memories(S104:最近の プリント ・ 小さな チェキの カレンダー)`-debugMemoriesScroll YES` = 今月まで 下げる
        case "memoriesday": showRaw(MemoriesDebugS87.viewer())      // S104:日の ビューア(見本の 3枚)`-debugMemoriesZoom YES` = 大きく した 所
        case "inbox": showRaw(InboxDebugV108.view())               // F-D-02:お知らせ(申請の 承認 ・ Trip の 招待)`-debugFriendAction busy|fail`
        case "lockeds118": showRaw(LockedGalleryDebugS118())          // S118P:まだ 見られない 写真(BeReal の ぼかし)と 投稿の 形(`-debugLockedFocus friend|own|post|story|tiles`)
        case "myyesterday": showRaw(MyYesterdayDebugV143.view())   // F-B-02:自分の きのうの ビューア(見本の 3枚)
        case "friendlink": showRaw(FriendLinkDebugV108.view())     // F-D-02 ・ S118I:/u/<ID> の 人の ページ(`-debugLinkRelation none|incoming|requested|friend|me|missing|failed|loading` ・ `-debugFriendAction busy|fail|ok`)
        case "sharecardv164": showRaw(ShareCardDebugV164())
        case "sharecardnophoto": showRaw(ShareCardScreenV134(image: nil, captured: Date().addingTimeInterval(-86400), tag: nil, onClose: {}))   // 段階59 レビュー:写真が ない 時
        case "sharecard": showRaw(ShareCardScreenV134(image: SampleData.photo("d"), captured: Calendar.current.date(bySettingHour: 17, minute: 12, second: 0, of: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()) ?? Date(), tag: "帰り道", onClose: {}))
        // S117F:シェアカード 3つを 並べて(下の 行の Lattag First Take.)・ 撮った あとの ミルク色の 紙(写真 / 動画)
        case "sharecardall": showRaw(HStack(spacing: 8) { ForEach(ShareCardKind.allCases) { k in ShareCardArt(kind: k, image: SampleData.photo("d"), captured: Date().addingTimeInterval(-15 * 3600), tag: "帰り道").frame(width: 270, height: 480).scaleEffect(0.46).frame(width: 124, height: 221) } }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black))
        case "milkprint": showRaw(HStack(spacing: 18) { MilkCheki().frame(width: 200, height: 250); MilkCheki(isVideo: true, duration: 8).frame(width: 120, height: 150) }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black))
        // 段階60:トークンに そろえた 3つの 画面の 見本(解禁の 選ぶ 画面 ・ 招待に 入る 画面)
        case "unlockpost", "unlockdev":
            showRaw(UnlockPostView(image: SampleData.photo("d"), capturedAt: Calendar.current.date(bySettingHour: 17, minute: 42, second: 0, of: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()) ?? Date(),
                                   groups: [], totalCount: 3, tag: "夕焼け", playsUnlock: name == "unlockdev", haptics: ExposureHaptics(),
                                   onDecide: { _ in }, onFinished: { _ in }, frozenProgress: name == "unlockdev" ? 0.55 : nil))
        case "joinerror": showRaw(ZStack { LTColor.bg.ignoresSafeArea(); JoinErrorView(failure: .network, prepared: nil, onHome: {}, onPassphrase: {}, onOpenGroup: {}, onRetry: {}) })
        case "passphrase": showRaw(ZStack { LTColor.bg.ignoresSafeArea(); PassphraseEntryView(haptics: ExposureHaptics(), onLink: { _ in }) })
        case "invitepaste": showRaw(VStack { Spacer(); InvitePasteSheet(onLink: { _ in }, onDismiss: {}).background(LTColor.sheet, in: UnevenRoundedRectangle(topLeadingRadius: LTRadius.sheet, topTrailingRadius: LTRadius.sheet)) }
            .background(LTColor.bg).ignoresSafeArea(edges: .bottom).modelContainer(for: [UserProfile.self], inMemory: true))
        case let n where DebugRoutesS118M.names.contains(n): showRaw(DebugRoutesS118M.view(n))   // S118M:First Take(暗い ファインダー ・ 気配なしの プリント ・ 9:00 の 現像)
        case let n where DebugRoutesS107.names.contains(n): showRaw(DebugRoutesS107.view(n))   // S107:場所の シート ・ QR を 読む ・ 案内
        case let n where DebugRoutesS118L.names.contains(n): showRaw(DebugRoutesS118L.view(n))   // S118L:お題 ・ Sync
        case "tag": showRaw(TagDebugHostV153(initial: UserDefaults.standard.string(forKey: "debugTagList").map { $0.split(separator: ",").map(String.init) } ?? (UserDefaults.standard.bool(forKey: "debugTags") ? ["エモい", "天気よすぎ"] : [])).background(Color.black).preferredColorScheme(.dark))   // S119S:`-debugTagList 放課後,部活` = 見本の タグ
        default: return false
        }
        return true
    }

    /// 起動引数:`simctl launch booted <BID> -debugRoute opening -debugT 2.0`(確認ダイアログが 出る URL の かわり)
    static func runLaunchRoute() {
        DebugSeed.runIfRequested()
        TripCameraDebugS63.seedRealIfRequested()       // 段階63:UI テスト(`-debugSeedTrip live`)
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
        let vc = DebugHostVC(rootView: view.modifier(LTTypeScaleSync()).dynamicTypeSize(...LTTypeScale.maxSize).environment(\.scenePhase, .active))   // 段階22:窓に じかに 置くと scenePhase が 来ない(くり返しの 部品が 止まった ままに ならない ように)
        vc.view.frame = window.bounds
        vc.view.backgroundColor = .clear
        vc.overrideUserInterfaceStyle = .dark
        // S117G:下の Home(ベルの「通知」・ 0人の 行 など)を 読み上げ / UI テストの 木から 外す(本物の 画面は 上に ひらくので 下は 読まれない)
        vc.view.accessibilityViewIsModal = true
        window.addSubview(vc.view)
        host = vc
        // 親 VC に つなぐ(SwiftUI の 環境が 動くように)
        window.rootViewController?.addChild(vc)
        vc.didMove(toParent: window.rootViewController)
    }

    /// S116A:中で fullScreenCover を ひらく 見本 用(窓に じかに 置くと、ひらいた 画面が 読み上げ / UI テストの 木に 出ない)。いちばん 上の 画面から ふつうに 出す
    static func showPresented<V: View>(_ view: V) {
        hide()
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow),
              var top = window.rootViewController else { return }
        while let p = top.presentedViewController { top = p }
        let vc = DebugHostVC(rootView: view.modifier(LTTypeScaleSync()).dynamicTypeSize(...LTTypeScale.maxSize).environment(\.scenePhase, .active))
        vc.modalPresentationStyle = .fullScreen
        vc.overrideUserInterfaceStyle = .dark
        top.present(vc, animated: false)
        host = vc
    }

    static func hide() {
        OpeningDebug.frozenT = nil
        if let h = host, h.presentingViewController != nil, h.parent == nil { h.dismiss(animated: false); host = nil; return }   // S116A:showPresented の 分
        host?.willMove(toParent: nil)
        host?.view.removeFromSuperview()
        host?.removeFromParent()
        host = nil
    }
}

/// 段階48:見本どりの 窓。下に 置いた 画面(ログイン前の オンボーディング など)が ステータスバーを 隠すと、
/// ホームボタンの 端末(SE)では 窓の 上の セーフエリアが 0 に なり、上の バーが 時計の 所まで 上がる(本物の 起動では 20pt ある)。
/// 本物と 同じ 位置で 撮れる ように、足りない 分だけ 上に 足す(窓の 値を 見るので 何度 よばれても 2重に ならない)
final class DebugHostVC<Content: View>: UIHostingController<Content> {
    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        syncStatusBarInset()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        syncStatusBarInset()
    }

    private func syncStatusBarInset() {
        guard let w = view.window else { return }
        let top = DebugDeviceChrome.extraTop(windowTop: w.safeAreaInsets.top, windowBottom: w.safeAreaInsets.bottom)
        if additionalSafeAreaInsets.top != top { additionalSafeAreaInsets.top = top }
    }
}

/// 段階48:見本どりの 端末の 形(ホームボタンの 端末 = 下の セーフエリアが 0 ・ ステータスバー 20pt)
enum DebugDeviceChrome {
    static let homeButtonStatusBar: CGFloat = 20
    static func isHomeButton(_ window: UIWindow) -> Bool { window.safeAreaInsets.bottom == 0 }
    /// 見本どりの 窓に 足す 上の 余白:ホームボタンの 端末で ステータスバーが 隠れて いる 時 だけ、20pt に なるまで
    static func extraTop(windowTop: CGFloat, windowBottom: CGFloat) -> CGFloat {
        windowBottom == 0 ? max(0, homeButtonStatusBar - windowTop) : 0
    }
    @MainActor static var keyWindowIsHomeButton: Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow).map(isHomeButton) ?? false
    }
}

/// オープニングの 時間を 止めて 撮る ための 値
enum OpeningDebug {
    nonisolated(unsafe) static var frozenT: Double?
}

extension SampleData {
    /// DEBUG(シミュレータ)だけ:モックから 取り出した 見本写真(`/tmp/lattag_ph/<a-f>.jpg`)。無ければ nil
    static func photo(_ key: String) -> UIImage? { UIImage(contentsOfFile: "/tmp/lattag_ph/\(key).jpg") }
    /// アイコンの 見本:/tmp の 写真が 無い 時は アプリに 入って いる 見本の 景色(SampleScene_<a-f>)
    static func iconSample(_ key: String) -> UIImage? { photo(key) ?? UIImage(named: "SampleScene_\(key)") }

    static func faces(count: Int) -> [HomeV64Face] {
        let colors = [Color(hex: "EE5E9C"), Color(hex: "9ED8FF"), LattagPalette.lime]
        return (0..<min(3, count)).map { HomeV64Face(id: "f\($0)", initial: ["あ", "ケ", "ゆ"][$0], color: colors[$0], image: photo(["d", "c", "b"][$0])) }
    }

    /// 段階86:まだ ひらいて いない 人の 見本(写真は ぼかしの 絵 だけ ・ nil = 色の グラデーション)。時刻は きのうの hour 時
    static func lockedSample(id: String, name: String, avatar: UIImage?, shots: [(String, UIImage?, Int, [String], MusicPick?, String?)]) -> YesterdayV64Input.Post {
        var post = YesterdayV64Input.Post(id: id, name: name, avatar: avatar, photos: [], caption: nil, published: false, friendID: id)
        let yday = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        post.locked = shots.map { s in
            let small = s.1.map { img in UIGraphicsImageRenderer(size: CGSize(width: 24, height: 32)).image { _ in img.draw(in: CGRect(x: 0, y: 0, width: 24, height: 32)) } }   // 本番と 同じ 24×32
            var p = YesterdayV64Input.Photo(id: "\(id)-\(s.0)", image: small, time: "", tag: s.3.first, music: s.4,
                                           captured: Calendar.current.date(bySettingHour: s.2, minute: 5, second: 0, of: yday), opened: false, place: s.5)
            p.tags = s.3
            return p
        }
        return post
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

    /// きのうの 画面の 見本の 中身(`yesterday` の 地)
    static func makeInput() -> YesterdayV64Input {
        let d = UserDefaults.standard
        var y = YesterdayV64Input()
        let ph = { (k: String) in SampleData.photo(k) }
        y.shotsUsed = d.object(forKey: "debugShots") == nil ? 2 : d.integer(forKey: "debugShots")
        y.startTab = d.integer(forKey: "debugTab")
        y.startViewing = d.string(forKey: "debugViewing")
        y.requestCount = d.integer(forKey: "debugRequests")
        y.inboxCount = d.integer(forKey: "debugInbox")      // S116B:`-debugInbox N` = お知らせの 数(0人 Home の「届いたリクエスト」の 行 ・ ベルの 数)
        y.avatar = ph("f"); y.avatarName = "you"
        y.openNotices = d.bool(forKey: "debugNotices")
        y.openMine = d.bool(forKey: "debugMine")
        if d.object(forKey: "debugScrollY") != nil { y.debugScrollY = CGFloat(d.double(forKey: "debugScrollY")) }
        y.mineIndex = d.object(forKey: "debugMineIndex") == nil ? 1 : d.integer(forKey: "debugMineIndex")
        y.now = Calendar.current.date(bySettingHour: 12, minute: 3, second: 0, of: Date()) ?? Date()
        y.mine = [.init(id: "m1", image: ph("b"), time: "09:12", tag: "帰り道"), .init(id: "m2", image: ph("d"), time: "13:40", tag: "放課後"), .init(id: "m3", image: ph("e"), time: "18:05", tag: "夕焼け")]
        let rx: [UIImage?] = [ph("d"), ph("a"), ph("f")]
        y.posts = [
            .init(id: "rena", name: "れな", avatar: ph("d"), place: "鎌倉市", when: "昨日 17:00", photos: [.init(id: "r1", image: ph("a"), time: "17:00", tag: "夕焼け"), .init(id: "r2", image: ph("b"), time: "13:10", tag: "おやつ"), .init(id: "r3", image: ph("c"), time: "09:30", tag: "電車")], caption: nil, reactors: rx, friendID: "rena"),
            .init(id: "aya", name: "あや", avatar: ph("a"), place: "横浜市", when: "昨日 18:05", photos: [.init(id: "a1", image: ph("e"), time: "18:05", tag: "おやつ"), .init(id: "a2", image: ph("f"), time: "12:40", tag: "教室"), .init(id: "a3", image: ph("a"), time: "17:30", tag: "夕焼け")], caption: "この自販機好き", reactors: [ph("d"), ph("a"), ph("e")], friendID: "aya"),
            SampleData.lockedSample(id: "hina", name: "ひなた", avatar: ph("b"), shots: [("h1", ph("f") ?? SampleData.blurryPhoto(seed: 1), 21, ["夜のさんぽ", "月"], MusicPick(title: "Lemon", artist: "米津玄師", artworkURL: nil, link: nil, service: .apple, songID: nil), "目黒区"),
                                                                     ("h2", ph("c") ?? SampleData.blurryPhoto(seed: 0), 13, ["おやつ"], nil, nil)]),
            .init(id: "sora", name: "そら", avatar: ph("c"), place: "藤沢市", when: "昨日 09:12", photos: [.init(id: "s1", image: ph("c"), time: "09:12", tag: "電車"), .init(id: "s2", image: ph("d"), time: "16:00", tag: "帰り道")], caption: nil, reactors: [ph("a")], friendID: "sora"),
            SampleData.lockedSample(id: "yui", name: "ゆい", avatar: ph("e"), shots: [("y1", nil, 18, ["帰り道"], MusicPick(title: "夜に駆ける", artist: "YOASOBI", artworkURL: nil, link: nil, service: .apple, songID: nil), "渋谷区")]),
        ]
        // 段階98:1枚ごとの ひとこと(サーバーの caption ・ のせた 1枚 と まだの 1枚)
        y.posts = y.posts.map { p in
            var p = p
            if p.id == "rena", !p.photos.isEmpty { p.photos[0].caption = "夕焼けがきれいだった。また行きたい" }
            if p.id == "hina", !p.locked.isEmpty { p.locked[0].caption = "ねむれないので夜のさんぽ" }
            return p
        }
        // 段階56:ストーリーの 読みこみの 確認(`-debugStoryPhotos keyOnly` = キー だけで 絵が 来ない ・ `none` = 絵も キーも ない)
        switch d.string(forKey: "debugStoryPhotos") ?? "" {
        case "keyOnly": y.posts = y.posts.map { var p = $0; p.photos = p.photos.map { var x = $0; x.image = nil; x.imageKey = "p-dbg-missing-\(x.id)"; return x }; return p }
        case "none": y.posts = y.posts.map { var p = $0; p.photos = p.photos.map { var x = $0; x.image = nil; x.imageKey = nil; return x }; return p }
        default: break
        }
        y.cells = [.init(id: "a1", photo: ph("a"), name: "あや", time: "17:05", tag: "夕焼け"), .init(id: "m", photo: ph("a"), name: "鎌倉市", time: nil, tag: "夕焼け")]
        y.notices = [
            .init(id: "n1", name: "あや", avatar: ph("a"), text: "あなたの#夕焼けにリアクション", time: "2分", isNew: true),
            .init(id: "n2", name: "れな", avatar: ph("c"), text: "コメント「この空好き」", time: "14分", isNew: true),
            .init(id: "n3", name: "ひなた", avatar: ph("b"), text: "Friend申請が届きました", time: "1時間", isNew: true, approveID: "r1"),
            .init(id: "n4", kind: .lattag, name: "Lattag", avatar: nil, text: "昨日の3枚が開きました", time: "9:00"),
            .init(id: "n6", name: "そら", avatar: ph("d"), text: "あなたの#帰り道にリアクション", time: "昨日"),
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
            y.trips = [item("大阪", -1, 1, 0, cover: "e", shots: 14), item("部活の合宿", 4, 6, 2, cover: "c", members: 5), item("沖縄", 13, 16, 1, cover: "d"),
                       item("京都", -28, -26, 3, cover: "a", photos: 41), item("伊豆", -50, -48, 1, cover: "b", photos: 18)]
        }
        // v134:撮った 時刻(きのう)と ひらいた 状態
        let cal0 = Calendar.current
        func yd(_ h: Int, _ m: Int) -> Date { cal0.date(bySettingHour: h, minute: m, second: 0, of: cal0.date(byAdding: .day, value: -1, to: y.now) ?? y.now) ?? y.now }
        let hrs = [(9, 12), (13, 40), (18, 5)]
        for i in y.mine.indices { y.mine[i].captured = yd(hrs[i % 3].0, hrs[i % 3].1); y.mine[i].opened = i < (d.object(forKey: "debugOpened") == nil ? y.shotsUsed : d.integer(forKey: "debugOpened"))      // S106:ない 時は 今日 撮った 枚数だけ
            if !y.mine[i].opened, let img = y.mine[i].image { y.mine[i].lockedPlate = LockedVeilV97.plate(key: "dbg-mine-\(y.mine[i].id)", img) } }
        for pi in y.posts.indices { for k in y.posts[pi].photos.indices { y.posts[pi].photos[k].captured = yd(16 + k, 42 - k * 7) } }
        // 段階91:右下の 列 ・ レコードの 見本(サーバーに 送らない)。れなの 1枚目 = 曲 + コメント 3 ・ あやの 1枚目 = 動画
        PostSocialStoreV91.shared.sample = true
        if let ri = y.posts.firstIndex(where: { $0.id == "rena" }), !y.posts[ri].photos.isEmpty {
            y.posts[ri].photos[0].music = MusicPick(title: "夜に駆ける", artist: "YOASOBI", artworkURL: nil, link: nil, service: .apple, songID: nil)
            y.posts[ri].photos[0].commentCount = 3
            // 段階109:`-debugDecos YES`(か `-debugRoute deco`):れなの 1枚目に 友だちの デコ。タグ ・ ひとことも(長押しの のぞき見)
            if d.bool(forKey: "debugDecos") || DebugRouter.decoSample {
                y.posts[ri].photos[0].decos = PostDecoStoreS109.sample(y.posts[ri].photos[0].id)
                y.posts[ri].photos[0].tags = ["夕焼け", "海", "放課後"]
                y.posts[ri].photos[0].tag = "夕焼け"
                y.posts[ri].photos[0].place = "鎌倉市"
                y.posts[ri].photos[0].caption = "江ノ電降りてすぐの海"
            }
        }
        if let ai = y.posts.firstIndex(where: { $0.id == "aya" }), !y.posts[ai].photos.isEmpty {
            y.posts[ai].photos[0].video = ShotVideoSource(id: "dbg-video-aya", durationMs: 3200, origin: .fetch({ await VideoShotDebugV40.makeSample()?.url }))
        }
        y.shotTimes = (0..<min(3, y.shotsUsed)).map { _ in y.now.addingTimeInterval(-3600) }
        y.requestItems = [.init(id: "r1", name: "りこ", sub: "@riko_6982 · 共通の友達 ようこ"), .init(id: "r2", name: "さき", sub: "@saki_6611 · 同じTrip")].prefix(d.integer(forKey: "debugRequests")).map { $0 }
        y.tripBadge = 1
        // 段階47:`-debugFollowed YES`:友だちの 下の フォロー中(公開垢の 写真 ・ 動画も)
        if d.bool(forKey: "debugFollowed") {
            var aoi = YesterdayV64Input.Post(id: "f-aoi", name: "あおい", avatar: ph("f"), place: "", when: "昨日", photos: [.init(id: "fa1", image: ph("c") ?? SampleData.blurryPhoto(seed: 1), time: "", tag: "海"), .init(id: "fa2", image: ph("e") ?? SampleData.blurryPhoto(seed: 0), time: "", tag: "夕焼け")], caption: nil, reactors: [], published: true, friendID: "aoi")
            aoi.followed = true
            for k in aoi.photos.indices { aoi.photos[k].captured = yd(15 + k, 20) }
            y.followed = [aoi]
        }
        if d.object(forKey: "debugHour") != nil { y.now = cal0.date(bySettingHour: d.integer(forKey: "debugHour"), minute: 30, second: 0, of: y.now) ?? y.now }
        // 段階95:`-debugTeaser YES`:自分の 予告(丸の 先頭)と ようこの 予告(予告 だけの 丸)。`-debugSheet story` = 自分 ・ `storyt` = ようこ
        if d.bool(forKey: "debugTeaser") {
            let shotAt = cal0.date(bySettingHour: 9, minute: 38, second: 0, of: y.now) ?? y.now
            let opens = DevelopingRulesV143.nextOpen(after: Date())
            try? LatentStore.save(DevelopingDebugV145.grid(2), id: "dbg-teaser-me")
            TeaserPostStoreV175.shared.set(MyTeaserV175(clientShotID: "ls-dbg-teaser", latentKey: "dbg-teaser-me", kind: 0, shotAt: shotAt, opensAt: opens,
                                                        tags: ["散歩", "朝型"], place: "武蔵野市", postedAt: Date()))
            let small = ph("e")          // 表示の 時に PostV134.lockedImage で 1回 だけ 強く ぼかす(本番は 32px の ぼかし)
            y.teasers = [TeaserV175(id: "dbg-yoko", ownerID: "yoko", name: "ようこ", avatar: ph("a"), kind: .guess, takenAt: cal0.date(bySettingHour: 11, minute: 20, second: 0, of: y.now) ?? y.now,
                                    opensAt: opens, tags: ["カフェ"], place: "吉祥寺", plate: small)]
        } else if d.object(forKey: "debugTeaser") != nil { TeaserPostStoreV175.shared.set(nil) }
        DebugRoutesS118L.decorate(&y)          // S118L:`-debugPromptSync YES` = Sync ・ お題 の 見本
        return y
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
        let msgs = [m("s", "rena", t(0, 8, 1), .system, text: "れなが乗りました"), m("1", "rena", t(0, 8, 2), text: "のった〜!"), m("2", "aya", t(0, 8, 3), .sticker, sticker: "star-sun"),
                    m("3", "me", t(0, 8, 10), text: "明日9:00に開くの楽しみ"), m("4", "aya", t(1, 10, 24), .photo, photo: "ph1"), m("5", "rena", t(1, 10, 31), text: "あとそらだけ。"),
                    m("6", "rena", t(1, 10, 32), text: "さむい"), m("7", "me", t(1, 13, 4), text: "待って今京都タワー"), m("7b", "me", t(1, 13, 4), text: "一緒に撮ろ"), m("8", "sora", t(1, 13, 6), text: "えらい")]
        let d = UserDefaults.standard
        let reactions = [ChatSticker(id: "r1", groupID: gid, messageID: "4", senderId: "rena", stickerId: "heart-pink"), ChatSticker(id: "r2", groupID: gid, messageID: "4", senderId: "sora", stickerId: "heart-pink"),
                         ChatSticker(id: "r3", groupID: gid, messageID: "7b", senderId: "aya", stickerId: "star-sun")]
        container.mainContext.insert(g)     // 写真(group.photos)を 引ける ように
        // `-debugChatMany YES` = 1日目に 16件 たして 一覧を スクロール できる 長さに(吹き出しの 上から スクロールが 始まるかの UI テスト)
        let filler = (0..<16).map { i in m("f\(i)", i % 2 == 0 ? "rena" : "me", t(0, 9, i), text: "メッセージ\(i + 1)") }
        let all = d.bool(forKey: "debugChatMany") ? Array(msgs.prefix(4)) + filler + Array(msgs.dropFirst(4)) : msgs
        let shown = d.bool(forKey: "debugChatEmpty") ? [] : (d.bool(forKey: "debugChatShort") ? Array(msgs.dropFirst(4)) : all)   // `-debugChatShort YES` = 2日目 だけ(「Day 2」の 区切りが 見える)
        return TripChatV129View(group: g, onClose: {}, readers: { $0.senderId == "me" ? ["rena", "aya", "sora"] : [] }, debugMessages: shown, debugMe: "me",
                                debugTray: d.string(forKey: "debugTray"), debugReactions: reactions, debugOffline: d.bool(forKey: "debugOffline"), debugFocus: d.bool(forKey: "debugChatFocus") ? "4" : nil)
            .modelContainer(container)
    }
}

/// DEBUG:段階61 個人の 部屋(Trip で ない 部屋)。見本の 3人 + メッセージ + リアクション
struct GroupChatRoomPreviewS61: View {
    @State private var container: ModelContainer = {
        let schema = Schema([LaterPhoto.self, LaterGroup.self, UserProfile.self, PhotoVote.self, BlockedUser.self, ExposureDay.self])
        return try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }()
    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func t(_ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: today) ?? today }
        let g = LaterGroup(name: "放課後クラブ")
        for (rn, n) in [("me", "ゆい"), ("rena", "れな"), ("sora", "そら")] { let u = UserProfile(name: n, username: rn); u.cloudKitUserRecordName = rn; g.members.append(u) }
        let gid = g.id
        func m(_ id: String, _ who: String, _ at: Date, _ kind: ChatMessage.Kind = .text, text: String = "", sticker: String? = nil) -> ChatMessage {
            ChatMessage(id: id, groupID: gid, senderId: who, kind: kind, text: text, stickerId: sticker, sentAt: at, expiresAt: at.addingTimeInterval(86400 * 7))
        }
        let msgs = [m("1", "rena", t(8, 2), text: "昨日の夕焼け、やばかった"), m("2", "rena", t(8, 3), text: "あとそらだけ"), m("3", "sora", t(8, 40), text: "今撮る!"),
                    m("4", "sora", t(8, 41), .sticker, sticker: "spark-sky"), m("5", "me", t(9, 5), text: "開いた!"), m("6", "me", t(9, 5), text: "みんなの見た"), m("7", "rena", t(9, 7), text: "😂")]
        let reactions = [ChatSticker(id: "r1", groupID: gid, messageID: "1", senderId: "sora", stickerId: "heart-pink"), ChatSticker(id: "r2", groupID: gid, messageID: "6", senderId: "rena", stickerId: "flower-lime")]
        container.mainContext.insert(g)
        return GroupChatRoomView(group: g, onClose: {}, onOpenGroupSheet: {}, debugMessages: msgs, debugMe: "me", debugReactions: reactions)
            .modelContainer(container)
    }
}

/// DEBUG:段階61 1対1(入口は 閉じた まま)の 見本
enum DirectMessagePreviewS61 {
    static var messages: [DirectMessages.Message] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func t(_ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: today) ?? today }
        return [.init(id: "1", senderID: "x", text: "昨日の写真みた?", createdAt: t(9, 2)), .init(id: "2", senderID: "x", text: "私の帰り道", createdAt: t(9, 3)),
                .init(id: "3", senderID: "me", text: "見た!空きれいすぎ", createdAt: t(9, 30)), .init(id: "4", senderID: "me", text: "明日一緒に撮ろ", createdAt: t(9, 31))]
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
            let fg: Color = UserDefaults.standard.bool(forKey: "debugChromeLight") ? .white : ink
            if DebugDeviceChrome.keyWindowIsHomeButton {
                // 段階48:ホームボタンの 端末(SE)は アイランドも 丸い かども ない。20pt の ステータスバー(まんなかに 時計)だけ。
                // アイランドを 描くと 上の バーの「Lattag」が かくれる(本物には ない)
                ZStack {
                    Text(clock).font(Typo.ui(700, 12)).foregroundStyle(fg)
                    HStack {
                        Image(systemName: "cellularbars").font(.system(size: 11, weight: .bold)).foregroundStyle(fg)
                        Spacer()
                        RoundedRectangle(cornerRadius: 3).stroke(fg, lineWidth: 1).frame(width: 22, height: 10).opacity(0.9)
                    }
                    .padding(.horizontal, 6)
                }
                .frame(width: g.size.width, height: DebugDeviceChrome.homeButtonStatusBar)
                .accessibilityElement(children: .ignore).accessibilityIdentifier("debug.statusBar")
            } else {
            ZStack(alignment: .topLeading) {
                // 見本の ステータスバーの 帯(UI テストが 下端を 見る)
                Color.clear.frame(width: g.size.width, height: 47)
                    .accessibilityElement().accessibilityIdentifier("debug.statusBar")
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
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }
}

/// DEBUG:Friends 画面(`-debugRoute friends -debugFriends 3 -debugRequests 1`)。段階81:`-debugDM YES` = 見本の 友だちを 相互に して 1対1 の 吹き出し(1人目は まだ 読んで いない 点)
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
        let dm = d.bool(forKey: "debugDM")
        if dm { DirectMessageInbox.shared.apply([.init(uid: "fr0", lastAt: "2999-01-01T00:00:00.000Z")]) }
        return FriendsV68View(myName: "you", friends: friends, groups: [], onClose: {}, injectedRequests: reqs, debugMutualIDs: dm ? Set(friends.map(\.id)) : nil)
    }
    var body: some View { screen }
}

#endif


#if DEBUG
enum DebugTripV98 {
    static var people: [TripSeatPerson] { [("ゆい", "f"), ("れな", "d"), ("そら", "f"), ("みお", "d")].enumerated().map { TripSeatPerson(id: "\($0.offset)", name: $0.element.0, image: SampleData.photo($0.element.1)) } }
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
    var body: some View { GroupLeaveOverlay(snapshot: snap, haptics: ExposureHaptics(), onCancel: {}, onCommit: {}, isEndingTrip: true) }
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
        data.shots = 38; data.waitedHours = 412; data.waitedMonth = 12; data.todayIndex = 2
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
                               friendsDot: d.integer(forKey: "debugRequests") > 0,      // 右上の［友だち］の 赤い 点(`-debugRequests 1`)
                               debugScrollY: d.object(forKey: "debugScrollY") == nil ? nil : CGFloat(d.double(forKey: "debugScrollY")))
    }
}

/// DEBUG:撮影画面の 見た目(`-debugRoute capture`)。カメラ映像は シミュレータには ない。
/// F-C-01:`-debugCameraStatus denied|failed` で 許可なし / 起動できない 時の 案内
/// 段階43:`-debugCaptureMode video|recording` で 動画の 待ち / 録画中(3.4秒で 止めた 見た目)
struct CaptureDebugV134: View {
    @StateObject private var camera = CaptureCameraModel()
    @State private var mode: CaptureMode = UserDefaults.standard.string(forKey: "debugCaptureMode") == "video" ? .video : .photo
    var body: some View {
        // 段階56:CaptureFlow と 同じ 測りかた(GeometryReader は 安全域を 守る ・ 撮影画面が 自分で 全面に ひろがる)。
        // 前は GeometryReader に .ignoresSafeArea() を かけて いて 安全域が 0 → ファインダーが Dynamic Island の 下に 入って いた
        GeometryReader { g in
            CaptureScreenV21(camera: camera, layout: CaptureLayout.fullScreen(size: g.size, insets: g.safeAreaInsets),
                             tags: ["エモい", "天気よすぎ"], place: "目黒区", left: 2, mode: $mode, onBack: {}, onEditTags: {}, onPhoto: { _ in }, onRecorded: { _ in },
                             debugRecordingElapsed: UserDefaults.standard.string(forKey: "debugCaptureMode") == "recording" ? 3.4 : nil)
        }.background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
        .onAppear {
            switch UserDefaults.standard.string(forKey: "debugCameraStatus") {
            case "denied": camera.debugForce(.denied)
            case "failed": camera.debugForce(.failed)
            case "ready": camera.debugForce(.ready)      // S117F:シミュレータで「動いて いる」形(はじめての First Take. を 見る:`-capture.firstTakeSeen NO`)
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
        // 段階95:`-debugDevelopPct 10|40|90`:9:38 に 撮った 1枚が 9:00 まで の 何% まで 来たか(濃さの 見本)
        if d.object(forKey: "debugDevelopPct") != nil {
            let shotAt = cal.date(bySettingHour: 9, minute: 38, second: 0, of: Date()) ?? Date()
            let opens = DevelopingRulesV143.nextOpen(after: shotAt)
            let now = shotAt.addingTimeInterval(opens.timeIntervalSince(shotAt) * Double(d.integer(forKey: "debugDevelopPct")) / 100)
            let shot = DevelopingShot(id: "dbgpct", shotAt: shotAt, opensAt: opens, tags: ["散歩", "朝型"], place: "武蔵野市", stamp: HomeV134Rules.stamp(shotAt), latent: grid(2))
            return DevelopingView(shots: [shot], remaining: 2, nowOverride: now)
        }
        let now = cal.date(bySettingHour: hour, minute: 12, second: 0, of: Date()) ?? Date()
        let base = hour < 9 ? (cal.date(byAdding: .day, value: -1, to: now) ?? now) : now
        let shots = (0..<n).map { i -> DevelopingShot in
            let at = cal.date(bySettingHour: [9, 12, 15][i % 3], minute: 12, second: 0, of: base) ?? base
            return DevelopingShot(id: "dbg\(i)", shotAt: at, opensAt: DevelopingRulesV143.nextOpen(after: at), tags: [["散歩", "朝型"], ["カフェ"], []][i % 3], place: "目黒区", stamp: HomeV134Rules.stamp(at), latent: grid(i))
        }.filter { $0.shotAt < now }
        return DevelopingView(shots: shots, remaining: DevelopingBuilderV145.remaining(shotCount: shots.count, now: now), nowOverride: now)      // s105:本番と 同じ(夜は 撮れない)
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
        yoko.avatarDate = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 1)); yoko.shots = 31
        if r != .friend { yoko.mutual = [.init(id: "m1", name: "りこ", avatar: nil), .init(id: "m2", name: "れな", avatar: nil)] }     // F-D-15:友だち前も 共通の 友だちの 顔
        // 段階47:`-debugVis public`(公開垢)・ `-debugFollowing YES` ・ `-debugRecent locked|0|N`(公開の 写真。見本は 端末の 写真を キャッシュに 置く)
        yoko.visibility = .from(d.string(forKey: "debugVis"))
        yoko.following = d.bool(forKey: "debugFollowing")
        if yoko.isPublic {
            let rs = d.string(forKey: "debugRecent") ?? "4"
            let n = Int(rs) ?? 0
            let keys = ["c", "e", "a", "b", "d", "f"]
            let shots = (0..<min(n, 6)).map { i -> LattagFollowsS47.Recent in
                if let data = (SampleData.photo(keys[i]) ?? SampleData.blurryPhoto(seed: i)).jpegData(compressionQuality: 0.8) { Task { _ = await FeedImageCache.store(data, key: FeedBuilder.photoKey("dbg-pub-\(i)")) } }
                return .init(id: "dbg-pub-\(i)", url: "https://example.invalid/dbg-pub-\(i).jpg", takenAt: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-Double(i + 1) * 86400)), kind: i == 1 ? "video" : "photo")
            }
            yoko.publicRecent = .init(locked: rs == "locked", shots: rs == "locked" ? [] : shots)
            if !d.bool(forKey: "debugPublicCover") { yoko.cover = nil }
        }
        PeopleStoreV147.shared.upsert(yoko)
        // F-D-02:`-debugFriendAction busy|fail|ok`:申請する・承認するを 押した あと(busy = 読みこみ中 ・ fail = 失敗の 1行 ・ ok = 0.8秒で 成功)
        let action = d.string(forKey: "debugFriendAction") ?? ""
        var a = FriendProfileActionsV147()
        let answer: (String) async -> Bool = { _ in try? await Task.sleep(for: .seconds(0.8)); return action == "ok" }
        let sendOutcome: FriendRequests.SendOutcome = d.string(forKey: "debugFriendSendOutcome") == "friends" ? .friends : .requested   // `-debugFriendSendOutcome friends` = おたがいに 申請
        a.request = { await answer($0) ? sendOutcome : nil }; a.accept = answer; a.decline = answer; a.cancelRequest = answer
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
        let data = TripRoomV143Data(id: UUID(), name: "大阪", code: "OSA-LDNE", destCode: "OSA", start: days[0].date, end: days[2].date, dayTotal: 3, dayNumber: dayNo, members: members, days: days, unread: 2, nextOpen: nine,
                                    lastChat: .init(name: "ようこ", text: "道頓堀のたこ焼き、もう1回行きたい"))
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
        // 段階95:`-debugTeaserPosted YES`:のせた あと(「のせました」+「取り消す」)。サーバーには 送らない
        let posted = UserDefaults.standard.bool(forKey: "debugTeaserPosted")
        TeaserPostStoreV175.shared.set(posted ? MyTeaserV175(clientShotID: TeaserRulesV175.clientID(shot), latentKey: shot.id, kind: 0, shotAt: shot.shotAt, opensAt: shot.opensAt,
                                                              tags: shot.tags, place: shot.place, postedAt: Date()) : nil)
        return TeaserScreenV152(shot: shot, handle: "tatsuki", startKind: UserDefaults.standard.string(forKey: "debugTeaserKind") == "guess" ? .guess : .sealed, onClose: {})   // F-C-07:`-debugTeaserKind guess`
    }
}

/// タグ画面の 確認用:タグが 本当に ふえる ように 状態を もつ(前は `.constant` で、追加しても チップが 出なかった)
struct TagDebugHostV153: View {
    @State var tags: [String]
    @StateObject private var place = CapturePlaceProvider()      // 段階42:描きなおす たびに 作りなおさない
    init(initial: [String]) { _tags = State(initialValue: initial) }
    var body: some View { TagScreenV134(left: 3, tags: $tags, placeProvider: place) }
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
            InboxV108View.row(request: FriendRequests.Request(id: "r1", fromUserID: "u1", toUserID: "me", fromName: "さき", createdAt: Date().addingTimeInterval(-18000), fromUsername: "saki_6611")),
        ]
        // 段階47:`-debugNewFollower YES`:新しい フォロワーの 行
        let followers: [LattagFollowsS47.Person] = UserDefaults.standard.bool(forKey: "debugNewFollower") ? [.init(uid: "c1", handle: "chika_02", name: "ちか", avatarUrl: nil, followedAt: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-3600)))] : []
        // 段階82:まだ 読んで いない 1対1 ・ 友だちに なった 履歴 ・ 本物の 顔(`-debugInboxChats NO` で 出さない)
        let iso = { (ago: Double) in ISO8601DateFormatter().string(from: Date().addingTimeInterval(-ago)) }
        let chatsOn = UserDefaults.standard.object(forKey: "debugInboxChats") == nil || UserDefaults.standard.bool(forKey: "debugInboxChats")
        let chats: [DirectMessageInbox.Conversation] = chatsOn ? [
            .init(uid: "u3", lastAt: iso(120), name: "れな", preview: "おわこん", from: "them"),
            .init(uid: "u4", lastAt: iso(3 * 3600), name: "ようこ", preview: "", from: "them", image: true),
        ] : []
        let past: [InboxV108View.Past] = chatsOn ? [.init(text: "", kind: "friend", otherID: "u4", name: "ようこ", date: Date().addingTimeInterval(-50 * 3600)),
                                                    .init(text: "", kind: "friend", otherID: "u5", name: "あや", date: Date().addingTimeInterval(-50.5 * 3600)),   // 2026-12-12:同じ 日は 1行(顔を 重ねる)
                                                    .init(text: "", kind: "friend", otherID: "u3", name: "れな", date: Date().addingTimeInterval(-4 * 86400)),
                                                    .init(text: "", kind: "trip", otherID: "", name: "大阪", date: Date().addingTimeInterval(-12 * 86400))] : []      // それ以前
        let faces: [String: UIImage] = ["u0": SampleData.iconSample("a"), "u3": SampleData.iconSample("f"), "u4": SampleData.iconSample("d"), "u5": SampleData.iconSample("b")].compactMapValues { $0 }
        return InboxV108View(myName: "you", injectedRows: rows, injectedFollowers: followers, injectedChats: chats, injectedPast: past, injectedAvatars: faces).environment(\.friendActionDebugV165, action)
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
            .fullScreenCover(isPresented: .constant(true)) { InviteLinkSheetV153(code: "debugdebug00", debugPhase: phase) }   // S118I:全画面の 人の ページ
    }
}

/// F-D-02:`/u/<ID>` の 人の ページの 確認用(`-debugRoute friendlink`)。さがさずに 見本の 人を 出す(S118I:全画面)。
/// `-debugLinkIncoming YES` = 相手から 申請が 来て いる(承認)・ `-debugFriendAction busy|fail|ok` = 押した あと(読みこみ中 ・ 失敗の 1行 ・ 0.8秒で 成功)
enum FriendLinkDebugV108 {
    @MainActor static func view() -> some View {
        let d = UserDefaults.standard
        // S118I:`-debugLinkRelation none|incoming|requested|friend|me|missing|failed|loading` ・ `-debugPersonNoPhoto YES` ・ `-debugPersonMutual ようこ,れな`
        let rel = d.string(forKey: "debugLinkRelation") ?? ""
        let mutual = (d.string(forKey: "debugPersonMutual") ?? "").split(separator: ",").map(String.init)
        let sample = FriendLinkSheetV108.DebugSample(name: "りこ", incoming: d.bool(forKey: "debugLinkIncoming") || rel == "incoming",
                                                     relation: rel.isEmpty || rel == "none" || rel == "incoming" ? nil : rel,
                                                     photo: !d.bool(forKey: "debugPersonNoPhoto"), mutual: mutual)
        return Color.black.ignoresSafeArea()
            .fullScreenCover(isPresented: .constant(true)) {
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
            .init(id: "dbg-m1", image: SampleData.photo("b") ?? SampleData.blurryPhoto(seed: 1), captured: at(16, 40), tag: "帰り道", place: "目黒区", posted: true),
            .init(id: "dbg-m2", image: SampleData.photo("d") ?? SampleData.blurryPhoto(seed: 2), captured: at(17, 12), tag: "放課後", place: nil, posted: true),
            .init(id: "dbg-m3", image: SampleData.photo("e") ?? SampleData.blurryPhoto(seed: 3), captured: at(18, 5), tag: "夕焼け", place: nil, posted: false),
        ]
        // 段階96:`-debugMyYesterdayPrivate YES` = 自分だけの 1枚から
        var list = UserDefaults.standard.bool(forKey: "debugMyYesterdayPrivate") ? items.reversed() : items
        // S106:`-debugMyYesterdayShots N` = 今日 N枚 撮った(のこりは ぼかし + 鍵 ・ 板は 端末の 小さな 絵と 同じ 24×32 から)
        if let n = UserDefaults.standard.object(forKey: "debugMyYesterdayShots") as? Int ?? (UserDefaults.standard.string(forKey: "debugMyYesterdayShots")).flatMap(Int.init) {
            list = list.enumerated().map { i, item in
                guard i >= n else { return item }
                let tiny = item.image.map { src in UIGraphicsImageRenderer(size: CGSize(width: 24, height: 32), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { _ in src.draw(in: CGRect(x: 0, y: 0, width: 24, height: 32)) } }
                return .init(id: item.id, image: nil, captured: item.captured, tag: item.tag, place: item.place, posted: false,
                             locked: true, plate: tiny.map { MyYesterdayViewerV143.lockedPlate(key: item.id, source: $0) }, need: i - n + 1)
            }
        }
        return MyYesterdayViewerV143(user: nil, now: cal.date(bySettingHour: 12, minute: 3, second: 0, of: Date()) ?? Date(), onClose: {}, debugItems: list)
    }
}

/// 段階50:シートを 本物と 同じ 出し方(中身の 高さ)で 見せる 見本の 台
struct DebugSheetHostS50<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var shown = true
    var body: some View {
        Color.black.ignoresSafeArea()
            .overlay { Button("もう一度") { shown = true }.font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink) }
            .sheet(isPresented: $shown) { content() }
    }
}
/// 段階80:「だれと行く?」の 見本の サーバーの 友だち(名前は 見本 ・ 写真は SampleData)
enum TripNewWhoDebugS80 {
    static let names = ["れな", "あや", "そら", "かい", "ゆい", "はる", "みお", "りく"]
    static func roster(_ n: Int) -> [RosterCache.Person] {
        (0..<max(0, min(n, names.count))).map { i in .init(uid: "debug-u\(i)", handle: "user_\(i)", name: names[i], avatarUrl: i % 3 == 2 ? nil : "https://example.invalid/a\(i).jpg") }
    }
    static func avatar(_ p: RosterCache.Person) -> UIImage? {
        guard p.avatarUrl != nil, let i = Int(p.uid.dropFirst("debug-u".count)) else { return nil }
        return SampleData.iconSample(["f", "c", "a", "b", "e", "d"][i % 6])
    }
}
#endif

#if DEBUG
/// 段階87:チャットの 一覧の 見本(`-debugRoute chats`)。話した 2人(1人は 未読)+ まだの 2人。`-debugChatsEmpty YES` = 0人
enum ChatListDebugS87 {
    @MainActor static func view() -> some View {
        let iso = { (ago: Double) in ISO8601DateFormatter().string(from: Date().addingTimeInterval(-ago)) }
        let empty = UserDefaults.standard.bool(forKey: "debugChatsEmpty")
        let friends: [RosterCache.Person] = empty ? [] : [
            .init(uid: "u3", handle: "rena_0612", name: "れな", avatarUrl: nil), .init(uid: "u4", handle: "yoko_22", name: "ようこ", avatarUrl: nil),
            .init(uid: "u5", handle: "kai.k", name: "かい", avatarUrl: nil), .init(uid: "u6", handle: "aya_1", name: "あや", avatarUrl: nil),
        ]
        let chats: [DirectMessageInbox.Conversation] = empty ? [] : [
            .init(uid: "u3", lastAt: iso(120), name: "れな", preview: "明日何時にする?", from: "them"),
            .init(uid: "u4", lastAt: iso(5 * 3600), name: "ようこ", preview: "", from: "me", image: true),
        ]
        let faces: [String: UIImage] = ["u3": SampleData.iconSample("f"), "u4": SampleData.iconSample("d"), "u5": SampleData.iconSample("a")].compactMapValues { $0 }
        return ChatListS87View(injectedFriends: friends, injectedChats: chats, injectedAvatars: faces)
    }
}

/// 段階87:Memories の 見本(`-debugRoute memories`)。3日に 1回 写真 ・ きのうは 鍵 ・ きょうは 写真なし。S104:最近の プリント ・ 日の ビューア
enum MemoriesDebugS87 {
    @MainActor static var pics: [UIImage] { ["a", "b", "c", "d", "e", "f"].compactMap { SampleData.iconSample($0) } }

    /// 見本の プリント(n 日前 ・ 1日 3枚まで)
    @MainActor static func prints(daysAgo: Int, count: Int) -> [MemoryPrintS104] {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: Date())) ?? Date()
        let tags = [["帰り道"], ["雨", "放課後"], [], ["カフェ"]]
        let captions: [String?] = ["窓際の席", nil, "久しぶりの青", nil]
        return (0..<count).compactMap { i in
            let ps = pics
            guard !ps.isEmpty else { return nil }
            let img = ps[(daysAgo * 3 + i) % ps.count]
            let at = cal.date(byAdding: .minute, value: 8 * 60 + 47 + i * 197, to: day) ?? day
            let places: [String?] = ["目黒区", nil, "鎌倉市"]
            return MemoryPrintS104(id: "dbg-\(daysAgo)-\(i)", day: day, dayKey: ExposureDayStore.dayKey(for: day, calendar: cal), captured: at,
                                   tags: tags[(daysAgo + i) % tags.count], caption: captions[(daysAgo + i) % captions.count],
                                   place: places[(daysAgo + i) % places.count], music: (daysAgo + i) % 2 == 0 ? "Plastic Love — 竹内まりや" : nil,
                                   thumb: img, data: { img.jpegData(compressionQuality: 0.9) })
        }
    }

    /// S116A:見本の Memories から 押すと ビューアが ズームで ひらく(下へ はらうと もどる ・ UI テストで 見る)
    @MainActor static func view() -> some View { MemoriesDebugHostS116() }

    @MainActor static func grid(zoomNS: Namespace.ID?, onDay: @escaping (Date) -> Void = { _ in }, onPrint: @escaping (MemoryPrintS104) -> Void = { _ in }) -> MemoriesS87View {
        let cal = Calendar.current, now = Date()
        let pics = pics
        let info: (Date) -> ProfileDayInfoV143 = { d in
            let d0 = cal.startOfDay(for: d), t0 = cal.startOfDay(for: now)
            if d0 > t0 { return .init(kind: .future) }
            if d0 == t0 { return .init(kind: .today) }
            if cal.isDateInYesterday(d) { return .init(kind: .locked) }
            let n = cal.component(.day, from: d)
            guard n % 3 != 1, !pics.isEmpty else { return .init(kind: .empty) }
            return .init(kind: .photo, cover: pics[n % pics.count], count: 1)
        }
        let months = MemoriesRulesS87.months(first: cal.date(byAdding: .month, value: -2, to: now), now: now)
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: now)) ?? now
        let locked = MemoryPrintS104(id: "locked-1", day: yesterday, dayKey: ExposureDayStore.dayKey(for: yesterday, calendar: cal), captured: yesterday, showsTime: false, lockedNote: ProfileRevealRulesV170.lockedNote)
        let recent = [locked] + prints(daysAgo: 2, count: 3).reversed() + prints(daysAgo: 3, count: 2).reversed() + prints(daysAgo: 5, count: 2)
        return MemoriesS87View(dayInfo: info, months: months, recent: recent,
                               waited: .init(month: cal.component(.month, from: now), hours: 46, perDay: [3, 5, 0, 8, 6, 2, 9], todayIndex: cal.component(.day, from: now) - 1),
                               onDay: onDay, onPrint: onPrint,
                               onClose: {}, zoomNS: zoomNS, debugScrollTo: UserDefaults.standard.bool(forKey: "debugMemoriesScroll") ? "m0" : nil)
    }

    /// S116A:日を またいで めくる(5日前 2枚 ・ 3日前 2枚 ・ 2日前 3枚)。2日前の 1枚目から。`-debugMemoriesZoom YES` = 大きく した 所 ・ `-debugMemoriesInfo YES` = 情報
    @MainActor static func viewer() -> some View {
        let ps = prints(daysAgo: 5, count: 2) + prints(daysAgo: 3, count: 2) + prints(daysAgo: 2, count: 3)
        let start = ps.first { $0.id == "dbg-2-0" }
        return MemoriesDayViewerS104(title: ProfileCalendarRulesV143.dayTitle(start?.day ?? Date()), prints: ps, startID: start?.id,
                                     startZoom: UserDefaults.standard.bool(forKey: "debugMemoriesZoom") ? 2.2 : 1,
                                     startInfo: UserDefaults.standard.bool(forKey: "debugMemoriesInfo"), onClose: {})
    }
}

/// S116A:見本の Memories(`-debugRoute memories`)。最近の 1枚 ・ 写真の 日を 押すと 本物と 同じ ズームで ビューア
struct MemoriesDebugHostS116: View {
    @Namespace private var ns
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewer: MemoriesViewerRequestS104?
    @State private var source = ""

    var body: some View {
        let all = MemoriesDebugS87.prints(daysAgo: 5, count: 2) + MemoriesDebugS87.prints(daysAgo: 3, count: 2) + MemoriesDebugS87.prints(daysAgo: 2, count: 3)
        MemoriesDebugS87.grid(zoomNS: ns, onDay: { open(all, day: $0, start: nil) }, onPrint: { open(all, day: $0.day, start: $0.id) })
            .fullScreenCover(item: $viewer) { r in
                let v = MemoriesDayViewerS104(title: r.title, prints: r.prints, startID: r.start,
                                              onCurrent: { source = MemoriesPrintRulesS104.zoomID(printID: $0.id) }, onClose: { viewer = nil })
                if reduceMotion { v } else { v.navigationTransition(.zoom(sourceID: source, in: ns)) }
            }
    }

    private func open(_ all: [MemoryPrintS104], day: Date, start: String?) {
        guard let id = MemoriesPrintRulesS104.startID(in: all, day: day, start: start) else { return }
        source = MemoriesPrintRulesS104.zoomID(printID: id)
        viewer = .init(title: ProfileCalendarRulesV143.dayTitle(day), prints: all, start: id)
    }
}
#endif

#if DEBUG
/// S118H:BeReal の 見本と 字を くらべる ための 見本(DEBUG だけ)。1行 = 1つの 組みあわせ。
/// 帯の 高さは 決めうち(スクショの 何 pt 目かで 切り出す)。`-debugTypeSpecPage 0|1|2`
struct TypeSpecimenS118: View {
    private let page = UserDefaults.standard.integer(forKey: "debugTypeSpecPage")
    private struct Row: Identifiable { let id = UUID(); let text: String; let font: Font; let bg: Color; let spacing: CGFloat; let align: TextAlignment; let ink: Color }
    private static let notif = "時間通りに投稿できるように通知を\nオンにしてね。"
    private static let body = "あなたのBeRealをシェアして\n友達の投稿を見てみましょう。"
    private static func cascade(_ size: CGFloat, _ w: UIFont.Weight, _ face: String, _ ratio: CGFloat) -> Font {
        let base = UIFont.systemFont(ofSize: size, weight: w)
        let fb = UIFontDescriptor(name: face, size: size * ratio)
        return Font(UIFont(descriptor: base.fontDescriptor.addingAttributes([.cascadeList: [fb]]), size: size))
    }
    private var rows: [Row] {
        let card = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
        switch page {
        case 1:
            return [
                Row(text: "私の友達", font: .system(size: 15, weight: .semibold), bg: .black, spacing: 0, align: .leading, ink: .white),
                Row(text: "私の友達", font: .system(size: 15, weight: .bold), bg: .black, spacing: 0, align: .leading, ink: .white),
                Row(text: "私の友達", font: .system(size: 16, weight: .bold), bg: .black, spacing: 0, align: .leading, ink: .white),
                Row(text: "投稿して表示", font: .system(size: 17, weight: .bold), bg: .black, spacing: 0, align: .leading, ink: .white),
                Row(text: "投稿して表示", font: .system(size: 17, weight: .semibold), bg: .black, spacing: 0, align: .leading, ink: .white),
                Row(text: "オンにする", font: .system(size: 15, weight: .bold), bg: .white, spacing: 0, align: .leading, ink: .black),
                Row(text: "BeRealを投稿する", font: .system(size: 17, weight: .bold), bg: .white, spacing: 0, align: .leading, ink: .black),
                Row(text: "ホーム 友達 チャット メモリーズ", font: .system(size: 10, weight: .bold), bg: .black, spacing: 0, align: .leading, ink: .white),
                Row(text: "ホーム 友達 チャット メモリーズ", font: .system(size: 10, weight: .semibold), bg: .black, spacing: 0, align: .leading, ink: .white),
                Row(text: "12時間前", font: .system(size: 13, weight: .regular), bg: .black, spacing: 0, align: .leading, ink: .white),
                Row(text: "私の友達 heavy", font: .system(size: 15, weight: .heavy), bg: .black, spacing: 0, align: .leading, ink: .white),
                Row(text: "私の友達 black", font: .system(size: 15, weight: .black), bg: .black, spacing: 0, align: .leading, ink: .white),
            ]
        case 4:
            return [14, 15, 16, 17].map { Row(text: "rii_9k", font: .system(size: $0, weight: .semibold), bg: .black, spacing: 0, align: .leading, ink: .white) }
        case 3:
            let sysReg = UIFont.systemFont(ofSize: 13, weight: .regular).fontDescriptor
            let heavy = UIFont.systemFont(ofSize: 13, weight: .heavy)
            let m = UIFontDescriptor(name: "HiraginoSans-W3", size: 13).withMatrix(CGAffineTransform(scaleX: 1000 / 1069, y: 1000 / 1069))
            let serif = UIFont(name: "InstrumentSerif-Regular", size: 13) ?? heavy
            let iface = UIFontDescriptor(name: ".HiraKakuInterface-W3", size: 13)
            return [
                Row(text: Self.notif + " Lattag", font: Font(UIFont(descriptor: heavy.fontDescriptor.addingAttributes([.cascadeList: [sysReg]]), size: 13)), bg: card, spacing: 0, align: .leading, ink: .white),
                Row(text: Self.notif + " Lattag", font: Font(UIFont(descriptor: heavy.fontDescriptor.addingAttributes([.cascadeList: [m]]), size: 13)), bg: card, spacing: 0, align: .leading, ink: .white),
                Row(text: Self.notif + " Lattag", font: Font(serif), bg: card, spacing: 0, align: .leading, ink: .white),
                Row(text: Self.notif + " Lattag", font: Font(UIFont(descriptor: serif.fontDescriptor.addingAttributes([.cascadeList: [sysReg]]), size: 13)), bg: card, spacing: 0, align: .leading, ink: .white),
                Row(text: Self.notif + " Lattag", font: Font(UIFont(descriptor: heavy.fontDescriptor.addingAttributes([.cascadeList: [iface]]), size: 13)), bg: card, spacing: 0, align: .leading, ink: .white),
                Row(text: Self.notif + " Lattag", font: .system(size: 13, weight: .regular), bg: card, spacing: 0, align: .leading, ink: .white),
            ]
        case 2:
            return [
                Row(text: Self.notif, font: Self.cascade(13, .heavy, "HiraginoSans-W3", 1), bg: card, spacing: 0, align: .leading, ink: .white),
                Row(text: Self.notif, font: Self.cascade(13, .heavy, "HiraginoSans-W3", 1000 / 1069), bg: card, spacing: 0, align: .leading, ink: .white),
                Row(text: Self.body, font: Self.cascade(15, .black, "HiraginoSans-W6", 1000 / 1069), bg: .black, spacing: 0, align: .center, ink: .white),
                Row(text: Self.body, font: .system(size: 15, weight: .black), bg: .black, spacing: 0, align: .center, ink: .white),
            ]
        default:
            return [
                Row(text: Self.notif, font: .system(size: 13, weight: .regular), bg: card, spacing: 0, align: .leading, ink: .white),
                Row(text: Self.notif, font: .system(size: 13, weight: .medium), bg: card, spacing: 0, align: .leading, ink: .white),
                Row(text: Self.body, font: .system(size: 15, weight: .regular), bg: .black, spacing: 0, align: .center, ink: .white),
                Row(text: Self.body, font: .system(size: 15, weight: .medium), bg: .black, spacing: 0, align: .center, ink: .white),
                Row(text: Self.body, font: .system(size: 15, weight: .regular), bg: .black, spacing: 3, align: .center, ink: .white),
            ]
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { r in
                Text(r.text).font(r.font).lineSpacing(r.spacing).multilineTextAlignment(r.align).foregroundStyle(r.ink)
                    .fixedSize()
                    .padding(.leading, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: page == 1 || page == 4 ? 56 : 120)
                    .background(r.bg)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 60)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.black)
        .ignoresSafeArea()
    }
}
#endif
