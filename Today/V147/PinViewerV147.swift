// v147 S8:大きく 見る。見本:design/v147/reference/PinViewer.swift
// PinViewerV147.swift — Lattag v146
// ピンを大きく見る：舞台のまん中のプリントが、その場所から大きくなる（matchedGeometryEffect）。
// ・横になぞる → 次のピン（コツ）／下になぞる・外を押す・× → とじる。とじると、見ていた1枚が舞台のまん中へ帰る
// ・下に「11.18 · 16時間20分待った」と点。自分のピンの時だけ［ピンを外す］
// モック：parts/app.js の pvOpen / pvStep / pvClose / pvUnpin

import SwiftUI

struct PinViewerV147: View {
    let owner: String
    let pins: [PinnedPhotoV147]
    @Binding var index: Int
    let namespace: Namespace.ID
    var mine = false
    var onClose: () -> Void
    var onUnpin: (PinnedPhotoV147) -> Void = { _ in }

    @State private var dragY: CGFloat = 0
    @State private var dir: CGFloat = 1
    @State private var pageTick = 0
    @State private var askUnpin = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pin: PinnedPhotoV147 { pins[min(index, pins.count - 1)] }

    var body: some View {
        ZStack {
            Color.black.opacity(0.95 * (1 - min(max(dragY, 0) / 500, 0.6)))   // 95%：うしろの字が透けない
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)                              // 外を押すと、とじる

            VStack(spacing: 0) {
                Spacer().frame(height: 96)
                PrintCardV147(pin: pin, width: 301, showTags: true)
                    .id(pin.id)
                    .matchedGeometryEffect(id: "pin-\(owner)-\(pin.id)", in: namespace)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .offset(x: 34 * dir).combined(with: .opacity),
                        removal: .offset(x: -34 * dir).combined(with: .opacity)))
                    .offset(y: max(0, dragY))
                    .gesture(drag)
                    .accessibilityLabel("\(PinFormatV147.day(pin.takenAt))の写真")
                    .accessibilityAdjustableAction { d in page(d == .increment ? 1 : -1) }

                VStack(spacing: 12) {
                    Text("\(PinFormatV147.day(pin.takenAt)) · \(PinFormatV147.waited(pin.waited))")
                        .font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink)
                    if pins.count > 1 { dots }
                }
                .padding(.top, 22)
                .opacity(dragY > 10 ? 0 : 1)
                Spacer()
                if mine {
                    Button { LTPressRules.fire(haptic: .tap) { if pin.isOlderThan7Days() { askUnpin = true } else { onUnpin(pin) } } } label: {
                        Label("ピンを外す", systemImage: "pin.slash").font(LTFont.ui(14, weight: .heavy))
                            .padding(.horizontal, 18).frame(height: 44)
                            .background(Color(white: 0.08), in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(0.08)))
                    }
                    .padding(.bottom, 58)
                }
            }
            .frame(maxWidth: .infinity)

            VStack {                                                           // ガラスはこの × だけ
                HStack { Spacer(); CloseGlassButtonV147(action: onClose) }.padding(.top, 56).padding(.trailing, 16)
                Spacer()
            }
        }
        .alert("ピンを外しますか？", isPresented: $askUnpin) {
            Button("やめる", role: .cancel) {}
            Button("外す", role: .destructive) { onUnpin(pin) }
        } message: {
            Text("7日をすぎているので、外すと消えます。カレンダーの1枚はのこります。")
        }
        .accessibilityAction(.escape, onClose)
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(pins.indices, id: \.self) { i in
                Capsule().fill(i == index ? Color.white : Color.white.opacity(0.28)).frame(width: i == index ? 16 : 6, height: 6)
            }
        }
        .animation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.3), value: index)
        .accessibilityHidden(true)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in if v.translation.height > abs(v.translation.width) { dragY = v.translation.height } }
            .onEnded { v in
                let dx = v.translation.width, dy = v.translation.height
                if dy > 70, dy > abs(dx) { onClose(); return }                   // 下になぞる → とじる
                withAnimation(.spring(duration: 0.35)) { dragY = 0 }
                if abs(dx) > 40, abs(dx) > abs(dy) { page(dx < 0 ? 1 : -1) }    // 横 → 次のピン
            }
    }

    private func page(_ d: Int) {
        let ni = index + d
        guard pins.indices.contains(ni) else { return }                        // はしでは動かない（少しだけはねる）
        dir = CGFloat(d)
        withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.28)) { index = ni }
        pageTick += 1; LTHaptics.play(.select)
    }
}

/// 上に浮かぶボタンだけガラス（iOS 26 は Liquid Glass、それより前は material）
struct CloseGlassButtonV147: View {
    var action: () -> Void
    var body: some View {
        Button { LTPressRules.fire(haptic: .tap) { action() } } label: {
            Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).frame(width: 40, height: 40)
        }
        .modifier(GlassCircleV147())
        .accessibilityLabel("とじる")
    }
}
struct GlassCircleV147: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.glassEffect(.regular.interactive(), in: .circle) }
        else { content.background(.ultraThinMaterial, in: Circle()) }
    }
}
