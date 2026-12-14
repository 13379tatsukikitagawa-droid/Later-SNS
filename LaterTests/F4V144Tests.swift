import Testing
import SwiftUI
import CoreImage
@testable import Later_再度

@MainActor
struct F4V144Tests {
    private func decode(_ text: String, correction: LattagQR.Correction, px: CGFloat = 200, scale: CGFloat = 3) -> String? {
        let view = TripStyledQR(text: text, correction: correction).frame(width: px, height: px)
        let r = ImageRenderer(content: view); r.scale = scale
        guard let cg = r.cgImage else { return nil }
        // CIDetector(シミュレータでも 動く)。iPhone の カメラと 同じ 種類の 読みとり
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        return (detector?.features(in: CIImage(cgImage: cg)).first as? CIQRCodeFeature)?.messageString
    }

    @Test func styledQRIsReadableShortLinkH() {
        let url = TripLinkV143.shortURL(token: "abcdEFGH1234")
        #expect(decode(url, correction: .h) == url)                 // 点の 角が 丸くても 読める(Vision)
        #expect(decode(url, correction: .h, px: 120, scale: 2) == url)   // 小さく 印刷されても
    }

    @Test func styledQRIsReadableLongLinkM() {
        let long = "later://join?shareUrl=https://www.icloud.com/share/048QUuOQglIyxDdrKDRVre3wg"
        #expect(decode(long, correction: .m) == long)
    }

    @Test func stubDatesAndSequenceTiming() {
        var c = Calendar(identifier: .gregorian); c.timeZone = .current
        let s = c.date(from: DateComponents(year: 2026, month: 11, day: 26))!, e = c.date(from: DateComponents(year: 2026, month: 11, day: 28))!
        #expect(TripStubRulesV144.dates(start: s, end: e) == "11.26 → 11.28")
        #expect(IssueSequenceV144.liftSeconds == 0.30 && IssueSequenceV144.printSteps == 12)
        // 印刷 0.78秒 = 12段 × 0.065
        #expect(abs(Double(IssueSequenceV144.printSteps) * IssueSequenceV144.stepSeconds - 0.78) < 0.001)
    }

    @Test func reduceMotionSkipsToDone() async {
        let seq = IssueSequenceV144()
        var done = false
        await seq.run(reduceMotion: true) { done = true }
        #expect(done && seq.phase == .done && seq.printed == 1)
    }
}
