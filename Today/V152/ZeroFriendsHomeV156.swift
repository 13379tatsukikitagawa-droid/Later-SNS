import SwiftUI
import SwiftData
import Contacts

// v156:Friend が 0人の 時の Home「撮って 誘う」(BeReal 型)。正解:Reference/v156/DESIGN_SPEC_v156_zero_friends.md。
// 今まで 0人の 時に 出していた「#の奥へ」(EmptyFriendsV134 + HashDive)と「あなたのきのう」カードは、この 画面に 置きかわる(消さずに 残す)。
// ・大きい ライムの ボタンは ［撮って招待］ 1つだけ。見本の 投稿は 押せない(影・縮みなし)
// ・人数・連続記録・順位は 出さない。せかす 言葉は 使わない。連絡先の 許可は 知りあいかもの 所で はじめて 聞く
// ・状態は pre(撮る前)と sent(撮って 送った あと)。sent は「写ってるよ」招待の サーバー側が できてから つなぐ(TODO(api))。
//   いまは pre だけが アプリに 出る。sent の 見た目は ZeroFriendsSentV156 として 用意だけ(DEBUG の 確認用)。

enum ZeroFriendsRulesV156 {
    /// 次の 9:00(9:00 より 前なら きょうの 9:00)
    static func nextNine(now: Date, calendar: Calendar = .current) -> Date {
        let today9 = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        return now < today9 ? today9 : (calendar.date(byAdding: .day, value: 1, to: today9) ?? today9)
    }
    /// 「14:22」(あと 何時間 何分)
    static func remaining(now: Date, calendar: Calendar = .current) -> String {
        let m = max(0, Int(nextNine(now: now, calendar: calendar).timeIntervalSince(now) / 60))
        return String(format: "%d:%02d", m / 60, m % 60)
    }
    static func headline(partners: Int) -> String { partners >= 2 ? "あしたの9:00、\nみんなでひらく" : "あしたの9:00、\nふたりでひらく" }
}

// MARK: - 撮る前(pre)

struct ZeroFriendsHomeV156: View {
    var actions: YesterdayV64Actions
    var myName: String
    var isActive = true

    @Query private var profiles: [UserProfile]
    @ObservedObject private var contacts = ContactDiscoveryV143.shared
    @State private var glow = 0.0
    @State private var blurDrop = 0.0
    @State private var showNote = false
    @State private var contactsAsked = CNContactStore.authorizationStatus(for: .contacts) != .notDetermined
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var me: UserProfile? { UserProfile.current(from: profiles) }
    private var handle: String { HandleRules.normalize(me?.username ?? "") }
    private var shownName: String { (me?.name.isEmpty == false ? me?.name : nil) ?? myName }

    var body: some View {
        VStack(spacing: 0) {
            Text("Friendを撮ると、\nその子に招待が届く").font(.system(size: 26, weight: .heavy)).lineSpacing(26 * 0.3 - 4).multilineTextAlignment(.center).foregroundStyle(.white)
                .padding(.top, 26).padding(.horizontal, 20).minimumScaleFactor(0.8)
            samplePost.padding(.horizontal, 12).padding(.top, 20)
            nineLine.padding(.horizontal, 20).padding(.top, 22)
            PrimaryButton(title: "撮って招待", systemImage: "camera") { shootToInvite() }
                .padding(.horizontal, 16).padding(.top, 18)
            inviteLinkRow.padding(.horizontal, 12).padding(.top, 14)
            suggestions.padding(.top, 26)
            HStack(spacing: 8) {
                textButton("IDでさがす") { LTHaptics.tap(); actions.searchByID() }
                textButton("QRを見せる") { LTHaptics.tap(); actions.showQR() }
            }.padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
        .task { if CNContactStore.authorizationStatus(for: .contacts) == .authorized { await contacts.search() } }   // 許可ずみの 時だけ(聞かない)
        .task(id: isActive) { await loopNote() }
    }

    // MARK: 見本の 投稿(押せない)

    private var samplePost: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Circle().strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("あなたのFriend").font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2)
                    Text("あしたの9:00").font(LTFont.ui(11.5, weight: .semibold)).foregroundStyle(LTColor.ink3)
                }
                Spacer()
            }.padding(.horizontal, 8)
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    LinearGradient(colors: [Color(hex6: 0xB9805F), Color(hex6: 0x5E5A8A), Color(hex6: 0x1F2A44)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .blur(radius: 22 - 10 * blurDrop).saturation(0.5 + 0.3 * blurDrop).brightness(-0.25 + 0.1 * blurDrop)
                    LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                    Text("Friendが来ると、\nここにその子のきのうが届く").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).multilineTextAlignment(.center)
                        .shadow(color: .black.opacity(0.5), radius: 4, y: 1).padding(.horizontal, 24)
                    Color.white.opacity(glow).allowsHitTesting(false)                  // ［撮って招待］で 白く 光る(0.5秒)
                }
                DateStamp(text: HomeV134Rules.stamp(Date()), size: 12).padding(.trailing, 14).padding(.bottom, 62)
            }
            .frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(alignment: .bottom) { notification.padding(.horizontal, 14).offset(y: 34) }     // 写真の 下に かぶせる
            .padding(.bottom, 34)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Friendが来ると、ここにその子のきのうが届きます")     // ボタンではない
        .allowsHitTesting(false)
    }

    private var notification: some View {
        VStack(spacing: 6) {
            Text("相手にはこう届く").font(LTFont.ui(10.5, weight: .heavy)).foregroundStyle(LTColor.ink2)
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(LTColor.lime).frame(width: 34, height: 34)
                    .overlay(Image(systemName: "number").font(.system(size: 15, weight: .black)).foregroundStyle(LTColor.limeInk))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Lattag").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white)
                    Text("\(shownName)の1枚に、あなたが写ってる").font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                RoundedRectangle(cornerRadius: 8).fill(LinearGradient(colors: [Color(hex6: 0xB9805F), Color(hex6: 0x5E5A8A)], startPoint: .top, endPoint: .bottom)).frame(width: 38, height: 38).blur(radius: 6).clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .padding(12).background(Color(red: 28 / 255, green: 28 / 255, blue: 31 / 255).opacity(0.92), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .background(.ultraThinMaterial.opacity(0.3), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hair2))
        }
        .padding(.horizontal, 12)
        .opacity(reduceMotion || showNote ? 1 : 0).offset(y: reduceMotion || showNote ? 0 : 8)       // 動きを へらす 時は 出しっぱなし
        .animation(.easeInOut(duration: 0.5), value: showNote)
        .accessibilityHidden(true)
    }

    /// 6秒ごとに ふわっと 出て 消える
    private func loopNote() async {
        guard !reduceMotion, isActive else { showNote = true; return }
        while !Task.isCancelled {
            showNote = true
            try? await Task.sleep(nanoseconds: 3_600_000_000)
            showNote = false
            try? await Task.sleep(nanoseconds: 2_400_000_000)
        }
    }

    // MARK: 9:00 までの 線

    private var nineLine: some View {
        TimelineView(.everyMinute) { ctx in
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 5) {
                    Circle().fill(LTColor.lime).frame(width: 12, height: 12).overlay(Circle().strokeBorder(LTColor.lime.opacity(0.3), lineWidth: 5).padding(-5))
                    Text("いま撮る").font(LTFont.ui(11.5, weight: .bold)).foregroundStyle(LTColor.ink2)
                }.frame(width: 70)
                ZStack {
                    Rectangle().fill(.clear).frame(height: 1.5).overlay(Line().stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [3, 4])))
                    Text("あと \(ZeroFriendsRulesV156.remaining(now: ctx.date))").font(LTFont.stamp(11)).foregroundStyle(LTColor.ink2).padding(.horizontal, 8).background(LTColor.bg)
                }.frame(height: 12)
                VStack(spacing: 5) {
                    Circle().strokeBorder(.white.opacity(0.35), lineWidth: 2).frame(width: 12, height: 12)
                    Text("あしたの9:00\nふたりでひらく").font(LTFont.ui(11.5, weight: .bold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center)
                }.frame(width: 96)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private struct Line: Shape { func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: 0, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p } }

    // MARK: 撮って招待

    private func shootToInvite() {
        // 撮影と 同じ 振動:rigid(1.0)→ 0.07秒後 light(0.6)
        if AppHapticsSetting.isEnabled {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 1.0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6) }
        }
        if !reduceMotion {
            glow = 0.9; withAnimation(.easeOut(duration: 0.5)) { glow = 0; blurDrop = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation(.easeInOut(duration: 0.6)) { blurDrop = 0 } }
        }
        // 0.62秒後に 本物の 撮影へ。そのあとの「写ってるよ」招待は サーバー側が できてから つなぐ(TODO(api))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.62) { actions.shoot() }
    }

    // MARK: リンクで招待(写真なしの ふつうの 招待リンク。sent には しない)

    private var inviteLinkRow: some View {
        Button { LTHaptics.tap(); actions.shareLink() } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(LTColor.lime).frame(width: 42, height: 42)
                    .overlay(Image(systemName: "number").font(.system(size: 18, weight: .black)).foregroundStyle(LTColor.limeInk))
                VStack(alignment: .leading, spacing: 2) {
                    Text("リンクで招待").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white)
                    Text(handle.isEmpty ? "lattag.app" : "lattag.app/@\(handle)").font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
                }
                Spacer()
                Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white).frame(width: 40, height: 40).background(LTColor.surface2, in: Circle())
            }
            .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 64)
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hair))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleV147(scale: 0.98)).accessibilityLabel("リンクで招待。共有シートをひらきます")
    }

    // MARK: 知りあいかも(連絡先の 許可は ここで はじめて)

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("知りあいかも").font(LTFont.ui(22, weight: .heavy)).foregroundStyle(.white)
                Spacer()
                Text("連絡先から").font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink3)
            }.padding(.horizontal, 20)
            VStack(spacing: 0) {
                if CNContactStore.authorizationStatus(for: .contacts) == .authorized, !contacts.visibleCandidates.isEmpty {
                    ForEach(Array(contacts.visibleCandidates.prefix(5).enumerated()), id: \.element.id) { i, c in
                        if i > 0 { Rectangle().fill(LTColor.hair).frame(height: 1) }
                        candidateRow(c)
                    }
                } else {
                    findRow
                }
            }
            .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LTColor.hair))
            .padding(.horizontal, 12)
        }
    }

    /// 許可が まだ(または 使えない)時の 1行
    private var findRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
            Text("連絡先から見つける").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white)
            Spacer()
            Button { askContacts() } label: {
                Text(CNContactStore.authorizationStatus(for: .contacts) == .notDetermined ? "許可する" : "ひらく").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.limeInk)
                    .padding(.horizontal, 14).frame(height: 36).background(LTColor.lime, in: Capsule())
            }.buttonStyle(PressScaleV147()).frame(minHeight: 44)
        }.padding(.horizontal, 14).frame(minHeight: 64)
    }

    private func candidateRow(_ c: SocialClient.ContactMatch) -> some View {
        HStack(spacing: 12) {
            Button { LTHaptics.tap(); /* TODO: プロフィール */ } label: {
                HStack(spacing: 12) {
                    AvatarViewV147(name: c.name, id: c.recordName, image: nil, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.name).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
                        Text(c.handle.isEmpty ? "連絡先にいます" : "@\(c.handle) · 連絡先にいます").font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button { add(c) } label: {
                Text(contacts.requested.contains(c.id) ? "申請ずみ" : "追加").font(LTFont.ui(13, weight: .heavy))
                    .foregroundStyle(contacts.requested.contains(c.id) ? LTColor.ink2 : LTColor.limeInk).padding(.horizontal, 14).frame(height: 36)
                    .background(contacts.requested.contains(c.id) ? LTColor.surface3 : LTColor.lime, in: Capsule())
            }.buttonStyle(PressScaleV147()).frame(minHeight: 44).disabled(contacts.requested.contains(c.id))
            Button { UISelectionFeedbackGenerator().selectionChanged(); contacts.dismiss(c.id) } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(LTColor.ink3).frame(width: 44, height: 44)
            }.accessibilityLabel("\(c.name)をけす")
        }.padding(.horizontal, 14).frame(minHeight: 64)
    }

    private func add(_ c: SocialClient.ContactMatch) {
        guard !contacts.requested.contains(c.id) else { return }
        LTHaptics.play(.success)                       // v152 の 申請と 同じ
        contacts.markRequested(c.id)
        Task { _ = await FriendRequests.send(to: c.recordName, toName: c.name, myName: shownName, myUsername: me?.username ?? "") }
    }

    private func askContacts() {
        LTHaptics.tap()
        Task {
            if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
                let ok = (try? await CNContactStore().requestAccess(for: .contacts)) ?? false     // 許可は ここで はじめて 聞く
                guard ok else { return }
            }
            await contacts.search()
            switch contacts.phase { case .results: break; default: actions.openContacts() }     // 残りの 手順(見つかる 設定 など)は 今の シートで
        }
    }

    private func textButton(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Text(t).font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.horizontal, 16).frame(minHeight: 44) }.buttonStyle(.plain)
    }
}

// MARK: - 撮って 送った あと(sent)— 見た目だけ。つなぐのは サーバーが できてから

struct ZeroFriendsSentV156: View {
    var partners = 1                  // 人数は 出さない。見出しの 言い分け(ふたり / みんな)と 重ねる 枚数にだけ 使う
    var onMore: () -> Void = {}
    var onResend: () -> Void = {}
    @State private var rise = false
    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Text("TOMORROW · 9:00").font(LTFont.stamp(11)).tracking(1.5).foregroundStyle(LTColor.ink2).padding(.top, 10)         // v157 §5:上の 余白 10pt
            ZStack {
                ForEach((0..<min(3, max(1, partners))).reversed(), id: \.self) { i in
                    sealedPrint.rotationEffect(.degrees(i == 0 ? 0 : (i == 1 ? -6 : 5))).offset(x: CGFloat(i) * 6)
                }
            }
            .frame(height: 220).padding(.top, 22)                 // v157 §5:プリントの 台の 高さ 220pt
            .offset(y: rise || reduceMotion ? 0 : 24).opacity(rise || reduceMotion ? 1 : 0)
            .accessibilityElement(children: .ignore).accessibilityLabel("あしたの9:00にひらく写真。相手が1枚撮るのを待っています")
            Text(ZeroFriendsRulesV156.headline(partners: partners)).font(.system(size: 26, weight: .heavy)).multilineTextAlignment(.center).foregroundStyle(.white).padding(.top, 20)
            Text("相手がLattagで1枚撮ると、この写真がひらきます").font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).multilineTextAlignment(.center).padding(.top, 8).padding(.horizontal, 24)
            ShotButton(title: "もう1人撮る") { onMore() }.padding(.horizontal, 16).padding(.top, 22)           // v158:撮る系の ボタン
            Button { LTHaptics.tap(); onResend() } label: { Text("招待をもう一度送る").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).frame(minHeight: 44).padding(.horizontal, 16) }.buttonStyle(.plain)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { rise = true }; if !reduceMotion { withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { breathe = true } } }
    }

    private var sealedPrint: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                ZStack(alignment: .bottomTrailing) {
                    LinearGradient(colors: [Color(hex6: 0xEDEAE2), Color(hex6: 0xCFCABD)], startPoint: .top, endPoint: .bottom).opacity(0.93).blur(radius: 10).clipped()
                    DateStamp(text: HomeV134Rules.stamp(Date()), size: 9).padding(8)
                }
                .frame(width: 138, height: 184).clipShape(RoundedRectangle(cornerRadius: 3))
                Color.clear.frame(height: 26)
            }
            .padding([.top, .horizontal], 6).background(LTColor.chekiFrame, in: RoundedRectangle(cornerRadius: 4)).frame(width: 150)
            Circle().fill(Color.black).frame(width: 46, height: 46).overlay(Circle().strokeBorder(LTColor.lime, lineWidth: 1.5))
                .overlay(Text("写って\nるよ").font(LTFont.ui(10, weight: .heavy)).foregroundStyle(LTColor.lime).multilineTextAlignment(.center))
                .scaleEffect(breathe ? 1.06 : 1).offset(x: 14, y: -14)
        }
    }
}
