import SwiftUI

// v134 Phase 6:はじめての設定(Opal 型:1画面に 1問)に 足す 3つの 画面。見本 screens/03 ・ 04 ・ 08 ・ 09。
// 質問(撮った 写真、すぐに 見返す?)→ 理由 → 名前 … 通知 → 長押しで はじめる。順番は 今までの まま(サインイン → 質問 → 理由 → 名前 → ID → タグ → Friend → 通知 → はじめる)。
// 質問の 答えは 保存しない。上に 5つに 分かれた 進みバーと もどる。

struct OBProgressV134: View {
    var filled: Int
    var onBack: (() -> Void)?
    var body: some View {
        HStack(spacing: 8) {
            if let onBack {
                Button { LTHaptics.play(.tap); onBack() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).background(LTColor.surface3, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel("もどる")
            }
            HStack(spacing: 6) {
                ForEach(0..<5, id: \.self) { i in Capsule().fill(i < filled ? Color.white : Color.white.opacity(0.12)).frame(height: 3) }
            }.accessibilityElement(children: .ignore).accessibilityLabel(HomeV134Rules.spokenStep(max(1, filled) - 1, of: 5))   // F-Z-24:「5段のうち3段目」
        }.padding(.horizontal, 16).padding(.top, 8)
    }
}

struct OBQuestionV134: View {
    var onPick: (Int) -> Void
    @State private var picked: Int?
    private let options = ["毎回すぐ見る", "ときどき見る", "ほとんど見ない"]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("撮った写真、\nすぐに見返す？").font(LTFont.ui(34, weight: .heavy)).tracking(-0.8).foregroundStyle(.white).lineSpacing(4)
                .padding(.horizontal, 22).padding(.top, 36).accessibilityAddTraits(.isHeader)
            VStack(spacing: 12) {
                ForEach(Array(options.enumerated()), id: \.offset) { i, t in
                    Button {
                        guard picked == nil else { return }
                        picked = i; LTHaptics.play(.select)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { onPick(i) }   // 押したら 0.5秒後に 次へ
                    } label: {
                        HStack(spacing: 14) {
                            Text(["A", "B", "C"][i]).font(LTFont.display(22)).foregroundStyle(picked == i ? LTColor.limeInk : LTColor.ink2)
                                .frame(width: 44, height: 44).background(picked == i ? Color.white : Color.white.opacity(0.07), in: Circle())
                            Text(t).font(LTFont.ui(20, weight: .heavy)).foregroundStyle(.white)
                            Spacer()
                        }
                        .padding(.horizontal, 14).frame(height: 76)
                        .background(picked == i ? Color.white.opacity(0.14) : LTColor.surface2, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(picked == i ? Color.white.opacity(0.5) : LTColor.hairline, lineWidth: 1))
                    }.buttonStyle(HVPress(scale: 0.98))
                }
            }.padding(.horizontal, 22).padding(.top, 36)
            Spacer()
        }
    }
}

struct OBWhyV134: View {
    var onNext: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("すぐ見ると、\n自分の顔ばかり\n気になってしまう。").font(LTFont.ui(34, weight: .heavy)).tracking(-0.8).foregroundStyle(.white).lineSpacing(4)
                .padding(.horizontal, 22).padding(.top, 36).accessibilityAddTraits(.isHeader)
            Text("だからLattagは、撮った写真をあしたの9:00まで見せません。撮り直しも、加工もできません。").font(LTFont.ui(17, weight: .heavy)).foregroundStyle(LTColor.ink2).lineSpacing(6)
                .padding(.horizontal, 22).padding(.top, 26)
            Spacer()
            Button { LTHaptics.play(.tap); onNext() } label: {
                Text("つぎへ").font(LTFont.ui(18, weight: .heavy)).foregroundStyle(LTColor.limeInk).frame(maxWidth: .infinity).frame(height: 58)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous))
            }.buttonStyle(HVPress(scale: 0.98)).padding(.horizontal, 16).padding(.bottom, 20)
        }
    }
}

// F-A-18(段階19):前の「長押しで はじめる」(OBGoV134 ・ 回る 刻印の 輪)は 消した。はじめるは OBDialGoV143 だけ。
