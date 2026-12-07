import SwiftData
import SwiftUI
import UIKit

/// 抜ける前の写し(抜けたあとはグループのデータが消えるので、画面に出すものを先に写しておく)
struct LeaveSnapshot: Identifiable {
    let id = UUID()
    let groupID: UUID
    let name: String
    let image: UIImage?
    let colorIndex: Int
    let memberLimit: Int
    let memberCount: Int
    let kind: GroupLeaveService.Kind

    @MainActor
    init(group: LaterGroup, user: UserProfile) {
        groupID = group.id
        name = group.name
        image = group.iconImageData.flatMap(UIImage.init(data:))
        colorIndex = GroupPalette.isValid(group.colorIndex) ? group.colorIndex : GroupPalette.index(forName: group.name)
        memberLimit = GroupPalette.clampLimit(group.memberLimit)
        memberCount = max(1, group.members.count)
        kind = GroupLeaveService.kind(for: group, user: user)
    }

    /// あなたの点(光っている点のうち、いちばん後ろ)
    var myIndex: Int { max(0, memberCount - 1) }
}

// MARK: - 確認 → 長押し → 抜ける動き(約3.3秒)

/// 画面いっぱいに重ねる。確認(長押し1.2秒)のあと、同じ場所で パスが やぶれて 落ちる。
/// 段階44:落ちきったら すぐ `onCommit`(Home へ もどる)。CloudKit の 処理は 呼んだ 側が 裏で 続ける
/// (処理の 終わりを ここで 待たない ・「ぬけました」と 先に 言わない。結果は Home の トーストで 知らせる)。
struct GroupLeaveOverlay: View {
    let snapshot: LeaveSnapshot
    let haptics: ExposureHaptics
    let onCancel: () -> Void
    /// 長押しが 決まって やぶれる 動きが 終わった(= ぬける / おわる を 決めた)
    let onCommit: () -> Void
    /// v58 §5:「Trip を おわる」(作成者)として 使う ときは true。
    /// snapshot.kind(人数)に よらず、「全員 ぶん おわる」ための 正しい 文言に 差しかえる。
    var isEndingTrip = false

    /// v106 §6:Trip(V64)では 1.2秒
    private var hold: TimeInterval { 1.2 }
    private static let orange = Color(hex: "FFB26E")

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var pressStart: Date?
    @State private var leaveStart: Date?
    @State private var message: String?
    @State private var confirmingVoiceOver = false
    @State private var nextTickAt: Date?
    @State private var buzzed = false
    @State private var committed = false

    var body: some View {
        PausableTimeline(minimumInterval: nil, paused: pressStart == nil && leaveStart == nil, stopsForReduceMotion: false) { context in
            let t = leaveStart.map { context.date.timeIntervalSince($0) }
            ZStack {
                // 画面が暗くぼける(66%・ぼかし)
                Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
                Color.black.opacity(t == nil ? 0.66 : 0.9).ignoresSafeArea()
                    .onTapGesture { if leaveStart == nil { onCancel() } }

                if let t {
                    tearAnimation(t: t)
                } else {
                    dialogV106(now: context.date)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .onChange(of: context.date) { _, date in tick(date) }
        }
        .onChange(of: scenePhase) { _, phase in
            // 動きの 途中で 背面に 行った:もどったら すぐ Home へ(待たせない)
            if phase == .active, leaveStart != nil { commit() }
        }
        // VoiceOver の 確認も 画面と 同じ 言葉(Trip を グループと 呼ばない ・ F-F-17)
        .alert(v106Texts.title.replacingOccurrences(of: "\n", with: ""), isPresented: $confirmingVoiceOver) {
            Button(v106Texts.word, role: .destructive) { startLeave() }
            Button("やめる", role: .cancel) {}
        }
    }

    // MARK: v106 §6 確認(パスの 見本 + 点線 + 長押し 1.2秒)

    private var v106Texts: (title: String, bullets: [String], word: String) {
        if isEndingTrip {
            return ("『\(snapshot.name)』を\nおわりますか?", [
                "みんなが入れなくなる",
                "招待のリンク・QR・KEYが使えなくなる",
                "写真はすぐには消えない(撮ってから7日で消える)",
            ], "おわる")
        }
        return ("『\(snapshot.name)』を\nぬけますか?", [
            "あなただけ外れる(みんなはつづける)",
            "もう一度入るには招待をもらいなおす",
            "あなたが撮った写真はのこる(7日で消える)",
        ], "ぬける")
    }

    /// パスの 小さな 見本(180 × 150)。`open` = 点線から 左右に ひらく 量(0〜1)
    private func miniPass(open: Double, half: Int?) -> some View {
        let card = ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: "2A2326"))
                .overlay { if let img = snapshot.image { Image(uiImage: img).resizable().scaledToFill() } }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("TRIP PASS").font(Typo.label(8.5)).tracking(2).foregroundStyle(HV.lime)
                Text(snapshot.name).font(Typo.title(28)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
            }.padding(14)
        }.frame(width: 180, height: 150)
        return Group {
            if let half {
                card.mask(alignment: half == 0 ? .leading : .trailing) { Rectangle().frame(width: 90) }
                    .rotationEffect(.degrees((half == 0 ? -3 : 3) * open), anchor: half == 0 ? .bottomLeading : .bottomTrailing)
                    .offset(x: (half == 0 ? -4 : 4) * open)
            } else { card }
        }
    }

    private func passWithCut(progress: Double) -> some View {
        ZStack {
            HStack(spacing: 0) { miniPass(open: progress, half: 0).frame(width: 90, height: 150, alignment: .leading); miniPass(open: progress, half: 1).frame(width: 90, height: 150, alignment: .trailing) }
            Path { p in p.move(to: CGPoint(x: 94, y: 0)); p.addLine(to: CGPoint(x: 94, y: 150)) }
                .stroke(.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.4, dash: [4, 4]))
        }.frame(width: 188, height: 150)
    }

    private func dialogV106(now: Date) -> some View {
        let progress = pressStart.map { min(1, now.timeIntervalSince($0) / hold) } ?? 0
        let t = v106Texts
        let red = LTColor.danger
        return VStack(spacing: 0) {
            passWithCut(progress: progress).padding(.top, 4)
            Text(t.title).font(.system(size: 21, weight: .bold)).foregroundStyle(.white).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(t.bullets, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Capsule().fill(red).frame(width: 10, height: 2.5).offset(y: -3)
                        Text(line).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }.font(.system(size: 13)).foregroundStyle(Color(hex: "BCBBC0")).padding(.top, 16)
            if let message { Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Self.orange).padding(.top, 12) }
            let shape = RoundedRectangle(cornerRadius: 29, style: .continuous)
            ZStack {
                shape.fill(red.opacity(0.12))
                red.scaleEffect(x: max(0.0001, progress), y: 1, anchor: .leading).clipShape(shape)
                shape.strokeBorder(red.opacity(0.45), lineWidth: 1)
                Text(pressStart == nil ? "長押しで\(t.word)" : "そのまま、押し続けて").font(.system(size: 15.5, weight: .bold)).foregroundStyle(.white)
            }
            .frame(height: 58).contentShape(shape).padding(.top, 20)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard pressStart == nil, leaveStart == nil else { return }
                        guard ConnectivityMonitor.shared.isOnline else { message = "つながったら、できます"; return }
                        message = nil; pressStart = Date(); nextTickAt = Date(); buzzed = false
                    }
                    .onEnded { _ in
                        guard leaveStart == nil else { return }
                        if pressStart != nil { Haptics.play(.soft) }
                        pressStart = nil
                    }
            )
            .accessibilityElement().accessibilityLabel("長押しで\(t.word)").accessibilityAddTraits(.isButton)
            .accessibilityAction { confirmingVoiceOver = true }
            Button(action: onCancel) { Text("やめる").font(.system(size: 14, weight: .medium)).foregroundStyle(Color(hex: "8E8E93")).frame(minHeight: 44) }.buttonStyle(.plain).padding(.top, 6)
        }
        .padding(22).frame(width: 336)
        .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Color(hex: "1A1A1E")))
        .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
        .accessibilityAddTraits(.isModal)
    }

    // MARK: v106 §6-3 決めた 時(パスが 2つに やぶれて 落ちる → すぐ Home)

    private func tearAnimation(t: Double) -> some View {
        let u = reduceMotion ? 0 : min(1, max(0, t / TripExitRules.tearSeconds))
        let e = u * u   // 落ちる
        let fade = reduceMotion ? min(1, t / TripExitRules.reducedMotionSeconds) : 0
        return ZStack {
            miniPass(open: 0, half: 0).frame(width: 90, height: 150, alignment: .leading)
                .rotationEffect(.degrees(-28 * e), anchor: .bottomLeading).offset(x: -90 + (-34 * e), y: 220 * e)
                .opacity(reduceMotion ? 1 - fade : 1 - max(0, (u - 0.7) / 0.3))
            miniPass(open: 0, half: 1).frame(width: 90, height: 150, alignment: .trailing)
                .rotationEffect(.degrees(32 * e), anchor: .bottomTrailing).offset(x: 90 + (38 * e), y: 220 * e)
                .opacity(reduceMotion ? 1 - fade : 1 - max(0, (u - 0.7) / 0.3))
        }
        .frame(height: 190).offset(x: 45)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
        .onChange(of: t >= 0.42) { _, on in if on, !reduceMotion { Haptics.play(.thud) } }
        .onAppear { if !reduceMotion { Haptics.play(.knock) } }
    }

    // MARK: 抜ける動き

    private func tick(_ date: Date) {
        if let pressStart, leaveStart == nil, date.timeIntervalSince(pressStart) >= hold {
            startLeave()
        }
        // v106 §6-2:tick が だんだん 速く(220ms → 60ms)・ 70% から buzz
        if let pressStart, leaveStart == nil {
            let p = min(1, date.timeIntervalSince(pressStart) / hold)
            if let n = nextTickAt, date >= n {
                if p >= 0.7 { if !buzzed { buzzed = true; Haptics.play(.buzz) } } else { Haptics.play(.tick, gap: 0) }
                nextTickAt = date.addingTimeInterval(0.22 - 0.16 * p)
            }
        }
        guard let leaveStart else { return }
        if date.timeIntervalSince(leaveStart) >= TripExitRules.commitDelay(reduceMotion: reduceMotion) { commit() }
    }

    private func commit() {
        guard !committed else { return }
        committed = true
        haptics.playTransient(intensity: 0.4, sharpness: 0.2)
        onCommit()
    }

    private func startLeave() {
        pressStart = nil
        guard ConnectivityMonitor.shared.isOnline else {
            message = "つながったら、抜けられます"
            return
        }
        withAnimation(.easeOut(duration: 0.25)) { leaveStart = Date() }
    }
}

// MARK: - 「このグループは、終わりました。」(参加者の端末で、その1回だけ)

struct GroupEndedView: View {
    let ended: EndedGroupsStore.Ended
    let onHome: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.92).ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer()
                GroupCircle(initial: GroupNameRules.initial(of: ended.name), colorIndex: GroupPalette.isValid(ended.colorIndex) ? ended.colorIndex : 0,
                            memberLimit: GroupMembershipPolicy.maxMembersPerGroup, litCount: 0, diameter: 200, rotates: false, faded: true)
                Text(LTCopy.tripEndedTitle)
                    .font(.system(size: 27, weight: .bold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.top, 26)
                Text(ended.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(hex: "BCBBC0"))
                    .padding(.top, 10)
                Spacer()
                Button(action: onHome) {
                    Text(LTCopy.navHome)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Capsule().fill(.white))
                }
                .buttonStyle(PressScaleStyle(scale: 0.97))
                .padding(.horizontal, 24)
                .padding(.bottom, 30)
            }
        }
    }
}

// MARK: - 段階44:ぬけた / おわった 直後は すぐ Home(決まり)

extension Notification.Name {
    /// Home の 最初の ページ(Friends)へ もどす(Trip の タブに いても)
    static let homeFirstPageRequested = Notification.Name("homeFirstPageRequested")
}

enum TripExitKind: Equatable { case leave, end }

/// いま 出て いる Trip まわりの 画面(部屋 ・ チャット ・ シート ・ 設定 ・ 招待の QR)と Home の タブ
struct TripNavState: Equatable {
    var room: UUID?
    var chat: UUID?
    var sheet: UUID?
    var settings: UUID?
    var inviteQR: UUID?
    /// Home の タブ(0 = Friends の Home ・ 1 = Trip)
    var homeTab = 0

    /// 自分で ぬけた / おわった:どこから 入った 部屋でも(一覧 ・ 招待リンク ・ 通知)ぜんぶ 閉じて Home の 最初の ページへ
    func exited() -> TripNavState { TripNavState(homeTab: TripExitRules.homeTab) }

    /// ほかの 人が おわらせた:その Trip の 画面 だけ 閉じる(タブは そのまま)
    func ended(_ id: UUID) -> TripNavState {
        var s = self
        if s.room == id { s.room = nil }
        if s.chat == id { s.chat = nil }
        if s.sheet == id { s.sheet = nil }
        if s.settings == id { s.settings = nil }
        if s.inviteQR == id { s.inviteQR = nil }
        return s
    }

    var showsTripScreen: Bool { room != nil || chat != nil || sheet != nil || settings != nil || inviteQR != nil }
}

enum TripExitRules {
    /// もどる 先の Home の タブ(Friends = Home の 最初の ページ)
    static let homeTab = 0
    /// パスが 落ちきる 時間
    static let tearSeconds = 0.62
    /// 視差効果を減らす:うすく 消える 時間
    static let reducedMotionSeconds = 0.3
    /// 長押しが 決まってから Home へ もどるまで(処理の 終わりは 待たない)
    static func commitDelay(reduceMotion: Bool) -> Double { reduceMotion ? 0.4 : 0.8 }

    /// 裏の 処理の 結果の トースト
    static func toast(_ kind: TripExitKind, name: String, succeeded: Bool) -> (text: String, kind: LTToastKind) {
        switch (kind, succeeded) {
        case (.leave, true): return (LTCopy.tripLeftToast(name: name), .success)
        case (.end, true): return (LTCopy.tripEndedToast(name: name), .success)
        case (.leave, false): return (LTCopy.tripLeaveFailed(name: name), .error)
        case (.end, false): return (LTCopy.tripEndFailed(name: name), .error)
        }
    }
}

/// ぬけて いる / おわらせて いる 途中の Trip。一覧 ・ 部屋の 入口 から すぐ 消す(失敗したら もどす)。
@MainActor @Observable
final class TripLeaveStore {
    static let shared = TripLeaveStore()
    private(set) var hidden: Set<UUID> = []

    func hide(_ id: UUID) { hidden.insert(id) }
    func restore(_ id: UUID) { hidden.remove(id) }
    func isHidden(_ id: UUID) -> Bool { hidden.contains(id) }
    func visible<T>(_ items: [T], id: (T) -> UUID) -> [T] {
        hidden.isEmpty ? items : items.filter { !hidden.contains(id($0)) }
    }
}
