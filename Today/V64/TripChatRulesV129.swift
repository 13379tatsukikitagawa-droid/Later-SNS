import SwiftUI

// P57 B(v129 2章):Trip の チャットの きまり(画面を 持たない)。段階61:個人の 部屋も 同じ 並べ方(tripStart = nil)

enum TripChatRules {
    /// よく使う ことば(入力の 上の 横スクロール ・ 押すと すぐ 送る)
    /// F-F-14:急かす 言葉(「はよ撮って」)は 入れない → 責めない さそい「いっしょに撮ろ」
    static let quickPhrases = [String(localized: "いっしょに撮ろ"), String(localized: "いまどこ?"), String(localized: "撮った!"), String(localized: "9:00たのしみ"), String(localized: "おつかれ")]
    /// 段階61(決定2 ・ F-F-14 を 上書き):自分の 吹き出しは ミルク(paper)+ 墨の 字。相手は surface3 + 白。ライムは 送る ボタン だけ
    static let mineBubble = ChatKit.mineFace
    static let mineBubbleIsLime = false

    static let photoNote = String(localized: "ひらいた写真だけ送れる(きょうの分はあした9:00から)")

    /// ステッカー 8つ(形と 色 だけ ・ 顔は 作らない)。`ChatMessage.stickerId` に `id` を 入れる。表は ChatKit に 1つ
    typealias Art = ChatStickerArt
    static var stickers: [Art] { ChatKit.stickers }
    static func art(_ id: String?) -> Art? { ChatKit.art(id) }

    // MARK: 写真(ひらいた 写真 だけ)

    /// **きょう 撮った 写真は 送れない**(あした 9:00 の 解禁を 守る)。`PhotoDevelop` と 同じ 1つの 判定
    static func canSendPhoto(takenAt: Date, now: Date, calendar: Calendar = .current) -> Bool {
        PhotoDevelop.isDeveloped(takenAt: takenAt, now: now, calendar: calendar)
    }

    /// 送れる 写真の 一覧(ひらいた 物 だけ ・ 新しい 順)
    static func sendable<T>(_ items: [T], takenAt: (T) -> Date, now: Date, calendar: Calendar = .current) -> [T] {
        items.filter { canSendPhoto(takenAt: takenAt($0), now: now, calendar: calendar) }.sorted { takenAt($0) > takenAt($1) }
    }

    // MARK: 一覧の 並べ方

    enum Item: Identifiable, Equatable {
        /// 日の 区切り「Day 2 ・ 12.08 火」(day = nil は 日付 だけ ・ Trip で ない 部屋)
        case day(id: String, number: Int?, date: String)
        /// 15分 あいた 所の 時刻
        case time(id: String, text: String)
        case system(ChatMessage)
        case bubble(ChatMessage, first: Bool, last: Bool, mine: Bool)

        var id: String {
            switch self {
            case .day(let id, _, _): return id
            case .time(let id, _): return id
            case .system(let m): return "s-" + m.id
            case .bubble(let m, _, _, _): return m.id
            }
        }
    }

    /// 続けて 送った 物の かたまりの きまり(同じ 人 ・ 同じ 日 ・ 5分 いない)
    static let clusterGap: TimeInterval = 5 * 60

    /// 日が かわる 所に 区切り(Trip は「Day N」)・ 15分 あいた 所に 時刻(区切りの すぐ 下は 出さない)。続けて 送った 物は 1つの かたまり
    static func items(_ messages: [ChatMessage], me: String?, tripStart: Date?, calendar: Calendar = .current) -> [Item] {
        let start = tripStart.map { calendar.startOfDay(for: $0) }
        var out: [Item] = []
        var lastDay: Date?
        for (i, m) in messages.enumerated() {
            let day = calendar.startOfDay(for: m.sentAt)
            let prev = i > 0 ? messages[i - 1] : nil
            if day != lastDay {
                lastDay = day
                let n = start.map { max(1, (calendar.dateComponents([.day], from: $0, to: day).day ?? 0) + 1) }
                out.append(.day(id: "day-\(Int(day.timeIntervalSinceReferenceDate))", number: n, date: ChatKit.dayDate(day, calendar: calendar)))
            } else if ChatKit.showsTime(previous: prev?.sentAt, current: m.sentAt) {
                out.append(.time(id: "time-\(m.id)", text: ChatKit.timeText(m.sentAt, calendar: calendar)))
            }
            if m.kind == .system { out.append(.system(m)); continue }
            let next = i + 1 < messages.count ? messages[i + 1] : nil
            let joinsPrev = prev.map { joins($0, m, calendar) } ?? false
            let joinsNext = next.map { joins(m, $0, calendar) } ?? false
            out.append(.bubble(m, first: !joinsPrev, last: !joinsNext, mine: m.senderId == me))
        }
        return out
    }

    /// 既読の 1行を 出す 発言:自分の いちばん 最後の 発言(送れた 物)だけ
    static func readLineMessageID(_ messages: [ChatMessage], me: String?) -> String? {
        guard let me, let last = messages.last(where: { $0.senderId == me && $0.kind != .system }), last.status == .sent else { return nil }
        return last.id
    }

    private static func joins(_ a: ChatMessage, _ b: ChatMessage, _ cal: Calendar) -> Bool {
        a.kind != .system && b.kind != .system && a.senderId == b.senderId
            && b.sentAt.timeIntervalSince(a.sentAt) <= clusterGap && cal.isDate(a.sentAt, inSameDayAs: b.sentAt)
    }

    /// 字が 空でも 送れる 物(ステッカー ・ 写真)は 別。字は 空白だけ なら 送らない
    static func canSendText(_ draft: String) -> Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - 通知(v129 D)

/// Trip の チャットの 通知の きまり(画面も 通信も 持たない)
enum TripChatPushRules {
    /// Worker からの 通知(`kind == trip_chat` ・ `tripId` = LaterGroup.id の 小文字)の 行き先の グループ
    static func groupID(fromPush userInfo: [AnyHashable: Any]) -> UUID? {
        guard userInfo["kind"] as? String == "trip_chat", let raw = userInfo["tripId"] as? String else { return nil }
        return UUID(uuidString: raw)
    }

    /// アプリを ひらいて いる 時の バナー:**いま ひらいて いる 部屋の 通知は 出さない**(音も 出さない)
    static func shouldPresentInForeground(userInfo: [AnyHashable: Any], openRoom: UUID?) -> Bool {
        guard let id = groupID(fromPush: userInfo) else { return true }
        return id != openRoom
    }

    /// 端末で 出す ローカル通知(「新しい メッセージが あります」)は、Worker の プッシュが 有効な 間は 出さない(同じ メッセージで 2回 鳴らさない)
    static func shouldPostLocal(useWorker: Bool, isOpenRoom: Bool, muted: Bool) -> Bool {
        !useWorker && !isOpenRoom && !muted
    }
}
