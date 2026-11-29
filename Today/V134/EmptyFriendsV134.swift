import SwiftUI

// v143:ともだち 0人の Home「#の奥へ」。見本 30〜34。
// 上から:大きな #の 絵(横いっぱい・高さ 380pt)→ 絵の 下の 両はしに [QRを見せる] [IDでさがす] → 1行「長押しで招待」→ 注記。
// 絵:横に なぞると 奥へ。長押しで 絞りが 閉じて 招待カード(`HashDiveV143.swift`)。
// 「視差効果を減らす」の 時は 奥へ 飛ばず、羽根だけ 閉じる。VoiceOver では 長押し なしで 招待カードを ひらける。
struct EmptyFriendsV134: View {
    var screenHeight: CGFloat
    var actions: YesterdayV64Actions
    /// v144 F2:見えて いる 時だけ 動かす(ほかの タブ・シートが 出て いる・夜の 画面の 間は 止める)
    var isActive = true
    @StateObject private var dive = HashDiveModel()
    @ObservedObject private var contacts = ContactDiscoveryV143.shared
    @State private var flash = 0.0
    @State private var phase: Phase = .idle
    @State private var lastDX = 0.0
    @State private var holdTask: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private enum Phase { case idle, undecided, scrub, dive, done }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                HashDiveArt(z: dive.z, iris: dive.iris)
                    .overlay(Color.white.opacity(flash).allowsHitTesting(false))
                    .contentShape(Rectangle())
                    .gesture(touch)
                    .accessibilityElement()
                    .accessibilityLabel("ともだちを追加")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("長押しで招待カードをひらきます")
                    .accessibilityAction { actions.openInviteCard() }
                HStack {
                    pill("qrcode", "QRを見せる") { actions.showQR() }
                    Spacer(minLength: 8)
                    pill("magnifyingglass", "IDでさがす") { actions.searchByID() }
                }.padding(.horizontal, 12).padding(.bottom, 12)
            }
            Text(dive.caption).font(LTFont.ui(13, weight: .bold)).foregroundStyle(LTColor.ink2)
                .frame(height: 20).padding(.top, 14).contentTransition(.opacity).id(dive.caption)
            if contacts.configured { knownPeople.padding(.top, 22) }
            Text("ともだちの数は、ほかの人には表示されません")
                .font(LTFont.ui(11.5)).foregroundStyle(LTColor.ink2).padding(.top, 22)
        }
        .frame(maxWidth: .infinity)
        .task { await contacts.refresh() }
        .onAppear {
            dive.reduceMotion = reduceMotion
            dive.onInvite = { openInvite() }
            dive.appear()
        }
        .onDisappear { dive.disappear() }
        .onChange(of: scenePhase) { _, p in dive.setActive(p == .active && isActive) }
        .onChange(of: isActive) { _, on in dive.setActive(on && scenePhase == .active) }
        .onChange(of: dive.caption) { _, _ in }
    }

    /// 閉じきった 瞬間:白く 光って 招待カード(光は 1回。「視差効果を減らす」の 時は 光らせない)
    private func openInvite() {
        phase = .done
        dive.setActive(false)
        if !reduceMotion {
            flash = 0.9
            withAnimation(.easeOut(duration: 1.2)) { flash = 0 }
        }
        actions.openInviteCard()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { dive.setActive(isActive && scenePhase == .active) }
    }

    // MARK: なぞる ・ 長押し ・ タップ

    private var touch: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if phase == .idle {
                    phase = .undecided; lastDX = 0
                    holdTask?.cancel()
                    holdTask = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(0.12))   // 0.12秒 動かさなければ 長押しの はじまり
                        if !Task.isCancelled, phase == .undecided { phase = .dive; dive.beginDive() }
                    }
                }
                let dx = v.translation.width
                let dist = hypot(v.translation.width, v.translation.height)
                switch phase {
                case .undecided where abs(dx) > 8:
                    holdTask?.cancel(); phase = .scrub; lastDX = dx
                case .scrub:
                    dive.scrub(deltaX: dx - lastDX); lastDX = dx
                case .dive where dist > 36:
                    dive.endDive(cancelled: true); phase = .done      // 36pt 動いたら やめる
                default: break
                }
            }
            .onEnded { v in
                holdTask?.cancel()
                switch phase {
                case .undecided: dive.tapOnly()
                case .scrub: dive.scrubEnded(velocityX: v.velocity.width)
                case .dive: dive.endDive(cancelled: true)               // 途中で はなした:羽根が すっと 開く
                default: break
                }
                phase = .idle
            }
    }

    private func pill(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button { LTHaptics.play(.tap); action() } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                Text(title).font(LTFont.ui(14, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(.white).padding(.horizontal, 16).frame(height: 48)
            .background(Color.black, in: Capsule())
            .overlay(Capsule().strokeBorder(LTColor.hairline2, lineWidth: 1))
        }.buttonStyle(PressShrinkStyle())
    }

    /// 知りあいかも(連絡先から)。許可は ボタンを 押した 時に はじめて 聞く。見つかった 人が いれば 横に 並べる
    private var knownPeople: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("知りあいかも").font(LTFont.ui(22, weight: .heavy)).foregroundStyle(.white)
                Spacer()
                Button { LTHaptics.play(.sheet); actions.openContacts() } label: {
                    Text("連絡先から").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(minHeight: 44)
                }.buttonStyle(.plain)
            }.padding(.horizontal, 20)
            if !contacts.visibleCandidates.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(contacts.visibleCandidates) { m in
                            VStack(spacing: 8) {
                                Circle().fill(HomeV134Parts.color(m.name)).frame(width: 56, height: 56).overlay(Text(String(m.name.prefix(1))).font(LTFont.ui(22, weight: .heavy)).foregroundStyle(.white))
                                Text(m.name).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
                                Button {
                                    LTHaptics.play(.tap)
                                    Task { if await FriendRequests.send(to: m.recordName, toName: m.name, myName: "") { LTHaptics.play(.success); contacts.markRequested(m.id) } }
                                } label: { Text("申請").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.limeInk).padding(.horizontal, 20).frame(height: 44).background(LTColor.lime, in: Capsule()) }.buttonStyle(PressShrinkStyle())
                            }
                            .padding(12).frame(width: 148).background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(alignment: .topTrailing) { Button { LTHaptics.play(.select); contacts.dismiss(m.id) } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(LTColor.ink2).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("\(m.name)をのぞく") }
                        }
                    }.padding(.horizontal, 20)
                }
            }
        }
    }
}
