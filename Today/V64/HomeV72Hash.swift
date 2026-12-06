import SwiftUI

// P17(v73)+ P22-A(v78):Home の 主役 = アプリアイコンと 同じ 大きな「#」+ 黄緑の シャッターボタン。
// 正解:`prompts/reference/PROMPT_v73.md` §1 ・ `PROMPT_v78.md` A。座標は カードの 中(= 画面の y − 178)。動かない ので `drawingGroup`。

/// アプリアイコンの #(4本の 角丸の 棒)。`rect` いっぱいに(アイコンの 632 × 632 の 比で)
struct HV72HashShape: Shape {
    func path(in r: CGRect) -> Path {
        let k = r.width / 632
        var p = Path()
        for b in [CGRect(x: 0, y: 124, width: 632, height: 104), CGRect(x: 0, y: 404, width: 632, height: 104),
                  CGRect(x: 124, y: 0, width: 104, height: 632), CGRect(x: 404, y: 0, width: 104, height: 632)] {
            p.addRoundedRect(in: CGRect(x: r.minX + b.minX * k, y: r.minY + b.minY * k, width: b.width * k, height: b.height * k),
                             cornerSize: CGSize(width: 52 * k, height: 52 * k))
        }
        return p
    }
}

/// 大きな #(横の 棒は 画面の 左右の はしまで ・ レンズの まわりは 半径 126 を 黒で 切る)
struct HV72Hash: View {
    let width: CGFloat
    /// レンズの 中心(この View の 中の y)
    let cy: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let cx = size.width / 2
            let g = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color(hex: "D4F870"), Color(hex: "B9E84A")]),
                                                           startPoint: CGPoint(x: 0, y: cy - 213), endPoint: CGPoint(x: 0, y: cy + 201))
            let t: CGFloat = 74, r: CGFloat = 37
            // よこ(左右は 画面の 外まで)
            for y in [cy - 130, cy + 130] {
                ctx.fill(Path(roundedRect: CGRect(x: -40, y: y - t / 2, width: size.width + 80, height: t), cornerRadius: r), with: g)
            }
            // たて(上は 上の 棒の 上 46 ・ 下は 下の 棒の 下 34)
            for x in [cx - 130, cx + 130] {
                ctx.fill(Path(roundedRect: CGRect(x: x - t / 2, y: cy - 213, width: t, height: 414), cornerRadius: r), with: g)
            }
            // レンズの まわり:半径 126 を 黒で
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 126, y: cy - 126, width: 252, height: 252)), with: .color(.black))
        }
        .frame(width: width, height: 440)
        .drawingGroup()
        .allowsHitTesting(false)
    }
}

