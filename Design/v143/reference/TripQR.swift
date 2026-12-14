import SwiftUI
import CoreImage.CIFilterBuiltins

// Trip ごとの QR と、見せるためのコード（OSA-7K2Q）— 参考実装（指示書 4-21）
//
// モック（lattag_v143.html）では
//   ・QR の中身：https://lattag.app/t/OSA-XXXX
//   ・XXXX：「行き先|はじまり|おわり」の FNV-1a ハッシュから4文字
// ですが、本番ではこのまま使わないこと：
//   ・同じ日に同じ場所へ行く別のグループと同じコードになる／推測できる
//   ・lattag.app のドメインと Universal Links がまだない（Phase 0 で確認）
// 本番の QR の中身は、いまの招待リンク（later://join?shareUrl=<CloudKit の共有URL> など、今のアプリが作っているもの）
// をそのまま入れる。ドメインができたら、そのURLに切りかえる（どちらにするかは指示書 6 で確認）。
// 見せるコードは、Trip の一意な ID（CKRecord.ID.recordName など）から作る（下の TripShortCode）。

enum LattagQR {
    /// 誤り訂正 H（3割まで欠けても読める）。点は #0B0D06、地は白
    static func image(for text: String, scale: CGFloat = 12) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "H"
        guard let out = f.outputImage else { return nil }
        let colored = out.applyingFilter("CIFalseColor", parameters: [
            "inputColor0": CIColor(red: 11 / 255, green: 13 / 255, blue: 6 / 255),
            "inputColor1": CIColor(red: 1, green: 1, blue: 1)
        ])
        let scaled = colored.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// QR ＋ まんなかに Lattag の#（QR の幅の 20%）。読み上げは「QRコード」＋中身の説明
struct TripQRView: View {
    let text: String
    var size: CGFloat = 196

    var body: some View {
        ZStack {
            if let img = LattagQR.image(for: text) {
                Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
            }
            let l = size * 0.2
            RoundedRectangle(cornerRadius: (l + 6) * 0.26, style: .continuous).fill(.white)
                .frame(width: l + 6, height: l + 6)
            RoundedRectangle(cornerRadius: l * 0.24, style: .continuous).fill(LTColor.lime)
                .frame(width: l, height: l)
            Image("HashGlyph").renderingMode(.template).resizable().scaledToFit()
                .foregroundStyle(LTColor.limeInk)
                .frame(width: l * 0.6)
        }
        .frame(width: size, height: size)
        .padding(10)
        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel("QRコード")
        .accessibilityValue("読みこむと、このTripに参加できる")
        .accessibilityAddTraits(.isImage)
    }
}

enum TripShortCode {
    /// 行き先 → 3文字（モックと同じ表。ない行き先は "TRP"）
    static let destinationCode: [String: String] = [
        "京都": "KYO", "大阪": "OSA", "沖縄": "OKA", "北海道": "HKD", "東京": "TYO", "福岡": "FUK", "名古屋": "NGO",
        "金沢": "KMQ", "広島": "HIJ", "箱根": "HKN", "横浜": "YOK", "神戸": "UKB", "仙台": "SDJ",
        "修学旅行": "SCH", "部活の合宿": "CMP", "卒業旅行": "GRD", "近所": "NBR", "遠足": "EXC", "文化祭": "FES",
        "オープンキャンパス": "OPC", "花火大会": "HNB", "初詣": "HTM", "海": "SEA", "誕生日": "BDY",
        "テーマパーク": "PRK", "スキー合宿": "SKI", "ライブ遠征": "LIV"
    ]

    /// O・I・0・1 は使わない（読みまちがえないように）
    private static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    /// 例：make(destination: "大阪", uniqueID: record.recordID.recordName) → "OSA-7K2Q"
    /// 見せるためだけのコード。参加の判定には使わない（判定は QR／リンクの中身で）
    static func make(destination: String, uniqueID: String) -> String {
        var h: UInt32 = 2166136261
        for s in uniqueID.unicodeScalars {
            h ^= s.value
            h = h &* 16777619
        }
        var k = ""
        for _ in 0..<4 {
            k.append(alphabet[Int(h % 32)])
            h /= 32
        }
        return (destinationCode[destination] ?? "TRP") + "-" + k
    }
}
