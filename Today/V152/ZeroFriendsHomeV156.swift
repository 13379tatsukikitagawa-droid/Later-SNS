import SwiftUI
import SwiftData
import Contacts

// v156:Friend が 0人の 時の Home「撮って 誘う」(BeReal 型)。正解:Reference/v156/DESIGN_SPEC_v156_zero_friends.md。
// 段階22:撮る前の 画面(ZeroFriendsHomeV156)は v159 の ZeroFriendsHomeV159 に 置きかわった ので 消した。のこりは 送った あとの 見た目と 決まりだけ。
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
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { rise = true } }
        .loopWhileVisible(.easeInOut(duration: 1.8), value: $breathe)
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
