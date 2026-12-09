import SwiftUI
import CoreImage.CIFilterBuiltins

// v143 Phase 1:Trip ごとの QR と、見せる ための コード(OSA-7K2Q)。
// QR の 中身は 呼ぶ 側が 決める(決定 2026-11-28):Worker の 短い リンク(期限つき・誤り訂正 H)。
// 参加画面が 開かない 時は 長い later://join?shareUrl=… に して 誤り訂正を M に する(点が 細かく なりすぎない ように)。

enum LattagQR {
    enum Correction: String {
        case m = "M"   // 長い リンク(later://join?shareUrl=…)用。点が 細かく なりすぎない
        case h = "H"   // 短い リンク用(3割まで 欠けても 読める。まんなかに # を 置ける)
    }

    /// 点は #0B0D06、地は 白
    static func image(for text: String, correction: Correction = .h, scale: CGFloat = 12) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = correction.rawValue
        guard let out = filter.outputImage else { return nil }
        let colored = out.applyingFilter("CIFalseColor", parameters: [
            "inputColor0": CIColor(red: 11 / 255, green: 13 / 255, blue: 6 / 255),
            "inputColor1": CIColor(red: 1, green: 1, blue: 1),
        ])
        let scaled = colored.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// QR + まんなかに Lattag の #(QR の幅の 20%)。読み上げは「QRコード」+ 何が できるか
struct TripQRView: View {
    let text: String
    var correction: LattagQR.Correction = .h
    var size: CGFloat = 196
    /// 自分の QR(Friend申請)の 時は 一言を 変える
    var spokenValue = "読みこむと、このTripに参加できる"

    var body: some View {
        ZStack {
            if let img = LattagQR.image(for: text, correction: correction) {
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
        .accessibilityValue(spokenValue)
        .accessibilityAddTraits(.isImage)
    }
}

enum TripShortCode {
    /// 行き先 → 3文字(ない 行き先は "TRP")
    static let destinationCode: [String: String] = [
        "京都": "KYO", "大阪": "OSA", "沖縄": "OKA", "北海道": "HKD", "東京": "TYO", "福岡": "FUK", "名古屋": "NGO",
        "金沢": "KMQ", "広島": "HIJ", "箱根": "HKN", "横浜": "YOK", "神戸": "UKB", "仙台": "SDJ",
        "修学旅行": "SCH", "部活の合宿": "CMP", "卒業旅行": "GRD", "近所": "NBR", "遠足": "EXC", "文化祭": "FES",
        "オープンキャンパス": "OPC", "花火大会": "HNB", "初詣": "HTM", "海": "SEA", "誕生日": "BDY",
        "テーマパーク": "PRK", "スキー合宿": "SKI", "ライブ遠征": "LIV",
        // 英語の 行き先(Localizable.xcstrings の 英語と 同じ)
        "Kyoto": "KYO", "Osaka": "OSA", "Okinawa": "OKA", "Hokkaido": "HKD", "Tokyo": "TYO", "Fukuoka": "FUK", "Nagoya": "NGO",
        "Kanazawa": "KMQ", "Hiroshima": "HIJ", "Hakone": "HKN", "Yokohama": "YOK", "Kobe": "UKB", "Sendai": "SDJ",
        "School trip": "SCH", "Club camp": "CMP", "Grad trip": "GRD", "Nearby": "NBR", "Field trip": "EXC", "School festival": "FES",
        "Open campus": "OPC", "Fireworks": "HNB", "New Year visit": "HTM", "Beach": "SEA", "Birthday": "BDY",
        "Theme park": "PRK", "Ski camp": "SKI", "Concert trip": "LIV",
    ]

    /// O・I・0・1 は 使わない(読みまちがえない ように)
    private static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    /// 例:make(destination: "大阪", uniqueID: group.id.uuidString) → "OSA-7K2Q"
    /// 見せる ためだけの コード。参加の 判定には 使わない(判定は QR / リンクの 中身で)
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
