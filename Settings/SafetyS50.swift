import SwiftData
import SwiftUI
import UIKit

// 段階50(審査の 穴 ・ アプリ):
//  ・ブロック(1か所)と「ブロックした人」の 一覧 ・ 解除(API モードは GET /v1/blocks ・ DELETE /v1/blocks/:uid)
//  ・問い合わせ(設定 > サポート → 1枚の シート → POST /v1/support {kind, body, appVersion})
//  ・公開に する 時の 生まれ年(1回 だけ ・ 18歳 以上と 確かめられる 人 だけ 公開に できる ・ サーバーにも 送る)
// 色は LTColor ・ 字は LTCopy ・ 押せる 物は 44pt 以上。

// MARK: - ブロック

enum BlockActionS50 {
    /// ブロックする(API モードは lattag-server ・ それ以外は CloudKit の 自分の DB)。送れたら true
    static func block(uid: String, name: String, modelContext: ModelContext) async -> Bool {
        guard !uid.isEmpty else { return false }
        if LattagFriends.on {
            guard await LattagFriends.block(uid: uid) else { return false }
            await FriendFeedStore.shared.refresh("ブロック")
            return true
        }
        return (try? await ModerationService.blockUser(cloudKitUserRecordName: uid, displayName: name, modelContext: modelContext)) != nil
    }
}

/// 「ブロックした人」の 1行
struct BlockedRowS50: Identifiable, Equatable {
    let id: String
    var name: String
    var handle: String?
    var avatarUrl: String?
    /// CloudKit(古い 道)の 記録名。API モードは nil
    var localRecord: String?

    static func from(_ u: LattagFriends.User) -> BlockedRowS50 { .init(id: u.uid, name: u.name, handle: u.handle.isEmpty ? nil : u.handle, avatarUrl: u.avatarUrl) }
    var shownName: String { name.trimmingCharacters(in: .whitespaces).isEmpty ? LTCopy.s50BlockedSomeone : name }
}

enum BlockedListRulesS50 {
    enum Phase: Equatable { case loading, failed, list([BlockedRowS50]) }
    /// 段階66:行の 左右の あき(カードの 中)と 区切り線の 左はし(丸の 右から = あき + 丸 44 + すきま 12)
    static let rowPadding: CGFloat = 16
    static var separatorInset: CGFloat { rowPadding + PersonRowRules.avatarSize + LTSpacing.m }
    /// 読めた 一覧から 解除した 人を のぞく
    static func removing(_ id: String, from phase: Phase) -> Phase {
        guard case .list(let rows) = phase else { return phase }
        return .list(rows.filter { $0.id != id })
    }
}

/// ブロックした人(設定 > ブロックした人)。API モードは サーバーの 一覧、それ以外は 端末の BlockedUser
struct BlockedListS50: View {
    var onClose: () -> Void
    /// サーバーの 一覧(DEBUG の 見本で 入れかえる)
    var load: () async -> [BlockedRowS50]? = { await LattagFriends.blocked()?.map(BlockedRowS50.from) }
    var unblock: (String) async -> Bool = { await LattagFriends.unblock(uid: $0) }
    var usesServer = SocialBackend.isAPI

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BlockedUser.createdAt, order: .reverse) private var local: [BlockedUser]
    @State private var phase: BlockedListRulesS50.Phase = .loading
    @State private var confirming: BlockedRowS50?
    @State private var busy: Set<String> = []
    @State private var toast = LTToastCenter()
    @State private var attempt = 0

    private var rows: [BlockedRowS50]? {
        if !usesServer { return local.map { BlockedRowS50(id: $0.blockedCloudKitUserRecordName, name: $0.displayName ?? "", localRecord: $0.ckRecordName ?? $0.blockedCloudKitUserRecordName) } }
        if case .list(let r) = phase { return r }
        return nil
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                // 段階66:設定 ・ Help と 同じ 頭(題 + とじるは 部品)
                HStack(alignment: .center) {
                    DisplayTitle(text: "Blocked", size: 52)
                    Spacer()
                    LTCloseButton { onClose() }
                }.padding(.top, 20)
                Text(LTCopy.s50BlockedTitle).font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink2).accessibilityAddTraits(.isHeader)
                content.padding(.top, 6)
            }
            .padding(.horizontal, 16).padding(.bottom, 30)
        }
        .ltToastHost(.underBar, center: toast)
        .background(LTColor.sheet.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task(id: attempt) { await reload() }
        .confirmationDialog(LTCopy.s50BlockedConfirmTitle(name: confirming?.shownName ?? ""), isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }), titleVisibility: .visible) {
            Button(LTCopy.s50BlockedUnblock, role: .destructive) { if let r = confirming { doUnblock(r) }; confirming = nil }
            Button("やめる", role: .cancel) { confirming = nil }
        } message: { Text(LTCopy.s50BlockedConfirmBody) }
    }

    /// 段階66:空 ・ 読みこみ ・ 失敗は 部品(LTEmpty ・ LTLoading ・ LTErrorRow)。行は 人の 行(PersonRow)と 同じ 形
    @ViewBuilder private var content: some View {
        if let rows {
            if rows.isEmpty {
                LTEmpty(text: LTCopy.s50BlockedEmpty, systemImage: "hand.raised")
                    .accessibilityIdentifier("blocked.empty")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                        if i > 0 { Rectangle().fill(LTColor.hairline).frame(height: 1).padding(.leading, BlockedListRulesS50.separatorInset) }
                        row(r)
                    }
                }
                .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: LTRadius.card, style: .continuous).strokeBorder(LTColor.hairline, lineWidth: 1))
            }
        } else if phase == .failed {
            LTErrorRow(title: LTCopy.s50BlockedLoadFailed) { phase = .loading; attempt += 1 }
        } else {
            LTLoading(rows: 2, onBack: nil) { attempt += 1 }
        }
    }

    private func row(_ r: BlockedRowS50) -> some View {
        BlockedPersonRowS50(row: r) {
            Button { LTHaptics.play(.warning); confirming = r } label: {
                PersonRowActionLabel(title: LTCopy.s50BlockedUnblock, kind: .gray, busy: busy.contains(r.id))
            }
            .buttonStyle(.lt(.button, haptic: nil)).disabled(busy.contains(r.id))
            .accessibilityLabel(LTCopy.s50BlockedUnblockA11y(name: r.shownName))
        }
        .padding(.horizontal, BlockedListRulesS50.rowPadding)
    }

    private func reload() async {
        guard usesServer else { return }
        if let list = await load() { phase = .list(list) } else if case .list = phase {} else { phase = .failed }
    }

    private func doUnblock(_ r: BlockedRowS50) {
        guard !busy.contains(r.id) else { return }
        busy.insert(r.id)
        Task { @MainActor in
            let ok: Bool
            if usesServer { ok = await unblock(r.id) }
            else if let u = local.first(where: { $0.blockedCloudKitUserRecordName == r.id }) { await ModerationService.unblockUser(u, modelContext: modelContext); ok = true }
            else { ok = false }
            busy.remove(r.id)
            if ok {
                LTHaptics.play(.success)
                withAnimation(.easeOut(duration: 0.2)) { phase = BlockedListRulesS50.removing(r.id, from: phase) }
                toast.show(LTCopy.s50BlockedUnblocked(name: r.shownName), kind: .success)
                if usesServer { await FriendFeedStore.shared.refresh("ブロックを解除") }
            } else {
                LTHaptics.play(.warning)
                toast.show(LTCopy.s50BlockedFailed, kind: .error, button: LTToastButton(label: LTCopy.actionRetry) { doUnblock(r) })
            }
        }
    }
}

/// 段階66:ブロックした 人の 1行 = 人の 行(PersonRow:丸 44 ・ 名前 16 ・ @ID)+ 右に［解除］。写真は あとから 読む
private struct BlockedPersonRowS50<Trailing: View>: View {
    let row: BlockedRowS50
    @ViewBuilder var trailing: () -> Trailing
    @State private var image: UIImage?
    var body: some View {
        PersonRow(name: row.shownName, id: row.id, image: image, sub: row.handle.map { "@\($0)" }, trailing: trailing)
            .task(id: row.avatarUrl ?? "") {
                guard image == nil, let s = row.avatarUrl, let u = URL(string: s) else { return }
                image = await FeedImageCache.fetch(key: "a-\(row.id)-\(String(u.path.utf8.reduce(5381 as UInt64) { ($0 << 5) &+ $0 &+ UInt64($1) }, radix: 36))", url: u)
            }
    }
}

// MARK: - 問い合わせ

/// 問い合わせの 種類(サーバーの `kind` ・ s52 の support.ts の SUPPORT_KINDS と 同じ 名前 ・ 同じ 順。ちがう 名前は 400 で 送れない)
enum ContactKindS50: String, CaseIterable, Identifiable {
    case bug, account, safety, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .bug: LTCopy.s50ContactKindBug
        case .account: LTCopy.s50ContactKindAccount
        case .safety: LTCopy.s50ContactKindSafety
        case .other: LTCopy.s50ContactKindOther
        }
    }
}

enum ContactRulesS50 {
    /// 本文の 上限(UTF-16 で 数える。s52 の サーバーは 2000字(コードポイント)・ zod は UTF-16 で 4000 まで なので、1000 なら どちらにも 入る)
    static let bodyMax = 1000

    static func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    static func canSend(_ text: String) -> Bool { !trimmed(text).isEmpty }

    /// `POST /v1/support` の 本文(本文は 前後の 空白を とり UTF-16 で 1000 まで ・ 版は サーバーの 名前 `app_version`)
    static func body(kind: ContactKindS50, text: String, appVersion: String) -> [String: Any] {
        ["kind": kind.rawValue, "body": TextLimitS50.clip(trimmed(text), utf16Max: bodyMax), "app_version": appVersion]
    }

    /// 「1.0 (12)」(設定の いちばん 下と 同じ 形)
    static func appVersion(_ info: [String: Any]? = Bundle.main.infoDictionary) -> String {
        let v = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = info?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    static func send(kind: ContactKindS50, text: String) async -> ReportRulesS50.Sent {
        do { _ = try await LattagAPI.call("POST", "/v1/support", json: body(kind: kind, text: text, appVersion: appVersion())) }
        catch let f as LattagAPI.Failure { return ReportRulesS50.sent(failedStatus: f.status) }
        catch { return .failed }
        return .sent
    }
}

/// 問い合わせの シート(種類 + 本文 + 送る)。送れたら 閉じて 呼んだ 側が トースト ・ 失敗は ここで トーストと「もう一度」
struct ContactSheetS50: View {
    var onSent: () -> Void
    var send: (ContactKindS50, String) async -> ReportRulesS50.Sent = { await ContactRulesS50.send(kind: $0, text: $1) }

    @Environment(\.dismiss) private var dismiss
    @State private var kind: ContactKindS50 = .bug
    @State private var text = ""
    @State private var busy = false
    @State private var toast = LTToastCenter()
    @FocusState private var focused: Bool

    private let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 段階66:頭は ほかの シートと 同じ 部品(題 + 1行 + 右上の とじる)
            LTSheetHeader(title: LTCopy.s50ContactTitle, subtitle: LTCopy.s50ContactLead) { dismiss() }
                .disabled(busy)
            form.padding(.horizontal, LTSpacing.l)
        }
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ltToastHost(.underBar, center: toast)
        .ltSheet(allowsLarge: true)
        .interactiveDismissDisabled(busy || ContactRulesS50.canSend(text))      // 書いた 文を うっかり 消さない(× で 閉じる)
        .preferredColorScheme(.dark)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(LTCopy.s50ContactKindHead).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.top, 18).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: cols, spacing: 8) { ForEach(ContactKindS50.allCases) { kindChip($0) } }
            TextField(LTCopy.s50ContactPlaceholder, text: $text, axis: .vertical)
                .font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink)
                .lineLimit(5...9).focused($focused)
                .padding(.horizontal, 16).padding(.vertical, 14)
                .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .onChange(of: text) { _, v in if TextLimitS50.count(v) > ContactRulesS50.bodyMax { text = TextLimitS50.clip(v, utf16Max: ContactRulesS50.bodyMax) } }
                .padding(.top, 14)
                .accessibilityIdentifier("contact.body")
            Text("\(TextLimitS50.count(text))/\(ContactRulesS50.bodyMax)").font(LTFont.label(12)).foregroundStyle(LTColor.ink2)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 6).accessibilityHidden(true)
            // 段階66:主ボタンは 部品。書く までは 灰(うすい ライムに しない)
            Button { submit() } label: {
                Text(LTCopy.s50ContactSend).opacity(busy ? 0 : 1)
                    .overlay { if busy { ProgressView().controlSize(.small).tint(LTColor.limeInk) } }
            }
            .buttonStyle(PrimaryButtonStyle(kind: .lime(if: ContactRulesS50.canSend(text)), haptic: nil))
            .disabled(!ContactRulesS50.canSend(text) || busy).padding(.top, 12)
            .accessibilityIdentifier("contact.send")
        }
    }

    private func kindChip(_ k: ContactKindS50) -> some View {
        let on = kind == k
        return Button { Haptics.play(.tick); kind = k } label: {
            Text(k.label).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(on ? LTColor.bg : LTColor.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity).frame(height: 44)
                .background(on ? LTColor.ink : LTColor.surface2, in: Capsule())
                .overlay(Capsule().strokeBorder(on ? Color.clear : LTColor.hairline2, lineWidth: 1))
        }
        .buttonStyle(.lt(.button, haptic: nil))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("contact.kind.\(k.rawValue)")
    }

    private func submit() {
        guard ContactRulesS50.canSend(text), !busy else { return }
        focused = false
        busy = true
        Task { @MainActor in
            let r = await send(kind, text)
            busy = false
            switch r {
            case .sent:
                Haptics.play(.success)
                dismiss()
                onSent()
            case .limited:
                Haptics.play(.warn); toast.show(LTCopy.publicRateLimited, kind: .error)
            case .failed:
                Haptics.play(.warn)
                toast.show(LTCopy.s50ContactFailed, kind: .error, button: LTToastButton(label: LTCopy.actionRetry) { submit() })
            }
        }
    }
}

// MARK: - 生まれ年(公開に する 時 だけ)

/// 公開に する 前に 生まれ年を 1回 だけ 聞く。端末に 人ごと(firebaseUID)に のこす(聞きなおさない ため の 控え)。
/// サーバーへは 公開に する たびに `PUT /v1/me/visibility {visibility, birth_year}` で いっしょに 送る(「送った」印を 持たない
/// ので、サーバーが 受けとらなかった 時も 次の 回に また 送られる)。サーバーに ある 年が 正しい:端末に 無い ・ 18歳 未満の 時は
/// `GET /v1/me` の birthYear を 先に 見る(入れなおし ・ 運営が 問い合わせで 直した 年も ここで 入る)。
/// 生まれ年 だけ では 誕生日が まだか 分からない ので、低い ほう(その 年の 誕生日が まだ)で 18歳 以上と 確かめられる 人 だけ 公開に できる
enum AgeGateS50 {
    static let adultAge = 18
    /// 日本の 年(9:00 の きまりと 同じ 時間帯)
    static var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .current; return c }

    static func yearKey(uid: String) -> String { "lattag.birthYear.v1.\(uid)" }
    static func sentKey(uid: String) -> String { "lattag.birthYearSent.v1.\(uid)" }
    static var uid: String { UserDefaults.standard.string(forKey: "firebaseUID") ?? "" }

    static func year(uid: String = uid, defaults: UserDefaults = .standard) -> Int? {
        let y = defaults.integer(forKey: yearKey(uid: uid))
        return y > 0 ? y : nil
    }
    static func save(_ year: Int, uid: String = uid, defaults: UserDefaults = .standard) {
        defaults.set(year, forKey: yearKey(uid: uid))
    }
    /// 退会の 時に 消す(前の 版の「送った」印も)
    static func clear(uid: String = uid, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: yearKey(uid: uid)); defaults.removeObject(forKey: sentKey(uid: uid))
    }

    /// 確実に 18歳 以上か(今年の 誕生日が まだ でも 18歳 以上)
    static func isAdult(birthYear: Int, now: Date = Date()) -> Bool {
        let y = calendar.component(.year, from: now)
        return y - birthYear - 1 >= adultAge
    }

    /// 選べる 年(新しい 順 ・ 100年 前まで)
    static func years(now: Date = Date()) -> [Int] {
        let y = calendar.component(.year, from: now)
        return Array(stride(from: y, through: y - 100, by: -1))
    }

    /// 生まれ年として 受けて よいか(サーバーの isBirthYear と 同じ:1900〜今年)
    static func isValid(_ year: Int, now: Date = Date()) -> Bool { year >= 1900 && year <= calendar.component(.year, from: now) }

    /// 公開に 切りかえる 前の 判定
    enum Check: Equatable { case ask, under, ok(year: Int) }
    static func check(year: Int?, now: Date = Date()) -> Check {
        guard let year else { return .ask }
        guard isAdult(birthYear: year, now: now) else { return .under }
        return .ok(year: year)
    }

    /// 端末の 年で 決められない(無い ・ 18歳 未満)時は サーバーの 年を 見る。サーバーの 年が あれば 端末の 控えも それに そろえる
    static func needsServerLookup(local: Int?, now: Date = Date()) -> Bool {
        guard let local else { return true }
        return !isAdult(birthYear: local, now: now)
    }
    /// サーバーの 年と 端末の 年から 使う 年を えらぶ(サーバーの 年が 正しい)
    static func resolved(local: Int?, server: Int?, now: Date = Date()) -> Int? {
        if let server, isValid(server, now: now) { return server }
        return local
    }

    /// `GET /v1/me` の birthYear(s52 から。古い サーバー ・ 読めない 時は nil)
    static func fromServer() async -> Int? {
        struct Me: Decodable { let birthYear: Int? }
        guard SocialBackend.isAPI, let me: Me = try? await LattagAPI.get("/v1/me") else { return nil }
        return me.birthYear
    }
}

/// 生まれ年を えらぶ 段(公開の シートの 中)。年は 新しい 順の ホイール ・ 初めは 何も えらばない
struct BirthYearStepS50: View {
    @Binding var year: Int?
    var busy: Bool
    var onNext: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LTCopy.s50AgeTitle).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink).padding(.top, 6).accessibilityAddTraits(.isHeader)
            Text(LTCopy.s50AgeLead).font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink2).fixedSize(horizontal: false, vertical: true)
            Picker(LTCopy.s50AgeTitle, selection: $year) {
                Text(LTCopy.s50AgePick).tag(Int?.none)
                ForEach(AgeGateS50.years(), id: \.self) { y in Text(LTCopy.s50AgeYearLabel(year: String(y))).tag(Int?.some(y)) }
            }
            .pickerStyle(.wheel)
            .frame(height: 150).clipped()
            .accessibilityIdentifier("age.year")
            // 段階66:主ボタンは 部品。年を えらぶ までは 灰(うすい ライムに しない)
            Button { onNext() } label: {
                Text(LTCopy.s50AgeNext).opacity(busy ? 0 : 1)
                    .overlay { if busy { ProgressView().controlSize(.small).tint(LTColor.limeInk) } }
            }
            .buttonStyle(PrimaryButtonStyle(kind: .lime(if: year != nil), haptic: nil)).disabled(year == nil || busy)
            .accessibilityIdentifier("age.next")
            Button { Haptics.play(.tick); onCancel() } label: {
                Text("やめる").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
            }.buttonStyle(.lt(.button, haptic: nil)).disabled(busy)
        }
    }
}
