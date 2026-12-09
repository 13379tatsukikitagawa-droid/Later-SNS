import SwiftUI

// v94 B-3:ID の 入力欄(共通部品)。入力中 → たしかめて います… / つかえる ✓ / つかわれて います + 候補 / きまり違反。
// 高さ 56 ・ 角丸 18 ・ 左に ライムの @ ・ 字は Space Mono 19 太。

struct HandleField: View {
    @Binding var text: String
    var ownerKey: String
    var suggestions: [String] = []
    var autofocus = false
    /// v144 F5:状態を 右に 短い 言葉で(使える / 使われてる / 3文字から / 「.」は間だけ)。下の 説明の 行は 出さない
    var shortStatus = false
    /// F-A-08:入力欄の すぐ 下に いつも 出す 説明(キーボードが 出て いても 消さない)
    var hint: String? = nil
    /// 段階77:はじめの ID を えらんで いる 間(空の 欄の 右に「…」)
    var preparing = false
    var onResult: (HandleService.Availability) -> Void = { _ in }

    @State private var state: HandleService.Availability = .unknown
    @State private var checking = false
    @State private var task: Task<Void, Never>?
    @State private var altChips: [String] = []
    /// 段階77:候補を たしかめる 処理(打ちなおしたら 止める)
    @State private var altTask: Task<Void, Never>?
    /// F-A-08:たしかめに 行って 答えが 来なかった(電波なし)。はじめの .unknown(まだ 何も して いない)と 分ける
    @State private var offline = false
    @FocusState private var focus: Bool
    private let lime = HV.lime, red = LTColor.danger

    private var showsAltChips: Bool { if case .taken = state { return !altChips.isEmpty }; return false }
    private var bad: Bool { if case .taken = state { return true }; if case .invalid = state { return !text.isEmpty }; return false }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("@").font(Typo.ui(800, 20)).foregroundStyle(lime)
                TextField("", text: $text, prompt: Text("your_id").foregroundColor(LTColor.ink2))
                    .font(Typo.label(19)).foregroundStyle(.white).tint(lime).focused($focus)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable).submitLabel(.done)
                    .onChange(of: text) { _, v in
                        let n = HandleRules.normalize(v)
                        if n != v { text = n; return }
                        if n.count > HandleRules.maxLength { text = String(n.prefix(HandleRules.maxLength)); return }
                        schedule(n)
                    }
                trailing
            }
            .padding(.horizontal, 16).frame(height: 56)
            .background(Color(hex: "1C1C1F"), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(bad ? red : (focus ? lime.opacity(0.65) : .white.opacity(0.08)), lineWidth: 1.5))
            if let hint, !showsAltChips {                                                   // 候補の 列が 出る 時は「使われてる」が 説明に なる(下の 部品を 押し下げない)
                Text(hint).font(Typo.ui(600, 12.5)).foregroundStyle(LTColor.ink2).lineLimit(2).minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true).padding(.leading, 4)
            }
            if !shortStatus { statusLine }
            if showsAltChips {
                HStack(spacing: 8) {
                    ForEach(altChips, id: \.self) { c in
                        // 段階77:候補は 1行(長い ID は 少し 縮める ・ 2行に 折らない)
                        Button { Haptics.play(.tick); text = c } label: { Text(shortStatus ? "@\(c)" : c).font(Typo.label(12)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(lime).padding(.horizontal, 12).frame(minHeight: 44).background(lime.opacity(0.10), in: Capsule()) }.buttonStyle(.ltPlain)
                    }
                }.transition(.opacity)
            }
        }
        .onAppear { if autofocus { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { focus = true } }; if !text.isEmpty { schedule(text) } }
        .onDisappear { task?.cancel(); altTask?.cancel() }
    }

    @ViewBuilder private var trailing: some View {
        if shortStatus { shortLabel }
        else if checking { ProgressView().tint(lime) }
        else {
            switch state {
            case .ok, .mine: Image(systemName: "checkmark").font(.system(size: 15, weight: .black)).foregroundStyle(HV.ink).frame(width: 26, height: 26).background(lime, in: Circle())
            case .taken: Text("!").font(Typo.ui(900, 15)).foregroundStyle(.white).frame(width: 26, height: 26).background(red, in: Circle())
            case .invalid: if !text.isEmpty { Text("!").font(Typo.ui(900, 15)).foregroundStyle(.white).frame(width: 26, height: 26).background(red, in: Circle()) }
            case .unknown: EmptyView()
            }
        }
    }

    /// v144 F5:右に 出す 短い 状態
    @ViewBuilder private var shortLabel: some View {
        if checking || (preparing && text.isEmpty) { Text("…").font(Typo.ui(800, 14)).foregroundStyle(LTColor.ink2) }
        else {
            switch state {
            case .ok, .mine: Text("使える").font(Typo.ui(800, 14)).foregroundStyle(lime)
            case .taken: Text("使われてる").font(Typo.ui(800, 14)).foregroundStyle(red)
            case .invalid(let p):
                if text.isEmpty { EmptyView() }
                else { Text(Self.short(p)).font(Typo.ui(800, 13)).foregroundStyle(.white.opacity(0.6)) }
            case .unknown:
                // F-A-08:電波が ない 時は 空に しない。押すと もう一度 たしかめる
                if offline {
                    Button { Haptics.play(.tick); schedule(HandleRules.normalize(text)) } label: {
                        Text(LTCopy.handleOffline).font(Typo.ui(800, 13)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 44)
                    }.buttonStyle(.ltPlain).layoutPriority(1)
                } else { EmptyView() }
            }
        }
    }

    /// F-A-08:たしかめた 結果を VoiceOver で 1回 読む 文(入力の とちゅうの きまり違反は 読まない)
    static func resultSpoken(_ r: HandleService.Availability, text: String) -> String? {
        switch r {
        case .ok, .mine: return String(localized: "@\(text)はつかえます")
        case .taken: return String(localized: "@\(text)は、もうつかわれています")
        case .invalid: return nil
        case .unknown: return LTCopy.handleOffline
        }
    }

    static func short(_ p: HandleRules.Problem) -> String {
        switch p {
        case .tooShort: return String(localized: "\(HandleRules.minLength)文字から")
        case .dotEdge, .doubleDot: return String(localized: "「.」は間だけ")
        default: return String(localized: "使えない")
        }
    }

    /// F-G-08:先へ 進めない 時に 読み上げる 理由(ゆれ と 振動 だけに しない)
    static func blockedReason(_ state: HandleService.Availability, text: String) -> String {
        switch state {
        case .ok, .mine: return String(localized: "たしかめています")
        case .taken: return String(localized: "@\(text)は、もうつかわれています")
        case .invalid(let p): return text.isEmpty ? String(localized: "IDを入れてください") : p.message
        case .unknown: return LTCopy.handleOffline
        }
    }

    @ViewBuilder private var statusLine: some View {
        Group {
            if checking { Text("たしかめています…").foregroundStyle(LTColor.ink2) }
            else {
                switch state {
                case .ok, .mine: Text("@\(text)はつかえます").foregroundStyle(lime)
                case .taken: Text("もうつかわれています").foregroundStyle(red)
                case .invalid(let p): if text.isEmpty { Text("英小文字・数字・ _・. ／ \(HandleRules.minLength)〜\(HandleRules.maxLength)文字").foregroundStyle(LTColor.ink2) } else { Text(p.message).foregroundStyle(red) }
                case .unknown:
                    // 段階77:時間切れ ・ 電波なしは 押すと もう一度 たしかめる(shortStatus の 右の 字と 同じ)
                    if offline {
                        Button { Haptics.play(.tick); schedule(HandleRules.normalize(text)) } label: {
                            Text(LTCopy.handleOffline).foregroundStyle(LTColor.ink2).frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.ltPlain)
                    } else { EmptyView() }
                }
            }
        }.font(Typo.ui(600, 13)).padding(.leading, 4)
    }

    /// 段階77:使われて いた 時の 候補。名前の 頭から 作り(打った ID に 数を 足さない)、いっしょに たしかめて 使える 物 だけ 3つまで
    private func findAlternatives(for h: String) {
        altTask?.cancel()
        let pool = HandleRules.alternatives(taken: h, nameSuggestions: suggestions)
        altTask = Task {
            let free = await HandleService.freeAmong(pool, ownerKey: ownerKey, limit: 3)
            if Task.isCancelled || HandleRules.normalize(text) != h { return }
            withAnimation(.easeOut(duration: 0.2)) { altChips = free }
        }
    }

    /// 0.35秒 まって から たしかめる
    private func schedule(_ h: String) {
        task?.cancel()
        altTask?.cancel(); altChips = []
        offline = false
        if let p = HandleRules.validate(h) { checking = false; state = .invalid(p); onResult(state); return }
        checking = true
        task = Task {
            try? await Task.sleep(for: .milliseconds(350))
            if Task.isCancelled { return }
            let r = await HandleService.check(h, ownerKey: ownerKey)
            if Task.isCancelled || HandleRules.normalize(text) != h { return }
            await MainActor.run {
                checking = false
                withAnimation(.easeOut(duration: 0.2)) { state = r; offline = (r == .unknown) }
                // F-A-08:たしかめ おわった 結果ごとに 1回 読む(入力の とちゅうで 取り消した 分は ここに 来ない)
                if UIAccessibility.isVoiceOverRunning, let line = Self.resultSpoken(r, text: h) { AccessibilityNotification.Announcement(line).post() }
                if r == .ok || r == .mine { Haptics.play(.tick) } else if r == .taken { Haptics.play(.warn) }
                if r == .taken { findAlternatives(for: h) }
                onResult(r)
            }
        }
    }
}
