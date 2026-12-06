import SwiftUI

/// Design System の 色。F-Z-07:色の 正は LTColor。ここは 名前の 付けかえ だけ。
/// 禁止の 緑(film ・ filmLight ・ filmPale ・ liveGreen)と 金は 消した。新しい 色は 作らない。
enum LGColor {
    static let lime = LTColor.lime
    static let body = LaterColor.body
    static let red = LaterColor.red
    /// 写真の 日付の 印字 だけ
    static let stamp = LTColor.stamp

    static let dayHomeBackground = LaterColor.Day.homeBackground
    static let dayInk = LTColor.paperInk
    static let nightBackground = LTColor.bg
    static let nightCard = LTColor.surface2
    static let nightText = Color.white

    static let stickers = LaterColor.stickerColors
}
