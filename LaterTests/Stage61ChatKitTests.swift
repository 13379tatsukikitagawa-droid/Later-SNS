import Foundation
import SwiftUI
import Testing
@testable import Later_再度

/// 段階61(監査 4-A):チャットの 部品 ChatKit(案 A + B の 2つ)。Trip の チャット ・ 個人の 部屋 ・ 1対1 が 同じ 部品を 使う
@MainActor
struct Stage61ChatKitTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    private func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))! }
    private func msg(_ id: String, _ who: String, _ d: Int, _ h: Int, _ m: Int, kind: ChatMessage.Kind = .text, status: ChatMessage.Status = .sent) -> ChatMessage {
        ChatMessage(id: id, groupID: UUID(), senderId: who, kind: kind, text: id, sentAt: at(d, h, m), expiresAt: at(d + 7, h, m), status: status)
    }
    private func code(_ path: String) throws -> String {
        let lines = try #require(Stage03aSource.swiftFiles().first { $0.path == path }, "\(path) が ない").lines
        return lines.filter { !Stage03aSource.isCommentLine($0) }.map { Stage03aSource.codePart($0) }.joined(separator: "\n")
    }

    // MARK: 色 ・ 形

    @Test("自分 = ミルク + 墨 ・ 相手 = surface3 + 白(決定2 ・ F-F-14 を 上書き)・ ライムに しない")
    func bubbleColors() {
        #expect(ChatKit.mineFace == LTColor.paper)
        #expect(ChatKit.mineInk == LTColor.paperInk)
        #expect(ChatKit.otherFace == LTColor.surface3)
        #expect(ChatKit.otherInk == LTColor.ink)
        #expect(ChatKit.face(mine: true) != ChatKit.face(mine: false))
        #expect(TripChatRules.mineBubble == LTColor.paper)
        #expect(!TripChatRules.mineBubbleIsLime)
        #expect(ChatKit.mineFace != LTColor.lime)
    }

    @Test("角は 20 ・ つながる 側だけ 6 ・ 同じ 人の 間 2pt ・ 人が 変わると 12pt")
    func bubbleShapeAndGaps() {
        #expect(ChatKit.bigRadius == 20 && ChatKit.joinRadius == 6)
        #expect(ChatKit.gap(first: false) == 2 && ChatKit.gap(first: true) == 12)
        // 自分の かたまりの まんなか:右の 上下が 小さい ・ 左は 大きい
        let mid = ChatKit.shape(mine: true, first: false, last: false)
        #expect(mid.cornerRadii.topTrailing == 6 && mid.cornerRadii.bottomTrailing == 6)
        #expect(mid.cornerRadii.topLeading == 20 && mid.cornerRadii.bottomLeading == 20)
        // 相手の かたまりの 最初:左の 上は 大きく 下は 小さい
        let head = ChatKit.shape(mine: false, first: true, last: false)
        #expect(head.cornerRadii.topLeading == 20 && head.cornerRadii.bottomLeading == 6)
        #expect(head.cornerRadii.topTrailing == 20 && head.cornerRadii.bottomTrailing == 20)
        // 1つ だけ = ぜんぶ 大きい
        let one = ChatKit.shape(mine: true, first: true, last: true)
        #expect(one.cornerRadii.topTrailing == 20 && one.cornerRadii.bottomTrailing == 20)
    }

    @Test("押せる 所:送る 44 ・ 入力の 高さ 44 以上 ・ 長押しの リアクションは 44")
    func hitSizes() {
        #expect(ChatKit.sendHit >= 44)
        #expect(ChatKit.inputHeight >= 44)
        #expect(LTSpacing.minTap == 44)
    }

    // MARK: 区切り ・ 時刻 ・ 既読

    @Test("時刻は 15分 あいた 所だけ(区切りの すぐ 下は 出さない)")
    func timeOnlyAfterFifteenMinutes() {
        #expect(!ChatKit.showsTime(previous: at(8, 10, 0), current: at(8, 10, 14)))
        #expect(ChatKit.showsTime(previous: at(8, 10, 0), current: at(8, 10, 15)))
        #expect(!ChatKit.showsTime(previous: nil, current: at(8, 10, 0)))
        let ms = [msg("a", "x", 8, 10, 0), msg("b", "y", 8, 10, 10), msg("c", "y", 8, 10, 32), msg("d", "x", 9, 9, 0)]
        let items = TripChatRules.items(ms, me: "x", tripStart: at(7, 0), calendar: cal)
        // day(8), a, b, time(10:32), c, day(9), d
        #expect(items.count == 7)
        if case .time(_, let text) = items[3] { #expect(text == "10:32") } else { Issue.record("time") }
        if case .day(_, let n, let date) = items[5] { #expect(n == 3 && date == "12.09 水") } else { Issue.record("day") }
        #expect(!items.contains { if case .time = $0 { return $0.id == "time-d" } else { return false } })
    }

    @Test("Trip で ない 部屋 ・ 1対1 は 日付 だけ(Day の 番号 なし)")
    func dayWithoutTrip() {
        let items = TripChatRules.items([msg("a", "x", 8, 10, 0)], me: nil, tripStart: nil, calendar: cal)
        if case .day(_, let n, let date) = items.first { #expect(n == nil && date == "12.08 火") } else { Issue.record("day") }
    }

    @Test("時刻は 24時間 ・ H:mm")
    func timeFormat() {
        #expect(ChatKit.timeText(at(8, 9, 5), calendar: cal) == "9:05")
        #expect(ChatKit.timeText(at(8, 21, 40), calendar: cal) == "21:40")
    }

    @Test("既読の 1行は 自分の いちばん 最後(送れた 物)の 下 だけ")
    func readLineOnlyUnderMyLast() {
        let ms = [msg("a", "me", 8, 10, 0), msg("b", "x", 8, 10, 1), msg("c", "me", 8, 10, 2), msg("d", "x", 8, 10, 3)]
        #expect(TripChatRules.readLineMessageID(ms, me: "me") == "c")
        #expect(TripChatRules.readLineMessageID(ms + [msg("e", "me", 8, 10, 4, status: .sending)], me: "me") == nil)
        #expect(TripChatRules.readLineMessageID(ms, me: nil) == nil)
        #expect(TripChatRules.readLineMessageID([msg("s", "me", 8, 10, 0, kind: .system)], me: "me") == nil)
    }

    @Test("読んだ 人:送った 人 以外で、送った 時刻 より 後に 読んだ 人(先に 読んだ 順)")
    func readers() {
        let sent = at(8, 10)
        let reads = ["me": at(8, 11), "rena": at(8, 10, 5), "aya": at(8, 9), "sora": at(8, 10, 2)]
        #expect(TripReadRules.readers(sentAt: sent, senderId: "me", reads: reads) == ["sora", "rena"])
        #expect(TripReadRules.readers(sentAt: sent, senderId: "me", reads: reads).count == TripReadRules.readCount(sentAt: sent, senderId: "me", reads: reads))
    }

    // MARK: リアクション

    @Test("リアクションは 種類ごとに まとめ、多い 順 ・ 数の 丸は 2つ 以上で 出す")
    func reactionsGrouping() {
        let r = ChatKit.reactions(["star-sun", "heart-pink", "heart-pink", "spark-sky"])
        #expect(r.map(\.id) == ["heart-pink", "star-sun", "spark-sky"])
        #expect(r.map(\.count) == [2, 1, 1])
        #expect(ChatKit.showsCount(r))
        #expect(!ChatKit.showsCount(ChatKit.reactions(["star-sun"])))
        #expect(ChatKit.reactions([]).isEmpty)
    }

    @Test("ステッカーの 表は 1つ(送る 8つ ・ 長押しの 5つ)・ 知らない id は # の 形 ・ 読み上げの 名前が ある")
    func stickerTable() {
        #expect(ChatKit.stickers.count == 8)
        #expect(TripChatRules.stickers.map(\.id) == ChatKit.stickers.map(\.id))
        #expect(ChatKit.reactionArts.map(\.id) == ChatKit.reactionIDs)
        #expect(ChatKit.reactionIDs.allSatisfy { ChatKit.art($0) != nil })
        #expect(ChatKit.artOrHash("それな").shape == .hash)
        #expect(ChatKit.stickers.allSatisfy { !$0.label.isEmpty })
    }

    @Test("リアクションは 今 ある GroupChatSticker に 保存(CloudKit の スキーマは 変えない)")
    func reactionsUseExistingRecord() throws {
        #expect(ChatRecordType.sticker == "GroupChatSticker")
        guard Stage03aSource.available else { return }
        let schema = try String(contentsOf: Stage03aSource.root.appendingPathComponent("CloudKitSchema/Later.ckdb"), encoding: .utf8)
        #expect(schema.contains("RECORD TYPE GroupChatSticker"))
        let trip = try code("Today/V64/TripChatV129.swift")
        #expect(trip.contains("store.toggleSticker(id, on: m, group: group)"))
        let room = try code("Today/GroupChatRoom.swift")
        #expect(room.contains("store.toggleSticker(id, on: m, group: group)"))
    }

    // MARK: 1対1

    @Test("1対1 の 発言は 古い 順で ChatKit の 並べ方へ(部屋の 印は 決まった 値)")
    func directMessagesToChat() {
        let list: [DirectMessages.Message] = [.init(id: "2", senderID: "x", text: "b", createdAt: at(8, 10, 1)), .init(id: "1", senderID: "me", text: "a", createdAt: at(8, 10, 0))]
        let chat = DirectMessageRules.chatMessages(list)
        #expect(chat.map(\.id) == ["1", "2"])
        #expect(chat.allSatisfy { $0.groupID == DirectMessageRules.roomID && $0.kind == .text })
        #expect(chat[0].expiresAt == at(8, 10, 0).addingTimeInterval(DirectMessages.lifetime))
    }

    // MARK: 触感

    @Test("送った 時の 触感は 1つの 名前(.sent → pop)")
    func sentHaptic() {
        #expect(LTHaptics.kind(for: .sent) == .pop)
    }

    // MARK: 3つの 画面が 同じ 部品

    @Test("Trip の チャット ・ 個人の 部屋 ・ 1対1 は ChatKit の 入力 ・ 行 ・ 区切りを 使い、トークンの 外の 色を 使わない")
    func threeScreensShareChatKit() throws {
        guard Stage03aSource.available else { return }
        for path in ["Today/V64/TripChatV129.swift", "Today/GroupChatRoom.swift", "Today/V64/DirectMessageView.swift"] {
            let c = try code(path)
            #expect(c.contains("ChatInputBar("), "\(path)")
            #expect(c.contains("ChatMessageRow("), "\(path)")
            #expect(c.contains("ChatDayDivider("), "\(path)")
            #expect(c.contains("ChatKit.background"), "\(path)")
            for bad in ["Color(hex:", "FF6A1A", "61DD7A", "61D278", "D9F5C9", "E8EEFF", "F5F4F0", "7FB0FF", ".colorScheme, .light", "Typo.", "HV.", "HVPress", ".system(size:"] {
                #expect(!c.contains(bad), "\(path): \(bad)")
            }
        }
        // 古い 部品は 消した
        let room = try code("Today/GroupChatRoom.swift")
        #expect(!room.contains("enum ChatColors") && !room.contains("enum ChatDivider") && !room.contains("SquishButtonStyle"))
        #expect(!room.contains("なかま"))
        let dm = try code("Today/V64/DirectMessageView.swift")
        #expect(!dm.contains("yesterdayCard") && !dm.contains("LGFont.mincho"))
    }

    @Test("チャットで セリフは 区切りの「Day N」だけ(題は SF Pro)")
    func serifOnlyOnDayDivider() throws {
        guard Stage03aSource.available else { return }
        let kit = try code("DesignSystem/ChatKit.swift")
        #expect(kit.components(separatedBy: "LTFont.serif(").count - 1 == 1)
        #expect(kit.contains("Text(\"Day \\(day)\").font(LTFont.serif(19))"))
        for path in ["Today/V64/TripChatV129.swift", "Today/GroupChatRoom.swift", "Today/V64/DirectMessageView.swift"] {
            let c = try code(path)
            #expect(!c.contains("LTFont.serif(") && !c.contains("Typo.title(") && !c.contains("Darkroom.title(") && !c.contains("mincho("), "\(path)")
        }
    }

    @Test("ライムは 送る ボタン だけ(ChatKit の 中で LTColor.lime の 面は 1か所)・ 入力中 ・ 自動の 返事は 作らない")
    func limeOnlyOnSend() throws {
        guard Stage03aSource.available else { return }
        let kit = try code("DesignSystem/ChatKit.swift")
        #expect(kit.components(separatedBy: ".background(LTColor.lime").count - 1 == 1)
        for path in ["DesignSystem/ChatKit.swift", "Today/V64/TripChatV129.swift", "Today/GroupChatRoom.swift", "Today/V64/DirectMessageView.swift"] {
            let c = try code(path)
            #expect(!c.contains("入力中") && !c.contains("typing") && !c.contains("autoReply"), "\(path)")
        }
    }

    @Test("README に ChatKit の 部品が ある")
    func readmeListsChatKit() {
        guard let readme = Stage53Source.text("DesignSystem/README.md") else { return }
        for name in ["ChatKit", "ChatBubble", "ChatTextBubble", "ChatMessageRow", "ChatDayDivider", "ChatTimeLine", "ChatReadLine", "ChatStatusLine",
                     "ChatReactionBadge", "ChatReactionBar", "ChatFocusOverlay", "ChatPhotoCheki", "ChatPhotoPlaceholder", "ChatInputBar", "ChatOfflineBar", ".chatBottomBar"] {
            #expect(readme.contains(name), "README に ない: \(name)")
        }
    }
}
