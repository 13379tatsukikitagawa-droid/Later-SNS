import SwiftUI
import UIKit

// 段階50(審査 1.2):通報は 写真(shot)ごと。理由は サーバーと 同じ 7つ。送れなかった 時は トーストと「もう一度」。
// 投稿(3枚まで)から ひらいた 時は どの 写真かを えらぶ(初めは 見て いた 1枚)。写真が ない(まだ のせて いない 人 ・ プロフィール)時は 人を 通報する。
// 色は LTColor だけ ・ 字は LTCopy の 表から ・ 中身の 高さの シート。

/// 通報の 理由(サーバーの `reportBody.reason` と 同じ 7つ ・ 同じ 順)
enum ReportReasonS50: String, CaseIterable, Identifiable {
    case nudity, violence, bullying, spam, selfHarm = "self_harm", minorSafety = "minor_safety", other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .nudity: LTCopy.s50ReportReasonNudity
        case .violence: LTCopy.s50ReportReasonViolence
        case .bullying: LTCopy.s50ReportReasonBullying
        case .spam: LTCopy.s50ReportReasonSpam
        case .selfHarm: LTCopy.s50ReportReasonSelfHarm
        case .minorSafety: LTCopy.s50ReportReasonMinorSafety
        case .other: LTCopy.s50ReportReasonOther
        }
    }
}

/// 何を 通報するか(写真 ・ 人 ・ メッセージ)
struct ReportTargetS50: Equatable {
    enum Kind: String { case shot, user, message }
    let kind: Kind
    let id: String

    /// lattag-server の `POST /v1/reports` の 本文
    func body(reason: ReportReasonS50, note: String) -> [String: Any] {
        var b: [String: Any] = ["target_type": kind.rawValue, "target_id": id, "reason": reason.rawValue]
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { b["note"] = TextLimitS50.clip(n, utf16Max: ReportRulesS50.noteMax) }
        return b
    }
    /// CloudKit(古い 道)の 種類
    var cloudKitType: ModerationService.ReportTargetType {
        switch kind { case .shot: .circlePhoto; case .user: .user; case .message: .chatMessage }
    }
}

/// 通報の 中身(だれの ・ どの 写真)。写真が 空なら 人を 通報する
struct ReportSubjectS50: Identifiable {
    struct Shot: Identifiable, Equatable {
        let id: String
        var image: UIImage? = nil
        var imageKey: String? = nil
        static func == (a: Shot, b: Shot) -> Bool { a.id == b.id && a.imageKey == b.imageKey }
    }
    var ownerID: String
    var ownerName: String
    var shots: [Shot] = []
    /// 初めに えらんで おく 写真(見て いた 1枚)
    var startShotID: String? = nil
    var id: String { "\(ownerID)#\(startShotID ?? "")" }

    /// 投稿(Home の カード ・ ストーリー)から。index = 見て いた 写真。まだ ひらいて いない 写真(鍵)は 人を 通報する
    init(post: YesterdayV64Input.Post, index: Int? = nil) {
        ownerID = post.friendID
        ownerName = post.name
        let photos = post.published ? post.photos.filter(\.opened) : []
        shots = photos.map { Shot(id: $0.id, image: $0.image, imageKey: $0.imageKey) }
        let looked = index.flatMap { post.photos.indices.contains($0) ? post.photos[$0].id : nil }
        startShotID = photos.contains(where: { $0.id == looked }) ? looked : photos.first?.id
    }
    init(ownerID: String, ownerName: String, shots: [Shot] = [], startShotID: String? = nil) {
        self.ownerID = ownerID; self.ownerName = ownerName; self.shots = shots; self.startShotID = startShotID ?? shots.first?.id
    }
}

/// サーバー(zod の `z.string().max(n)`)は 字数を UTF-16 で 数える。Swift の `count`(書記素)で 切ると 絵文字 ・ 外字が 入った 時に
/// サーバーの 上限を こえて 400 に なり、「もう一度」でも ずっと 送れない。UTF-16 で 数えて、字の とちゅうでは 切らない
enum TextLimitS50 {
    static func count(_ s: String) -> Int { s.utf16.count }
    static func clip(_ s: String, utf16Max: Int) -> String {
        guard s.utf16.count > utf16Max else { return s }
        var n = 0, out = ""
        for ch in s {
            let c = ch.utf16.count
            if n + c > utf16Max { break }
            n += c; out.append(ch)
        }
        return out
    }
}

enum ReportRulesS50 {
    /// サーバーの note の 上限(UTF-16 で 数える ・ social.ts の `z.string().max(200)`)
    static let noteMax = 200

    /// えらんだ 写真が あれば その 写真、なければ 人
    static func target(subject: ReportSubjectS50, picked: String?) -> ReportTargetS50 {
        if let picked, subject.shots.contains(where: { $0.id == picked }) { return .init(kind: .shot, id: picked) }
        return .init(kind: .user, id: subject.ownerID)
    }

    static func lead(subject: ReportSubjectS50) -> String {
        let name = subject.ownerName.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { return LTCopy.s50ReportLeadPlain }
        return subject.shots.isEmpty ? LTCopy.s50ReportLeadUser(name: name) : LTCopy.s50ReportLeadShot(name: name)
    }

    enum Sent: Equatable { case sent, limited, failed }

    /// lattag-server が ことわった 時(429 = しばらく まつ ・ それ以外 = 送れなかった)
    static func sent(failedStatus status: Int) -> Sent { status == 429 ? .limited : .failed }

    /// 送る(API モードは lattag-server ・ それ以外は CloudKit の 公開DB)。成功で .sent
    static func send(_ target: ReportTargetS50, reason: ReportReasonS50, note: String) async -> Sent {
        if SocialBackend.isAPI {
            do { _ = try await LattagAPI.call("POST", "/v1/reports", json: target.body(reason: reason, note: note)) }
            catch let f as LattagAPI.Failure { return sent(failedStatus: f.status) }
            catch { return .failed }
            await FriendFeedStore.shared.refresh("通報")              // サーバーは 通報した 人から すぐ 見えなくする(ミュート)
            return .sent
        }
        do {
            try await ModerationService.submitReport(targetType: target.cloudKitType, targetID: target.id, reasonText: reason.rawValue,
                                                     detail: TextLimitS50.clip(note, utf16Max: noteMax), reporterCloudKitUserRecordName: CloudKitManager.current?.currentUserRecordName)
            return .sent
        } catch { return .failed }
    }
}

/// 通報の シート(中身の 高さ)。理由を えらぶ まで 送れない。送れたら「送りました」→ 閉じる
struct ReportSheet: View {
    let subject: ReportSubjectS50
    /// DEBUG の 見本で 送る 所を 入れかえる
    private let send: (ReportTargetS50, ReportReasonS50, String) async -> ReportRulesS50.Sent

    @Environment(\.dismiss) private var dismiss
    @State private var picked: String?
    @State private var reason: ReportReasonS50?
    @State private var note = ""
    @State private var busy = false
    @State private var done = false
    @State private var toast = LTToastCenter()
    @FocusState private var noteFocused: Bool

    init(subject: ReportSubjectS50, send: ((ReportTargetS50, ReportReasonS50, String) async -> ReportRulesS50.Sent)? = nil) {
        self.subject = subject
        self.send = send ?? { await ReportRulesS50.send($0, reason: $1, note: $2) }
        _picked = State(initialValue: subject.startShotID)
    }
    /// 投稿(Home の カード)から
    init(post: YesterdayV64Input.Post, index: Int? = nil) { self.init(subject: ReportSubjectS50(post: post, index: index)) }
    /// 人を 通報(Friends の 行 ・ プロフィール。名前が 分からない 時は 名前を 出さない)
    init(targetType: ModerationService.ReportTargetType, targetID: String, name: String = "") {
        self.init(subject: ReportSubjectS50(ownerID: targetID, ownerName: name))
    }

    var body: some View {
        Group {
            if done { doneView } else { form }
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ltToastHost(.underBar, center: toast)
        .sheetFitsContent(allowsLarge: true, background: LTColor.sheet)
        .presentationCornerRadius(LTRadius.sheet)
        .interactiveDismissDisabled(busy)
        .preferredColorScheme(.dark)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(LTCopy.s50ReportTitle).font(LTFont.ui(22, weight: .heavy)).foregroundStyle(LTColor.ink).accessibilityAddTraits(.isHeader)
                    Text(ReportRulesS50.lead(subject: subject)).font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                closeButton
            }
            if subject.shots.count > 1 { photoPicker.padding(.top, 16) }
            Text(LTCopy.s50ReportReasonHead).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.top, 18).padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(ReportReasonS50.allCases.enumerated()), id: \.element) { i, r in
                    if i > 0 { Rectangle().fill(LTColor.hairline).frame(height: 1).padding(.leading, 16) }
                    reasonRow(r)
                }
            }
            .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            TextField(LTCopy.s50ReportNotePlaceholder, text: $note, axis: .vertical)
                .font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink)
                .lineLimit(1...4).focused($noteFocused)
                .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 48)
                .background(LTColor.surface2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .onChange(of: note) { _, v in if TextLimitS50.count(v) > ReportRulesS50.noteMax { note = TextLimitS50.clip(v, utf16Max: ReportRulesS50.noteMax) } }
                .padding(.top, 12)
                .accessibilityIdentifier("report.note")
            if SocialBackend.isAPI {
                Text(LTCopy.s50ReportMuteNote).font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            }
            Button { submit() } label: {
                Text(LTCopy.s50ReportSend).font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                    .opacity(busy ? 0 : 1)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(LTColor.lime.opacity(reason == nil ? 0.35 : 1), in: Capsule())
                    .overlay { if busy { ProgressView().controlSize(.small).tint(LTColor.limeInk) } }
            }
            .buttonStyle(PressScaleV147()).disabled(reason == nil || busy).padding(.top, 14)
            .accessibilityIdentifier("report.send")
        }
    }

    private var closeButton: some View {
        Button { LTHaptics.play(.sheet); dismiss() } label: {
            Image(systemName: "xmark").font(LTFont.fixed(16, weight: .bold)).foregroundStyle(LTColor.ink)
                .frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
        }
        .buttonStyle(.plain).disabled(busy).accessibilityLabel("閉じる")
    }

    private func reasonRow(_ r: ReportReasonS50) -> some View {
        let on = reason == r
        return Button { Haptics.play(.tick); reason = r } label: {
            HStack(spacing: 12) {
                Text(r.label).font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                ZStack {
                    Circle().strokeBorder(on ? LTColor.ink : LTColor.hairline2, lineWidth: on ? 2 : 1.5).frame(width: 22, height: 22)
                    if on { Circle().fill(LTColor.ink).frame(width: 10, height: 10) }
                }.accessibilityHidden(true)
            }
            .padding(.horizontal, 16).frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("report.reason.\(r.rawValue)")
    }

    /// 投稿の 3枚から えらぶ(えらんだ 1枚は 白い ふち)
    private var photoPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LTCopy.s50ReportPickPhoto).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2).accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                ForEach(Array(subject.shots.enumerated()), id: \.element.id) { i, s in
                    let on = picked == s.id
                    Button { Haptics.play(.tick); picked = s.id } label: {
                        ReportShotThumbS50(shot: s)
                            .frame(width: 60, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on ? LTColor.ink : LTColor.hairline, lineWidth: on ? 2.5 : 1))
                            .opacity(on ? 1 : 0.6)
                    }
                    .buttonStyle(PressScaleV147(scale: 0.96))
                    .accessibilityLabel(LTCopy.s50ReportPhotoA11y(n: "\(i + 1)"))
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
    }

    private var doneView: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").font(LTFont.fixed(40, weight: .semibold)).foregroundStyle(LTColor.ink).accessibilityHidden(true)
            Text(LTCopy.s50ReportDoneTitle).font(LTFont.ui(22, weight: .heavy)).foregroundStyle(LTColor.ink).accessibilityAddTraits(.isHeader)
            Text(LTCopy.s50ReportDoneBody).font(LTFont.ui(14, weight: .semibold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button { LTHaptics.play(.sheet); dismiss() } label: {
                Text("閉じる").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(LTColor.ink)
                    .frame(maxWidth: .infinity).frame(height: 52).background(LTColor.surface3, in: Capsule())
            }.buttonStyle(PressScaleV147()).padding(.top, 10)
        }
        .frame(maxWidth: .infinity).padding(.top, 8)
    }

    private func submit() {
        guard let reason, !busy else { return }
        noteFocused = false
        busy = true
        let target = ReportRulesS50.target(subject: subject, picked: picked)
        Task { @MainActor in
            let r = await send(target, reason, note)
            busy = false
            switch r {
            case .sent:
                Haptics.play(.success)
                withAnimation(.easeOut(duration: 0.2)) { done = true }
                AccessibilityNotification.Announcement(LTCopy.s50ReportDoneTitle).post()
            case .limited:
                Haptics.play(.warn); toast.show(LTCopy.publicRateLimited, kind: .error)
            case .failed:
                Haptics.play(.warn)
                toast.show(LTCopy.s50ReportFailed, kind: .error, button: LTToastButton(label: LTCopy.actionRetry) { submit() })
            }
        }
    }
}

/// 通報で えらぶ 写真の 小さな 絵(友だちの 写真は キャッシュから 読む)
private struct ReportShotThumbS50: View {
    let shot: ReportSubjectS50.Shot
    @State private var loaded: UIImage?
    var body: some View {
        ZStack {
            LTColor.surface3
            if let img = shot.image ?? loaded { Image(uiImage: img).resizable().scaledToFill() }
        }
        .task(id: shot.imageKey ?? "") {
            guard shot.image == nil, loaded == nil, let k = shot.imageKey else { return }
            loaded = await FeedImageCache.cached(k)
        }
    }
}
