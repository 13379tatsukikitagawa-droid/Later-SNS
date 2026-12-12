#if DEBUG
import SwiftUI

/// 小さな プレビュー画面:書体 ・ バイブ 15種類 ・ ガラス ・ 押せる ボタン ・ 動き を 確かめる。
/// 段階60:前の 名前の 層(LGColor ・ LGMotion ・ LGPressable)を 消したので、今の 入口(LTColor ・ Typo ・ .lt ・ LTMotion)で 見る
struct DesignSystemPreview: View {
    private let kinds: [Haptics.Kind] = [.tick, .sel, .pop, .click, .soft, .thud, .warn, .success, .shutter, .land, .heart, .projector, .buzz, .rumble, .vui]
    @State private var big = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("書体").font(Typo.label(11)).foregroundStyle(.secondary)
                Text(Brand.name).font(Typo.ui(900, 32)).tracking(-2.1)
                Text("Yesterday, together.").font(Typo.title(28, italic: true))
                Text("放課後クラブ ゆい").font(Typo.title(24))
                Text("GROUPS · NOV 12").font(Typo.label(12))
                Text("Yui ゆい").font(LF.hand(34))
                Text("ゆい").font(Typo.mincho(30))
                Text("ゆい(Klee One)").font(LTFont.face(.klee, 20))
                if !LGFont.missingFonts().isEmpty { Text("未登録: \(LGFont.missingFonts().joined(separator: ", "))").foregroundStyle(LTColor.danger) }

                Text("バイブ(実機のみ)").font(Typo.label(11)).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(kinds, id: \.rawValue) { k in
                        Button(k.rawValue) { Haptics.play(k, gap: 0) }
                            .buttonStyle(.lt(.button, haptic: nil))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(LTColor.lime, in: Capsule())
                            .foregroundStyle(LTColor.limeInk)
                            .font(Typo.label(12))
                    }
                }

                Text("ガラス ・ 押す").font(Typo.label(11)).foregroundStyle(.secondary)
                ZStack {
                    LinearGradient(colors: [LTColor.limeLo, LTColor.lime, LTColor.tagPink], startPoint: .topLeading, endPoint: .bottomTrailing)
                    HStack(spacing: 14) {
                        Text("glass").font(Typo.ui(800, 15)).padding(.horizontal, 22).frame(height: 44).ltGlass(in: Capsule())
                        Button { big.toggle() } label: {
                            Text(big ? "pressed" : "press").font(Typo.ui(800, 15)).padding(.horizontal, 22).frame(height: 44)
                        }
                        .buttonStyle(.lt(.icon))
                        .ltGlass(in: Capsule(), interactive: true)
                    }
                }
                .frame(height: 140).clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

                Text("動き").font(Typo.label(11)).foregroundStyle(.secondary)
                HStack {
                    ForEach(LTMotion.roles, id: \.name) { m in
                        Circle().fill(LTColor.lime).frame(width: 26, height: 26)
                            .offset(x: big ? 18 : -18)
                            .animation(m.animation, value: big)
                    }
                }
            }
            .padding(16)
        }
    }
}
#endif
