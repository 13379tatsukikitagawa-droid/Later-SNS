import SwiftUI
import UIKit

// v147 S6/S9:プロフィールの 頭 = 大きな チェキ(Friend と 自分で 同じ)。幅 280・写真 3:4(256×341)・名前は 白い ふちに 手書き(Yusei Magic 30pt・入らない 時は 20pt まで)・日付は 写真の 右下。
// 写真が ない 人は その 人の 色と 大きな 頭文字。ななめに しない。見本:design/v147/reference/ProfileHeroCard.swift

struct ProfileHeroCardV147: View {
    enum Ring { case none, new, pending }

    let name: String
    let initial: String
    let hue: AvatarHueV147
    let photo: UIImage?
    let photoDate: Date?
    var ring: Ring = .none
    /// v148:BeReal の 順に したので 幅 240pt(写真 216×288・名前の ふち 54pt)。Friend も 同じ
    var width: CGFloat = 240
    var nameSize: CGFloat = 30
    var develop = false               // はじめて 見る 写真だけ true(1.5秒)
    var action: (() -> Void)? = nil   // Friend:ストーリー(輪が ある 時だけ)/ 自分:写真を 変える

    @State private var t: Double
    @State private var veil: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(name: String, initial: String, hue: AvatarHueV147, photo: UIImage?, photoDate: Date?, ring: Ring = .none, width: CGFloat = 240, nameSize: CGFloat = 30, develop: Bool = false, action: (() -> Void)? = nil) {
        self.width = width; self.nameSize = nameSize
        self.name = name; self.initial = initial; self.hue = hue; self.photo = photo; self.photoDate = photoDate
        self.ring = ring; self.develop = develop; self.action = action
        let d = develop && photo != nil
        _t = State(initialValue: d ? 0 : 1); _veil = State(initialValue: d ? 1 : 0)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button { action?() } label: { photoArea }.buttonStyle(PressScaleV147(scale: 0.985)).disabled(action == nil)
            // S117G:手書きの 名前(Yusei)を やめ SF の semibold(Apple の 名前の 札と 同じ)
            Text(name).font(LTFont.fixed(nameSize * 0.72, weight: .semibold)).foregroundStyle(Color(hex6: 0x2B2823))
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6).frame(height: width >= 280 ? 60 : 54)
                .accessibilityAddTraits(.isHeader)
        }
        .padding([.top, .horizontal], 12)
        .frame(width: width)
        .background { RoundedRectangle(cornerRadius: 7).fill(LTColor.chekiFrame).shadow(color: .black.opacity(0.4), radius: 24, y: 12) }     // S117G:影は やわらかく
        .overlay { ringView }
        .onAppear {
            guard develop, photo != nil, !reduceMotion else { t = 1; veil = 0; return }
            withAnimation(.easeInOut(duration: 0.5).delay(0.15)) { veil = 0 }
            withAnimation(.linear(duration: 1.5).delay(0.15)) { t = 1 }
        }
        // v149 P3:写真を かえて 保存した 時だけ(develop が false → true)。膜の 下から 1.5秒で 現像。視差効果を へらす 時は そのまま きりかえ
        .onChange(of: develop) { _, on in
            guard on, photo != nil, !reduceMotion else { t = 1; veil = 0; return }
            t = 0; veil = 1
            withAnimation(.easeInOut(duration: 0.5).delay(0.15)) { veil = 0 }
            withAnimation(.linear(duration: 1.5).delay(0.15)) { t = 1 }
        }
    }

    private var photoW: CGFloat { width - 24 }
    private var photoH: CGFloat { (photoW * 4 / 3).rounded() }

    private var photoArea: some View {
        ZStack(alignment: .bottomTrailing) {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill().frame(width: photoW, height: photoH).clipped()
                    .modifier(DevelopEffect(t: t))
                    .overlay(Develop.veilColor.opacity(veil))
            } else {
                Rectangle().fill(hue.gradient)
                    .overlay(Text(initial).font(.system(size: width >= 280 ? 104 : 96, weight: .heavy)).foregroundStyle(.white).shadow(color: .black.opacity(0.18), radius: 10, y: 2))
            }
            FilmGrain(opacity: 0.18)
            if let photoDate, photo != nil {
                Text(PinFormatV147.stamp(photoDate)).font(LTFont.stamp(13)).foregroundStyle(LTColor.stamp).padding(.trailing, 12).padding(.bottom, 10)
            }
        }
        .frame(width: photoW, height: photoH)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .accessibilityElement()
        .accessibilityLabel(ring == .none ? "\(name)の写真" : "\(name)のきのうの写真を見る")
    }

    @ViewBuilder private var ringView: some View {
        switch ring {
        case .new:     RoundedRectangle(cornerRadius: 13).strokeBorder(LTColor.lime, lineWidth: 2.5).padding(-8.5)
        case .pending: RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).padding(-7.5)
        case .none:    EmptyView()
        }
    }
}
