import Foundation

// F-F-13(段階18):前の Trip パス(TripPassView)は 使われない 古い 画面なので 消した。
// Trip の QR の カードは InviteQROverlay(GroupSheet の「QR」)と TripQRChekiHostV147。ここには 招待 URL の 決まりだけ のこす。

/// Trip の 招待 URL(`https://<招待リンクの ドメイン>/t/<key>`)。QR の 中身(F-F-11)
enum TripKeyLink {
    static func url(forKey key: String) -> String { AppLinks.tripLink(key: key) }

    /// `https://<ドメイン>/t/<key>` から key(前の firebaseapp.com の リンクも)。ちがう URL なら nil
    static func key(from text: String) -> String? {
        guard let url = URL(string: text), case .trip(let token)? = AppLinks.parse(url) else { return nil }   // v108:どの ドメインでも
        return token
    }
}
