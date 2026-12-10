import SwiftUI
import ImageIO

// 段階61(4-A):チャットの 部品(1つ)。Trip の チャット ・ 個人の 部屋 ・ 1対1 が 同じ 形を 使う。
//  案 A「暗室の 吹き出し」(iMessage 26 型)+ B から 2つ(ステッカーの リアクション ・ 写真の チェキに Trip 色の テープ)。
//  - 自分 = ミルク(paper)+ 墨(paperInk)・ 相手 = surface3 + 白。どちらも SF Pro 太字 15。
//  - 角は 20 ・ つながる 側の 角だけ 6。同じ 人の 間 2pt ・ 人が 変わると 12pt。名前は かたまりの 最初 ・ 顔は 最後。
//  - 区切りは「Day 2」(セリフ)+ 日付 + 細い 線。時刻は 15分 あいた 所だけ。既読は 自分の 最後の 下に 1行。
//  - 入力は ガラスの カプセル 1本。字が ある 時だけ ライムの ↑(ライムは これ 1つ)。
//  - 送った 物は 下から ばねで 出る(視差効果を減らす では 不透明度 だけ)。触感は 送る 時に 1回。
//  入力中 ・ 自動の 返事は 作らない(モック だけ)。

enum ChatKit {
    // MARK: 形
    static let bigRadius: CGFloat = 20
    static let joinRadius: CGFloat = 6
    static let sameSenderGap: CGFloat = 2
    static let newSenderGap: CGFloat = 12
    static let bodySize: CGFloat = 15
    static let avatarSize: CGFloat = 28
    /// 反対側に のこす 空き(吹き出しが 画面の 端まで のびない)
    static let sideRoom: CGFloat = 56
    static let photoWidth: CGFloat = 132
    static let stickerSize: CGFloat = 70
    static let reactionSize: CGFloat = 26
    /// リアクションが 吹き出しの 上に 出る 割合(のこりが 角に かかる)
    static let reactionLift: CGFloat = 0.72
    /// 送る ボタン:見た目 34 ・ 押せる 所 44
    static let sendFace: CGFloat = 34
    static let sendHit: CGFloat = 44
    /// 入力の カプセルの 高さ(押せる 所 44 + ふち)
    static let inputHeight: CGFloat = 48
    /// 1対1(`ChatInputStyle.roundSend`)の 外の 丸い 送る ・ カプセルの 高さ
    static let roundSendSize: CGFloat = 52
    /// 時刻を 出す あき(15分)
    static let timeGap: TimeInterval = 15 * 60
    /// 吹き出しの 長押しで 重ねを ひらく 時間
    static let longPressDuration: TimeInterval = 0.35

    // MARK: 色(トークン だけ)
    static let background = LTColor.bg
    static let mineFace = LTColor.paper
    static let mineInk = LTColor.paperInk
    static let otherFace = LTColor.surface3
    static let otherInk = LTColor.ink
    static func face(mine: Bool) -> Color { mine ? mineFace : otherFace }
    static func ink(mine: Bool) -> Color { mine ? mineInk : otherInk }

    /// 吹き出しの 形:つながる 側(自分 = 右 ・ 相手 = 左)の 角だけ 小さく
    static func shape(mine: Bool, first: Bool, last: Bool) -> UnevenRoundedRectangle {
        let top = first ? bigRadius : joinRadius, bottom = last ? bigRadius : joinRadius
        return mine
            ? UnevenRoundedRectangle(topLeadingRadius: bigRadius, bottomLeadingRadius: bigRadius, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
            : UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bigRadius, topTrailingRadius: bigRadius, style: .continuous)
    }

    /// かたまりの 上の あき(人が 変わる = 12 ・ 同じ 人 = 2)
    static func gap(first: Bool) -> CGFloat { first ? newSenderGap : sameSenderGap }

    /// 時刻を 出すか:前の 発言から 15分 以上 あいた 所だけ
    static func showsTime(previous: Date?, current: Date) -> Bool {
        guard let previous else { return false }
        return current.timeIntervalSince(previous) >= timeGap
    }

    /// 時刻(24時間 ・ H:mm)
    static func timeText(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// 区切りの 日付「12.08 火」
    static func dayDate(_ date: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = LTLang.locale
        f.dateFormat = "MM.dd E"
        return f.string(from: date)
    }

    // MARK: ステッカー(形と 色 だけ ・ 顔は 作らない)

    /// 送る ステッカー 8つ。`ChatMessage.stickerId` ・ リアクション(`GroupChatSticker.stickerId`)に `id` を 入れる
    static let stickers: [ChatStickerArt] = [
        .init(id: "star-sun", shape: .star, color: PopColor.sun, tilt: -6),
        .init(id: "heart-pink", shape: .heart, color: PopColor.pink, tilt: 5),
        .init(id: "spark-sky", shape: .spark, color: PopColor.sky, tilt: -4),
        .init(id: "flower-lime", shape: .flower, color: PopColor.lime, tilt: 6),
        .init(id: "hash-lime", shape: .hash, color: PopColor.lime, tilt: -5),
        .init(id: "star-pink", shape: .star, color: PopColor.pink, tilt: 4),
        .init(id: "heart-sky", shape: .heart, color: PopColor.sky, tilt: -6),
        .init(id: "spark-sun", shape: .spark, color: PopColor.sun, tilt: 5),
    ]
    /// 長押しの 上に 出す リアクション 5つ
    static let reactionIDs = ["heart-pink", "star-sun", "spark-sky", "flower-lime", "heart-sky"]
    static var reactionArts: [ChatStickerArt] { reactionIDs.compactMap { id in stickers.first { $0.id == id } } }
    /// ダブルタップで つける リアクション
    static let doubleTapReaction = "heart-pink"

    static func art(_ id: String?) -> ChatStickerArt? { stickers.first { $0.id == id } }

    /// 知らない id(前の ハッシュタグ型「それな」など)は # の 形で 出す
    static func artOrHash(_ id: String) -> ChatStickerArt {
        art(id) ?? ChatStickerArt(id: id, shape: .hash, color: PopColor.lime, tilt: 0)
    }

    // MARK: リアクション(1人 1つ ・ 数は つけた 人の 数)

    struct Reaction: Identifiable, Equatable {
        let id: String
        let count: Int
    }

    /// つけた ステッカーを 種類ごとに まとめる(多い 順 ・ 同じ 数は 先に ついた 順)
    static func reactions(_ stickerIDs: [String]) -> [Reaction] {
        var order: [String] = []
        var count: [String: Int] = [:]
        for id in stickerIDs {
            if count[id] == nil { order.append(id) }
            count[id, default: 0] += 1
        }
        return order.enumerated()
            .sorted { (count[$0.element]!, -$0.offset) > (count[$1.element]!, -$1.offset) }
            .map { Reaction(id: $0.element, count: count[$0.element]!) }
    }

    /// 数の 丸を 出すか(2つ 以上 ついた 時だけ)
    static func showsCount(_ reactions: [Reaction]) -> Bool { reactions.reduce(0) { $0 + $1.count } >= 2 }

    // MARK: 動き

    /// 送った ・ 届いた 吹き出しの 出かた(下から ばねで ・ 視差効果を減らす では 不透明度 だけ)
    static func insertion(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.92, anchor: .bottom))
    }
    static func motion(reduceMotion: Bool) -> Animation { LTMotion.motion(LTMotion.card, reduceMotion: reduceMotion) }
}

/// ステッカーの 絵(形 + 色 + かたむき)
struct ChatStickerArt: Identifiable, Equatable {
    let id: String
    let shape: PopShape
    let color: Color
    let tilt: Double

    /// 読み上げの 名前
    var label: String {
        switch shape {
        case .heart: LTCopy.s61StickerHeart
        case .star: LTCopy.s61StickerStar
        case .spark: LTCopy.s61StickerSpark
        case .flower: LTCopy.s61StickerFlower
        case .hash: LTCopy.s61StickerHash
        }
    }
}

// MARK: - 吹き出し

/// 吹き出しの 地(中身は 呼ぶ 側)。字の 色も ここで 決める
struct ChatBubble<Content: View>: View {
    let mine: Bool
    var first = true
    var last = true
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .font(LTFont.ui(ChatKit.bodySize, weight: .bold))
            .foregroundStyle(ChatKit.ink(mine: mine))
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(ChatKit.face(mine: mine), in: ChatKit.shape(mine: mine, first: first, last: last))
    }
}

/// 字の 吹き出し。絵文字 だけ(3つまで)は 吹き出し なしで 大きく
struct ChatTextBubble: View {
    let text: String
    let mine: Bool
    var first = true
    var last = true

    var body: some View {
        if ChatRules.isEmojiOnly(text) {
            Text(text).font(LTFont.ui(44, weight: .regular))
        } else {
            ChatBubble(mine: mine, first: first, last: last) {
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// 送った ステッカー(背景 なし ・ 70pt)
struct ChatStickerView: View {
    let id: String
    var size: CGFloat = ChatKit.stickerSize
    var body: some View {
        let art = ChatKit.artOrHash(id)
        PopSticker(shape: art.shape, color: art.color, size: size, tilt: art.tilt)
            .accessibilityElement()
            .accessibilityLabel(art.label)
    }
}

// MARK: - 1行(顔 ・ 名前 ・ 吹き出し ・ リアクション)

/// 1つの 発言の 行。名前は かたまりの 最初、顔は かたまりの 最後(相手 だけ)。
/// `showsFace = false` は 1対1(相手が 1人 なので 顔と 名前を 出さない)
struct ChatMessageRow<Bubble: View>: View {
    let mine: Bool
    var first = true
    var last = true
    var name: String? = nil
    var avatar: LTAvatar? = nil
    var showsFace = true
    var reactions: [ChatKit.Reaction] = []
    var onReactions: (() -> Void)? = nil
    /// 長押しで 重ねに 浮いて いる 間(角の リアクションも かくす ・ 場所は のこす)
    var lifted = false
    @ViewBuilder var bubble: () -> Bubble

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if mine { Spacer(minLength: ChatKit.sideRoom) }
            else if showsFace {
                if last, let avatar { avatar } else { Color.clear.frame(width: ChatKit.avatarSize, height: 1) }
            }
            VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                if first, !mine, showsFace, let name, !name.isEmpty {
                    Text(name).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
                        .lineLimit(1).padding(.horizontal, 6)
                }
                // リアクションは 吹き出しの 上の 角に(上に 場所を とって 置く ・ 角の 丸い 所に 少し かかる だけで 字に かからない)
                bubble()
                    .padding(.top, reactions.isEmpty ? 0 : ChatKit.reactionSize * ChatKit.reactionLift)
                    .overlay(alignment: mine ? .topLeading : .topTrailing) {
                        if !reactions.isEmpty {
                            ChatReactionBadge(reactions: reactions, onTap: onReactions, corner: mine ? .topLeading : .topTrailing)
                                .opacity(lifted ? 0 : 1).allowsHitTesting(!lifted)
                        }
                    }
            }
            if !mine { Spacer(minLength: ChatKit.sideRoom) }
        }
        .padding(.top, ChatKit.gap(first: first))
    }
}

// MARK: - 区切り ・ 時刻 ・ システム ・ 既読 ・ 状態

/// 日の 区切り:「Day 2」(セリフ ・ チャットで セリフは ここ だけ)+ 日付 + 細い 線。day が nil なら 日付 だけ
struct ChatDayDivider: View {
    var day: Int?
    let date: String

    var body: some View {
        HStack(spacing: 10) {
            line
            if let day {
                Text("Day \(day)").font(LTFont.serif(19)).foregroundStyle(LTColor.ink).fixedSize()
            }
            Text(date).font(LTFont.label(12)).foregroundStyle(LTColor.ink2).lineLimit(1).fixedSize()
            line
        }
        .padding(.top, 22).padding(.bottom, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.map { LTCopy.s61ChatDayA11y(n: "\($0)") + LTCopy.s54Sep + date } ?? date)
        .accessibilityAddTraits(.isHeader)
    }

    private var line: some View { Rectangle().fill(LTColor.hairline).frame(height: 1).frame(maxWidth: .infinity) }
}

/// 時刻(15分 あいた 所だけ ・ まんなか)
struct ChatTimeLine: View {
    let text: String
    var body: some View {
        Text(text).font(LTFont.label(12)).foregroundStyle(LTColor.ink2)
            .frame(maxWidth: .infinity).padding(.top, 16).padding(.bottom, 2)
    }
}

/// システムの 1行(「れなが乗りました」など)
struct ChatSystemLine: View {
    let text: String
    var systemImage: String? = nil
    var body: some View {
        HStack(spacing: 6) {
            if let systemImage { Image(systemName: systemImage).font(LTFont.fixed(12, weight: .bold)).accessibilityHidden(true) }
            Text(text).font(LTFont.ui(12, weight: .bold)).multilineTextAlignment(.center)
        }
        .foregroundStyle(LTColor.ink2)
        .frame(maxWidth: .infinity).padding(.vertical, 10)
    }
}

/// 既読:自分の 最後の 吹き出しの 下に 1行(「既読」+ 読んだ 人の 小さな 丸 3つまで)
struct ChatReadLine: View {
    struct Reader: Identifiable { let id: String; let name: String; var image: UIImage? = nil }
    let readers: [Reader]

    var body: some View {
        HStack(spacing: 5) {
            Text(LTCopy.s61ChatRead).font(LTFont.ui(12, weight: .heavy)).foregroundStyle(LTColor.ink2)
            HStack(spacing: -4) {
                ForEach(readers.prefix(3)) { r in
                    LTAvatar(name: r.name, id: r.id, image: r.image, size: 16)
                        .overlay(Circle().strokeBorder(ChatKit.background, lineWidth: 1.5))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.top, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LTCopy.s61ChatReadA11y(names: readers.map(\.name).joined(separator: "、")))
    }
}

/// 自分の 発言の 状態(送信中 ・ 送れなかった)。送れなかった 時は 押すと もう一度
struct ChatStatusLine: View {
    let failed: Bool
    var onRetry: () -> Void = {}

    var body: some View {
        Group {
            if failed {
                Button(action: onRetry) {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.circle.fill").font(LTFont.fixed(13, weight: .bold)).accessibilityHidden(true)
                        Text(LTCopy.s61ChatFailed).font(LTFont.ui(12, weight: .heavy))
                    }
                    .foregroundStyle(LTColor.danger)
                    .frame(minHeight: LTSpacing.minTap).contentShape(Rectangle())
                }
                .buttonStyle(.lt(.button))
            } else {
                Text(LTCopy.s61ChatSending).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

// MARK: - リアクション

/// 吹き出しの 角の 小さな リアクション(ステッカー 3つまで + 2つ 以上で 数の 丸)
struct ChatReactionBadge: View {
    let reactions: [ChatKit.Reaction]
    var onTap: (() -> Void)? = nil

    private var total: Int { reactions.reduce(0) { $0 + $1.count } }

    /// 角(自分 = 左上 ・ 相手 = 右上)。押せる 所を 44pt に ひろげる 時、見た目の 丸は この 角に よせる
    var corner: Alignment = .topTrailing

    var body: some View {
        if let onTap {
            // 段階61 レビュー:押せる 物は Button(ボタンの 読み上げ)+ 押せる 所 44 × 44。見た目の 丸(高さ 26)は 角に よせた まま
            Button(action: onTap) {
                face.frame(minWidth: LTSpacing.minTap, minHeight: LTSpacing.minTap, alignment: corner).contentShape(Rectangle())
            }
            .buttonStyle(.lt(.icon, haptic: nil))     // 触感は ひらいた 時に 1回(.peek)
            .accessibilityLabel(LTCopy.s61ChatReactionsA11y(n: "\(total)"))
            .accessibilityIdentifier("chat.reactions")
        } else {
            face
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(LTCopy.s61ChatReactionsA11y(n: "\(total)"))
        }
    }

    private var face: some View {
        HStack(spacing: -6) {
            ForEach(reactions.prefix(3)) { r in
                let art = ChatKit.artOrHash(r.id)
                PopSticker(shape: art.shape, color: art.color, size: 15, tilt: art.tilt)
            }
            if ChatKit.showsCount(reactions) {
                Text("\(total)").font(LTFont.fixed(12, weight: .heavy)).monospacedDigit().foregroundStyle(LTColor.paperInk)
                    .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                    .background(PopColor.sun, in: Capsule())
                    .padding(.leading, 8)
            }
        }
        .padding(.horizontal, 4)
        .frame(minHeight: ChatKit.reactionSize)
        .background(LTColor.surface4, in: Capsule())
        .overlay(Capsule().strokeBorder(ChatKit.background, lineWidth: 2))
    }
}

/// 長押しの 上に 出る リアクションの 列(ガラス 1枚 ・ 5つ)
struct ChatReactionBar: View {
    var selected: String? = nil
    let onPick: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ChatKit.reactionArts) { art in
                Button { onPick(art.id) } label: {
                    PopSticker(shape: art.shape, color: art.color, size: 24, tilt: art.tilt)
                        .frame(width: LTSpacing.minTap, height: LTSpacing.minTap)
                        .background { if selected == art.id { Circle().fill(LTColor.surface4) } }
                        .contentShape(Circle())
                }
                .buttonStyle(.lt(.icon, haptic: nil))
                .accessibilityLabel(art.label)
                .accessibilityAddTraits(selected == art.id ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 2)
        .ltGlass(in: Capsule(), interactive: true)
    }
}

/// 長押しで 出す 1つの 操作(コピー ・ 取り消す ・ 通報 ・ ブロック)
struct ChatAction: Identifiable {
    let id = UUID()
    let title: String
    let systemImage: String
    var destructive = false
    let run: () -> Void
}

/// 長押しの 重ねの 置き方(段階61 レビュー)。吹き出しは 元の 位置に そのまま 浮く(上に リアクション ・ 下に 操作)。
/// 上下に 入りきらない 時だけ 画面の 中へ ずらす。位置は 元の 吹き出しの 枠(anchor)と はかった 高さ から 出す(決めうちの offset は 使わない)
enum ChatFocusLayout {
    /// リアクション ・ 吹き出し ・ 操作 の 間
    static let spacing: CGFloat = 12
    /// まわりの 暗さ(元の 吹き出しは かくすので 二重に 見えない)
    static let dim: Double = 0.72
    /// 操作の 板の 幅
    static let menuWidth: CGFloat = 236
    /// 画面の 端との あき
    static let margin: CGFloat = 8

    /// かたまり(リアクション + 吹き出し + 操作)の 上の 位置。
    /// - sourceMinY: 元の 吹き出しの 上(nil = わからない → まんなか)
    /// - lead: 吹き出しより 上に ある 物の 高さ(リアクションの 列 + あき)
    static func top(sourceMinY: CGFloat?, lead: CGFloat, stackHeight: CGFloat, containerHeight: CGFloat) -> CGFloat {
        let lowest = max(margin, containerHeight - stackHeight - margin)
        guard let y = sourceMinY else { return max(margin, (containerHeight - stackHeight) / 2) }
        return min(max(y - lead, margin), lowest)
    }

    /// 横の あき(自分 = 右から ・ 相手 = 左から)。元の 吹き出しの 端に そろえ、操作の 板が 画面から 出ない ように
    static func side(sourceEdge: CGFloat?, containerWidth: CGFloat) -> CGFloat {
        let widest = max(margin, containerWidth - menuWidth - margin)
        guard let edge = sourceEdge else { return LTSpacing.gutter }
        return min(max(edge, margin), widest)
    }
}

/// 長押しの 元の 位置を 重ねへ わたす
struct ChatFocusAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

extension View {
    /// 長押しの 元の 吹き出し:位置を 重ねに 知らせ、重ねて いる 間は 元を かくす(下に 透けて 二重に 見せない)
    func chatFocusSource(_ isFocused: Bool) -> some View {
        anchorPreference(key: ChatFocusAnchorKey.self, value: .bounds) { isFocused ? $0 : nil }
            .opacity(isFocused ? 0 : 1)
    }
}

/// 長押し:まわりを 暗く ・ 吹き出しが 元の 位置で 1.04倍に 浮く ・ 上に リアクション ・ 下に 操作。外を 押すと とじる。
/// `source` は `.chatFocusSource` の 位置(`overlayPreferenceValue(ChatFocusAnchorKey.self)` で 受けとる)
struct ChatFocusOverlay<Bubble: View>: View {
    let mine: Bool
    var showsReactions = true
    var selected: String? = nil
    let actions: [ChatAction]
    var source: Anchor<CGRect>? = nil
    let onPick: (String) -> Void
    let onDismiss: () -> Void
    @ViewBuilder var bubble: () -> Bubble
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var barHeight: CGFloat = 0
    @State private var stackHeight: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let src = source.map { proxy[$0] }
            let lead = showsReactions ? barHeight + ChatFocusLayout.spacing : 0
            ZStack(alignment: .top) {
                Color.black.opacity(ChatFocusLayout.dim).ignoresSafeArea()
                    .onTapGesture(perform: onDismiss)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(LTCopy.actionClose)
                stack(width: src?.width)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stackHeight = $0 }
                    .padding(.top, ChatFocusLayout.top(sourceMinY: src?.minY, lead: lead, stackHeight: stackHeight, containerHeight: proxy.size.height))
                    .padding(mine ? .trailing : .leading,
                             ChatFocusLayout.side(sourceEdge: src.map { mine ? proxy.size.width - $0.maxX : $0.minX }, containerWidth: proxy.size.width))
                    .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
                    .opacity(stackHeight > 0 ? 1 : 0)     // はかる 前の 1コマは 出さない
            }
        }
        .transition(.opacity)
    }

    private func stack(width: CGFloat?) -> some View {
        VStack(alignment: mine ? .trailing : .leading, spacing: ChatFocusLayout.spacing) {
            if showsReactions {
                ChatReactionBar(selected: selected, onPick: onPick)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
            }
            bubble()
                .frame(width: width)     // 元と 同じ 幅で 折り返す(形が 変わらない)
                .scaleEffect(reduceMotion ? 1 : 1.04, anchor: mine ? .trailing : .leading)
                .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
                .allowsHitTesting(false)
            if !actions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(actions.enumerated()), id: \.element.id) { i, a in
                        if i > 0 { Rectangle().fill(LTColor.hairline).frame(height: 1) }
                        Button { a.run() } label: {
                            HStack {
                                Text(a.title).font(LTFont.ui(15, weight: .bold))
                                Spacer(minLength: 12)
                                Image(systemName: a.systemImage).font(LTFont.fixed(15, weight: .bold)).accessibilityHidden(true)
                            }
                            .foregroundStyle(a.destructive ? LTColor.danger : LTColor.ink)
                            .padding(.horizontal, 16).frame(minHeight: 48).contentShape(Rectangle())
                        }
                        .buttonStyle(.lt(.button))
                    }
                }
                .frame(width: ChatFocusLayout.menuWidth)
                .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.focus")
    }
}

// MARK: - 吹き出しの 長押し ・ ダブルタップ

/// 段階61 レビュー:吹き出しの 長押し(重ねを ひらく)と ダブルタップ(リアクション)は UIKit の 認識に まかせる。
/// SwiftUI の `onLongPressGesture` は ScrollView の 中で スクロールの 始まりを 遅らせる ことが ある。
/// UIKit の 長押しは 指が 少し(10pt)動くと やめるので、スクロールが そのまま 始まる。ダブルタップは 1回の タップを 待たせる 物が ない。
struct ChatLongPress: UIGestureRecognizerRepresentable {
    var minimumDuration: TimeInterval = ChatKit.longPressDuration
    var action: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let r = UILongPressGestureRecognizer()
        r.minimumPressDuration = minimumDuration
        return r
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        if recognizer.state == .began { action() }
    }
}

struct ChatDoubleTap: UIGestureRecognizerRepresentable {
    var action: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
        let r = UITapGestureRecognizer()
        r.numberOfTapsRequired = 2
        return r
    }

    func handleUIGestureRecognizerAction(_ recognizer: UITapGestureRecognizer, context: Context) {
        if recognizer.state == .ended { action() }
    }
}

extension View {
    /// 吹き出しに 長押し(重ね)と ダブルタップ(リアクション)を つける
    func chatBubbleGestures(onDoubleTap: @escaping () -> Void, onLongPress: @escaping () -> Void) -> some View {
        gesture(ChatDoubleTap(action: onDoubleTap)).gesture(ChatLongPress(action: onLongPress))
    }
}

// MARK: - 写真

/// 写真の チェキ(0° ・ 132pt)+ 上に Trip 色の テープ(nil なら テープ なし)
struct ChatPhotoCheki<Photo: View>: View {
    var caption: String = ""
    var tape: Color? = nil
    /// 段階67:写真の 窓の 比(ChatPhotoAspectS67.frame。ふつうは 4:5 ・ 9:16 の 写真は 9:16)
    var aspect: CGFloat = ChatPhotoAspectS67.standard
    @ViewBuilder var photo: () -> Photo

    var body: some View {
        ChekiFrame(caption: caption, captionSize: 14, tilt: 0, photoAspect: aspect) { photo() }
            .frame(width: ChatKit.photoWidth)
            .overlay(alignment: .top) {
                if let tape { PopTape(color: tape, tilt: -4).alignmentGuide(.top) { $0.height * 0.5 } }
            }
            .padding(.top, tape == nil ? 0 : 10)
    }
}

/// 段階67:チャットの 写真の 窓の 比(幅 / 高さ)。3:4 ・ 4:5 の 写真は 今の まま 4:5 の 窓、
/// それより 縦長(Trip カメラの 9:16)は 写真の 比の 窓に して 上下を 切らない
enum ChatPhotoAspectS67 {
    nonisolated static let standard: CGFloat = 4.0 / 5.0
    /// いちばん 細い 窓(9:16)。これより 細い 写真は 9:16 で 止める
    nonisolated static let tallest: CGFloat = 9.0 / 16.0

    /// 写真の 比 → 窓の 比。2:3 より 縦長の 写真 だけ 写真に 合わせる(わからない 時 ・ 3:4 ・ 4:5 は その 場所の ふつうの 窓 = normal)
    nonisolated static func frame(for photoAspect: CGFloat?, normal: CGFloat = standard) -> CGFloat {
        guard let a = photoAspect, a.isFinite, a > 0, a < 2.0 / 3.0 else { return normal }
        return max(tallest, a)
    }

    /// 写真の 比(向きの 情報も 見る)。画像の 頭 だけ 読む(ひらかない)
    nonisolated static func aspect(of data: Data) -> CGFloat? {
        guard !data.isEmpty, let src = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = (p[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let h = (p[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue, w > 0, h > 0 else { return nil }
        let turned = (5...8).contains((p[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1)
        return CGFloat(turned ? h / w : w / h)
    }

    /// 1度 読んだ 写真の 比(写真の id ごと)。2回目からは 読む 前の 4:5 から 動かない
    @MainActor static var known: [UUID: CGFloat] = [:]
}

/// 段階67:写真の 比を 読んで 中身に 窓の 比を わたす(読む 前は おぼえた 比 か 4:5)
struct ChatPhotoAspectReaderS67<Content: View>: View {
    let id: UUID
    /// 写真の データ(SwiftData の 外部ファイルは 読む 時に だけ 取る)
    let data: () -> Data
    /// その 場所の ふつうの 窓(チェキ ・ 返事 = 4:5 ・ 大きく 見る = 3:4)
    var normal: CGFloat = ChatPhotoAspectS67.standard
    @ViewBuilder var content: (CGFloat) -> Content
    @State private var aspect: CGFloat?

    var body: some View {
        content(ChatPhotoAspectS67.frame(for: aspect ?? ChatPhotoAspectS67.known[id], normal: normal))
            .task(id: id) {
                if let k = ChatPhotoAspectS67.known[id] { aspect = k; return }
                let bytes = data()
                guard let a = await Task.detached(priority: .userInitiated, operation: { ChatPhotoAspectS67.aspect(of: bytes) }).value else { return }
                ChatPhotoAspectS67.known[id] = a
                aspect = a
            }
    }
}

/// 写真が 端末に 無い 時の 小さな 吹き出し(段階61 レビュー)。
/// 写真は 7日で 消え、起動時は 今の Trip の 分だけ 読むので、来ない ことも ある。大きな 灰色の チェキで 画面を うめない。
/// はじめは 写真の 絵 だけ(読みこみ中)→ 5秒(`LoadingRulesV171.timeout`)で 来なければ、または つながって いなければ すぐ「この写真は見られません」。
/// あとから 写真が 来れば 呼ぶ 側が チェキに 切りかえる
struct ChatPhotoPlaceholder: View {
    let mine: Bool
    var first = true
    var last = true
    /// メッセージの id(「見られません」に なった 物を おぼえ、長押しの 重ねでも 同じ 形に する)
    var messageID: String? = nil
    /// 写真が 来る 見こみが ある か(つながって いる)。false なら はじめから「見られません」
    var mayArrive: Bool = ConnectivityMonitor.shared.isOnline
    @State private var phase: LoadingRulesV171.Phase = .loading

    /// 5秒 待っても 来なかった メッセージ(アプリを 開いて いる 間 だけ)
    @MainActor static var goneIDs: Set<String> = []

    var body: some View {
        let gone = phase == .failed || !mayArrive || messageID.map { Self.goneIDs.contains($0) } == true
        ChatBubble(mine: mine, first: first, last: last) {
            HStack(spacing: 8) {
                Image(systemName: gone ? "photo.badge.exclamationmark" : "photo").font(LTFont.fixed(15, weight: .bold)).accessibilityHidden(true)
                // 読みこみ中は 字を 出さない(形 だけ ・「写真」と 書いた 字の 吹き出しに しない)
                if gone { Text(LTCopy.s61ChatPhotoGone).lineLimit(1).minimumScaleFactor(0.85) }
            }
            .opacity(gone ? 1 : 0.6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(gone ? LTCopy.s61ChatPhotoGone : LTCopy.s61ChatPhotoLoadingA11y)
        .accessibilityIdentifier(gone ? "chat.photoGone" : "chat.photoLoading")
        .task {
            guard mayArrive, phase == .loading, messageID.map({ Self.goneIDs.contains($0) }) != true else { return }
            try? await Task.sleep(for: .seconds(LoadingRulesV171.timeout))
            guard !Task.isCancelled else { return }
            phase = .failed
            if let messageID { Self.goneIDs.insert(messageID) }
        }
    }
}

// MARK: - 入力

/// 入力の 横の 丸い ボタン(+ ・ ステッカー)
struct ChatInputButton {
    let systemImage: String
    let label: String
    var on = false
    let action: () -> Void
}

/// 入力の 形(えらぶ 画面 だけ 変える ・ ふつうは `.standard`)
enum ChatInputStyle {
    /// ガラスの カプセル 1本。送る ↑ は カプセルの 中(字が ある 時だけ)
    case standard
    /// 1対1:暗い カプセル + 外の 右に 大きな 丸い 送る(いつも ある。字が ない 間は 暗い 丸で 押せない)
    case roundSend
}

private struct ChatInputStyleKey: EnvironmentKey { static let defaultValue = ChatInputStyle.standard }
extension EnvironmentValues {
    var chatInputStyle: ChatInputStyle {
        get { self[ChatInputStyleKey.self] }
        set { self[ChatInputStyleKey.self] = newValue }
    }
}

/// 入力:左に + (ガラスの 丸)・ ガラスの カプセル 1本(入力 + ステッカー + 字が ある 時だけ ライムの ↑)。
/// `.environment(\.chatInputStyle, .roundSend)` で 1対1 の 形(暗い カプセル + 右に 大きな 丸い 送る)。
/// 段階82:`photo` を わたすと 左に 写真の 丸(えらんだ 写真の Data を 返す)。
/// 送る 前に 日本語入力の 変換中の 字を 確定し、値が 空に なったら 欄も かならず 空に する(ChatIME ・ 送った 字が のこらない)
struct ChatInputBar: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    var canSend: Bool
    var sending = false
    var plus: ChatInputButton? = nil
    var sticker: ChatInputButton? = nil
    /// 段階82:写真を 送る(nil = 丸を 出さない)
    var photo: ((Data) -> Void)? = nil
    /// 段階91:入力の 中の うすい 字(nil = 「メッセージ」)
    var placeholder: String? = nil
    let onSend: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.chatInputStyle) private var style

    private var round: Bool { style == .roundSend }

    var body: some View {
        HStack(alignment: .bottom, spacing: round ? 10 : 8) {
            if let plus {
                LTCircleButton(systemImage: plus.on ? "xmark" : plus.systemImage, label: plus.label, style: .glass, size: 44, action: plus.action)
                    .accessibilityIdentifier("chat.plus")
            }
            if let photo {
                ChatPhotoPickerButton(solid: round, onPick: photo)
                    .frame(height: round ? ChatKit.roundSendSize : ChatKit.inputHeight)
            }
            capsule
            if round { roundSend }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .animation(LTMotion.motion(LTMotion.tap, reduceMotion: reduceMotion), value: canSend || sending)
        .onChange(of: text) { _, new in ChatIME.syncCleared(new, focused: focused.wrappedValue) }     // 段階82:値が 空 → 欄も 空
    }

    /// 段階82:送る(変換中の 字を 確定してから)
    private func send() {
        ChatIME.commitBeforeSend(text: $text, focused: focused.wrappedValue)
        onSend()
    }

    /// 送る ↑ の 中身(送って いる 間は 回る)
    private func sendGlyph(_ size: CGFloat) -> some View {
        ZStack {
            if sending { ProgressView().controlSize(.small).tint(LTColor.limeInk) }
            else { Image(systemName: "arrow.up").font(LTFont.fixed(size, weight: .black)).foregroundStyle(LTColor.limeInk) }
        }
    }

    /// 送る ボタン(ライムの 丸 ・ ライムは ここ 1か所)。face = 見た目の 丸
    private func sendButton(face: CGFloat, glyph: CGFloat) -> some View {
        Button(action: send) {
            sendGlyph(glyph)
                .frame(width: face, height: face).background(LTColor.lime, in: Circle())
                .frame(width: max(face, ChatKit.sendHit), height: max(face, ChatKit.sendHit)).contentShape(Circle())
        }
        .buttonStyle(.lt(.icon, haptic: nil))     // 触感は 送れた 時に 1回(画面が 鳴らす)
        .disabled(sending)
        .accessibilityLabel(LTCopy.s51DmSendA11y)
        .accessibilityIdentifier("chat.send")
        .transition(reduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity))
    }

    /// 1対1:外の 右の 大きな 丸。字が ない 間は 暗い 丸(押すと 入力へ ・ 読み上げない)
    @ViewBuilder private var roundSend: some View {
        if canSend || sending {
            sendButton(face: ChatKit.roundSendSize, glyph: 20)
        } else {
            Image(systemName: "arrow.up").font(LTFont.fixed(20, weight: .black)).foregroundStyle(LTColor.ink3)
                .frame(width: ChatKit.roundSendSize, height: ChatKit.roundSendSize)
                .background(LTColor.surface3, in: Circle())
                .contentShape(Circle())
                .onTapGesture { focused.wrappedValue = true }
                .accessibilityHidden(true)
                .accessibilityIdentifier("chat.sendIdle")
                .transition(.opacity)
        }
    }

    private var capsule: some View {
            HStack(spacing: 2) {
                TextField("", text: $text, prompt: Text(placeholder ?? LTCopy.s61ChatPlaceholder).foregroundColor(LTColor.ink2))
                    .font(LTFont.ui(ChatKit.bodySize, weight: .bold)).foregroundStyle(LTColor.ink).tint(LTColor.lime)
                    .focused(focused).submitLabel(.send).onSubmit(send)
                    .padding(.leading, 16).frame(maxWidth: .infinity, minHeight: ChatKit.inputHeight)
                    .accessibilityIdentifier("chat.input")
                if let sticker {
                    Button(action: sticker.action) {
                        Image(systemName: sticker.on ? "keyboard" : sticker.systemImage)
                            .font(LTFont.fixed(18, weight: .bold)).foregroundStyle(sticker.on ? LTColor.ink : LTColor.ink2)
                            .frame(width: LTSpacing.minTap, height: LTSpacing.minTap).contentShape(Circle())
                    }
                    .buttonStyle(.lt(.icon))
                    .accessibilityLabel(sticker.label)
                    .accessibilityIdentifier("chat.sticker")
                }
                if !round, canSend || sending {
                    sendButton(face: ChatKit.sendFace, glyph: 16)
                }
            }
            .padding(.trailing, round ? 6 : 2)
            .frame(minHeight: round ? ChatKit.roundSendSize : ChatKit.inputHeight)
            .contentShape(Capsule())
            .onTapGesture { focused.wrappedValue = true }     // カプセルの どこを 押しても 入力へ(押せる 所 = 高さ 48)
            .modifier(ChatInputFace(round: round))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chat.inputBar")
    }
}

/// 入力の カプセルの 地(ふつう = ガラス ・ 1対1 = 暗い 面 + 細い ふち)
private struct ChatInputFace: ViewModifier {
    let round: Bool
    func body(content: Content) -> some View {
        if round {
            content.background(LTColor.surface3, in: Capsule()).overlay(Capsule().strokeBorder(LTColor.hairline, lineWidth: 1))
        } else {
            content.ltGlass(in: Capsule())
        }
    }
}

// MARK: - オフライン

/// つながって いない 時だけ 上に 細い 帯 1本(ConnectivityMonitor を 見る)
struct ChatOfflineBar: View {
    /// DEBUG の 見本で 帯を 出す
    var force = false
    @State private var online = ConnectivityMonitor.shared.isOnline

    var body: some View {
        Group {
            if force || !online {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.slash").font(LTFont.fixed(12, weight: .bold)).accessibilityHidden(true)
                    Text(LTCopy.s61ChatOffline).font(LTFont.ui(13, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.85)
                }
                .foregroundStyle(LTColor.ink)
                .padding(.horizontal, 14).frame(minHeight: 32)
                .background(LTColor.surface3, in: Capsule())
                .padding(.vertical, 6)
                .transition(.opacity)
                .accessibilityIdentifier("chat.offline")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: ConnectivityMonitor.changed)) { note in
            if let v = note.userInfo?["online"] as? Bool { online = v }
        }
    }
}

// MARK: - 下の 入力の 置き場

extension View {
    /// 入力を 下に 置く。iOS 26 は システムの バー(`safeAreaBar` ・ 中身が バーの 下で やわらかく 消える)、それ より 前は 地の 色の 帯
    @ViewBuilder func chatBottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(iOS 26.0, *) {
            self.safeAreaBar(edge: .bottom, spacing: 0, content: bar).scrollEdgeEffectStyle(.soft, for: .bottom)
        } else {
            self.safeAreaInset(edge: .bottom, spacing: 0) { bar().background(ChatKit.background.opacity(0.94).ignoresSafeArea(edges: .bottom)) }
        }
    }
}
