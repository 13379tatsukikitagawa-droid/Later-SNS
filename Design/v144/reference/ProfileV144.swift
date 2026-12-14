import SwiftUI

// v144：Profile の上半分（字がつまらない形）— 参考実装（指示書 F3 / スクショ 60, 61）
//
// 実機（R4）で起きていたこと：アイコンが画面の半分（約170pt）・名前が大きすぎる・@ID とはじめた月が1行に入らず折り返す・
// 「プロフィールを送る」がボタンからはみ出す・1日分のデータで棒が1本だけ立って壊れて見える
// → まん中ぞろえ・数字を固定・文字は1行（長い名前は小さくして、それでも入らなければ …）

struct ProfileHeader: View {
    let avatar: Image
    let name: String
    let handle: String          // "tatsuki_1129"（@ はつけない）
    let tags: [(String, Color)] // 3つまで
    var onEdit: () -> Void
    var onSend: () -> Void
    var onQR: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onEdit) {
                avatar.resizable().scaledToFill()
                    .frame(width: 98, height: 98).clipShape(Circle())
                    .padding(3)
                    .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 2))
            }
            .buttonStyle(PressShrinkStyle())
            .accessibilityLabel("アイコンの写真を変える")

            Text(name)
                .font(LTFont.ui(26, weight: .heavy))
                .lineLimit(1).minimumScaleFactor(0.7)      // 26 → 18 まで小さくなる。それでも入らなければ …
                .padding(.top, 14)
            Text("@" + handle)
                .font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2)
                .lineLimit(1).truncationMode(.middle)
                .padding(.top, 3)

            HStack(spacing: 6) { ForEach(Array(tags.prefix(3).enumerated()), id: \.offset) { _, t in TagChip(text: t.0, hashColor: t.1) } }
                .padding(.top, 14)

            // 3つが入らない時（文字を大きくしている人）は、QR だけ下の段へ
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { editButton; sendButton; qrButton }
                VStack(spacing: 8) { HStack(spacing: 8) { editButton; sendButton }; qrButton }
            }
            .padding(.top, 18)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
    }

    private var editButton: some View {
        Button("編集", action: onEdit)
            .font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(LTColor.surface2, in: Capsule())
    }
    private var sendButton: some View {
        Button(action: onSend) { Label("送る", systemImage: "square.and.arrow.up") }
            .font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.limeInk)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(LTColor.lime, in: Capsule())
            .accessibilityLabel("プロフィールを送る")
    }
    private var qrButton: some View {
        Button(action: onQR) { Image(systemName: "qrcode") }
            .font(.system(size: 18, weight: .bold)).foregroundStyle(LTColor.ink)
            .frame(width: 44, height: 44)
            .background(LTColor.surface2, in: Circle())
            .accessibilityLabel("QRを見せる")
    }
}

/// 「11月、見ないで待った」：直近7日の棒。データのない日は低い点（棒1本だけが立って壊れて見えないように）
struct WaitWeekCard: View {
    let monthLabel: String          // "11月、見ないで待った"
    let totalHours: Int             // 312
    let days: [(label: String, hours: Int?)]   // 7日ぶん。最後が「今日」。nil＝データなし

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(monthLabel).font(LTFont.ui(12.5, weight: .heavy)).foregroundStyle(LTColor.ink2).lineLimit(1)
                Spacer(minLength: 8)
                Label("自分だけ", systemImage: "lock.fill").font(LTFont.ui(11.5, weight: .heavy)).foregroundStyle(LTColor.ink2)
                    .labelStyle(.titleAndIcon).imageScale(.small)
            }
            HStack(alignment: .bottom, spacing: 18) {
                (Text("\(totalHours)").font(LTFont.display(58)) + Text("h").font(LTFont.display(26)))
                    .foregroundStyle(LinearGradient(stops: [.init(color: .white, location: 0.35), .init(color: Color(hex: 0x8C8C94), location: 1)],
                                                    startPoint: .top, endPoint: .bottom))
                VStack(spacing: 6) {
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                            RoundedRectangle(cornerRadius: 4)
                                .fill(i == days.count - 1 ? Color.white : .white.opacity(d.hours == nil || d.hours == 0 ? 0.08 : 0.22))
                                .frame(height: barHeight(d.hours))
                        }
                    }
                    .frame(height: 56, alignment: .bottom)
                    HStack(spacing: 8) {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                            Text(d.label).font(LTFont.ui(10.5, weight: .heavy))
                                .foregroundStyle(i == days.count - 1 ? Color.white : LTColor.ink2)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18))
        .background(LTColor.surface1, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(LTColor.hairline))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(monthLabel)、\(totalHours)時間。自分だけに見える数字")
    }

    private func barHeight(_ h: Int?) -> CGFloat {
        guard let h, h > 0 else { return 4 }
        return max(6, 56 * min(1, CGFloat(h) / 19))
    }
}

// そのほか（数字はスクショ 60 / 61 のとおり）
// ・上のバー：左「∨」・右「歯車」（丸 40・押せる範囲は 44pt）。まん中の @ID は、210pt スクロールした時だけ出す（名前の下と二重にしない）
// ・月の見出し：Barlow 30「NOVEMBER」＋「2026」（12pt bold・ink2）、右に ‹ › （44pt）
// ・カレンダー：曜日 11pt ink2、日付のマス 3:4・角 9・すき間 5、日付の数字 11pt
// ・「7 DAYS」の下に1行「写真は7日で消えます。えらんだ1枚は1年のこります」（12.5pt ink2）。見出しと同じ行に並べない
// ・いちばん下に「2026年11月から」（12pt ink2・まん中）。名前の行からここへ移した
// ・文字の大きさの設定（Dynamic Type）を「特大」にしても重ならないこと
