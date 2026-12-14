import XCTest
@testable import Later_再度

final class TripCodeV148Tests: XCTestCase {
    func testNormalizeAcceptsLowercaseNoHyphenSpacesAndFullWidth() {
        for s in ["OSA-7Q2K", "osa7q2k", "osa 7q2k", "ＯＳＡ－７Ｑ２Ｋ", " OSA–7Q2K "] {
            XCTAssertEqual(TripCodeV148.normalize(s), "OSA7Q2K", s)
        }
    }
    func testNormalizeRejectsConfusableAndWrongShapes() {
        // 0 O 1 I L は 後ろの 4文字に 使わない
        for s in ["", "OSA-7Q2", "OSA-7Q2KK", "OSA-0Q2K", "OSA-OQ2K", "OSA-1Q2K", "OSA-IQ2K", "OSA-LQ2K", "12A-7Q2K", "meadow95", "hikari-2741"] {
            XCTAssertNil(TripCodeV148.normalize(s), s)
        }
    }
    func testAutoHyphenOnlyForKnownDestinations() {
        XCTAssertEqual(TripCodeV148.autoFormat("osa7"), "OSA-7")
        XCTAssertEqual(TripCodeV148.autoFormat("osa7q2kz"), "OSA-7Q2K")   // 4文字まで
        XCTAssertEqual(TripCodeV148.autoFormat("OSA-7q2k"), "OSA-7Q2K")
        XCTAssertEqual(TripCodeV148.autoFormat("osa"), "osa")             // 3文字の うちは そのまま
        XCTAssertEqual(TripCodeV148.autoFormat("meadow95"), "meadow95")   // 合言葉は さわらない
        XCTAssertEqual(TripCodeV148.autoFormat("hikari-2741"), "hikari-2741")
        XCTAssertEqual(TripCodeV148.autoFormat("osa0"), "osa0")           // 0 は 使えない 字 → 合言葉あつかい
    }
    func testKnownDestinationsComeFromTheAppsOwnList() {
        XCTAssertTrue(TripCodeV148.isKnownDest("OSA7Q2K"))
        XCTAssertTrue(TripCodeV148.isKnownDest("TRP7Q2K"))
        XCTAssertFalse(TripCodeV148.isKnownDest("MEA7Q2K"))
    }
    func testDisplay() { XCTAssertEqual(TripCodeV148.display("OSA7Q2K"), "OSA-7Q2K") }
}
