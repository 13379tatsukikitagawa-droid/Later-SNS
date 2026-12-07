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
