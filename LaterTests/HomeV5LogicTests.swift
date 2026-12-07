import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import Later_再度

@MainActor
struct HomeV5LogicTests {
    private let group = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

    // MARK: - どの状態で v5 を出すか

    @Test func v5ShowsOnlyAfterTheFirstShot() {
        let shot = Date()
        for state in [HomeState.ready(shotAt: shot), .opened(shotAt: shot), .more(shotAt: shot, remaining: 2)] {
            #expect(state.usesGroupHome, "\(state) は v5")
        }
        for state in [HomeState.first, .dawn, .night, .rest, .deciding(shotAt: shot)] {
            #expect(!state.usesGroupHome, "\(state) は v5 にしない")
        }
    }

    // MARK: - 解禁

    // MARK: - モザイクの段階・時間割

    @Test func mosaicLevelsGetFiner() {
        #expect(MosaicLevel.l0.grid?.columns == 6 && MosaicLevel.l0.grid?.rows == 13)
        #expect(MosaicLevel.l1.grid?.columns == 11 && MosaicLevel.l1.grid?.rows == 24)
        #expect(MosaicLevel.l2.grid?.columns == 22 && MosaicLevel.l2.grid?.rows == 48)
        #expect(MosaicLevel.l3.grid == nil)
        #expect(MosaicLevel.l0 < .l1 && MosaicLevel.l1 < .l2 && MosaicLevel.l2 < .l3)
    }

    // MARK: - 触覚・押し方

    @Test func hapticPatternsPulseOnTheEvenSegments() {
        let pulses = HomeHapticPattern.pulses(HomeHapticPattern.switchScreen)
        #expect(pulses.count == 2)
        #expect(pulses[0].time == 0)
        #expect(abs(pulses[1].time - 0.070) < 1e-9)
        let para = HomeHapticPattern.pulses(HomeHapticPattern.unlockTile)
        #expect(para.count == 4)
        #expect(para.map(\.intensity) == para.map(\.intensity).sorted())
        #expect(HomeHapticPattern.pulses(HomeHapticPattern.pageStop).count == 1)
        #expect(HomeHapticPattern.pulses([]).isEmpty)
    }

    // MARK: - ハッシュタグのランキング

    private func entry(_ id: String, tags: [String], day: String = "2026-10-25") -> MondoEntry {
        MondoEntry(id: id, mondoID: "m-\(id)", name: id, place: nil, tags: tags, dayKey: day, toneHex: nil, isMine: false)
    }

    // MARK: - 位置の共有

    @Test func locationModeCyclesOffShotPlaceNowOff() {
        let all = GroupLocationMode.allCases
        #expect(GroupLocationMode.off.next(available: all) == .shotPlace)
        #expect(GroupLocationMode.shotPlace.next(available: all) == .now)
        #expect(GroupLocationMode.now.next(available: all) == .off)
    }

    @Test func nowModeIsHeldBackByDefaultForSafety() {
        #expect(LocationPolicy.nowModeEnabled == false)
        #expect(GroupLocationMode.available == [.off, .shotPlace])
        #expect(GroupLocationMode.shotPlace.next() == .off)
        // 古い値が残っていても、使えないモードはオフとして扱う
        #expect(GroupLocationMode.now.next(available: [.off, .shotPlace]) == .off)
    }

    @Test func locationDefaultsToOffPerGroup() {
        let suite = UserDefaults(suiteName: "HomeV5LogicTests-\(UUID().uuidString)")!
        #expect(LocationShareStore.mode(for: group, defaults: suite) == .off)
        LocationShareStore.setMode(.shotPlace, for: group, defaults: suite)
        #expect(LocationShareStore.mode(for: group, defaults: suite) == .shotPlace)
        #expect(LocationShareStore.mode(for: UUID(), defaults: suite) == .off)
        LocationShareStore.setMode(.off, for: group, defaults: suite)
        #expect(LocationShareStore.mode(for: group, defaults: suite) == .off)
    }

    @Test func locationIsRoundedToAbout500MetreCells() {
        let cell = LocationRounding.cell(latitude: 35.66921, longitude: 139.70123)
        #expect(cell.latitude == 35.670)
        #expect(cell.longitude == 139.700)
        #expect(LocationRounding.round(35.6642) == 35.665)
        #expect(LocationRounding.round(-33.8688) == -33.870)
        // 丸めた値をもう一度丸めても変わらない
        #expect(LocationRounding.round(LocationRounding.round(35.6642)) == 35.665)
        // 格子の中の別の点は、同じ値になる(正確な位置は残らない)
        #expect(LocationRounding.round(35.6626) == LocationRounding.round(35.6674))
    }

    @Test func roundedValuesNeverLeakMoreThanThreeDecimals() {
        for value in [35.123456, 139.987654, -0.000123, 12.3456789] {
            let rounded = LocationRounding.round(value)
            #expect(abs(rounded * 1000 - (rounded * 1000).rounded()) < 1e-6)
            #expect(abs(rounded - value) <= LocationPolicy.gridStep / 2 + 1e-9)
        }
    }

    @Test func distanceBetweenCells() {
        let a = LocationRounding.cell(latitude: 35.6812, longitude: 139.7671)
        let b = LocationRounding.cell(latitude: 35.6895, longitude: 139.6917)
        let km = LocationRounding.distanceKm(from: a, to: b)
        #expect(km > 6.5 && km < 7.5)
        #expect(LocationRounding.distanceKm(from: a, to: a) == 0)
        #expect(LocationRounding.distanceText(0.64) == "0.6 km")
    }

    @Test func nowPinsFadeAfterAnHourWithoutUpdates() {
        let now = Date(timeIntervalSinceReferenceDate: 10_000)
        #expect(LocationPolicy.pinOpacity(updatedAt: now.addingTimeInterval(-60), now: now) == 1)
        #expect(LocationPolicy.pinOpacity(updatedAt: now.addingTimeInterval(-2700), now: now) == 0.5)
        #expect(LocationPolicy.pinOpacity(updatedAt: now.addingTimeInterval(-3600), now: now) == 0)
        #expect(LocationPolicy.pinOpacity(updatedAt: now.addingTimeInterval(-9000), now: now) == 0)
    }

    // MARK: - モザイク用の小さな画像

    private func solidJPEG(_ color: UIColor, size: CGSize = CGSize(width: 300, height: 400)) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        return image.jpegData(compressionQuality: 0.9)!
    }

    private func centerPixel(_ image: UIImage) -> (r: Int, g: Int, b: Int) {
        let cg = image.cgImage!
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(cg, in: CGRect(x: -cg.width / 2, y: -cg.height / 2, width: cg.width, height: cg.height))
        return (Int(pixel[0]), Int(pixel[1]), Int(pixel[2]))
    }

    @Test func tinyImageIs22By48AndSmall() throws {
        let tiny = try #require(MosaicRenderer.makeTiny(from: solidJPEG(.orange)))
        let image = try #require(UIImage(data: tiny))
        #expect(image.cgImage?.width == 22)
        #expect(image.cgImage?.height == 48)
        #expect(tiny.count < 4_000)
    }

    @Test func tinyImageKeepsTheColourOfThePhoto() throws {
        let sunset = try #require(MosaicRenderer.makeTiny(from: solidJPEG(UIColor(red: 1, green: 0.55, blue: 0.2, alpha: 1))))
        let night = try #require(MosaicRenderer.makeTiny(from: solidJPEG(UIColor(red: 0.1, green: 0.2, blue: 0.7, alpha: 1))))
        let warm = centerPixel(try #require(UIImage(data: sunset)))
        let cold = centerPixel(try #require(UIImage(data: night)))
        #expect(warm.r > warm.b + 80)
        #expect(cold.b > cold.r + 80)
    }

    @Test func mosaicLevelsRenderAtTheirGridSize() throws {
        let tiny = try #require(MosaicRenderer.makeTiny(from: solidJPEG(.systemTeal)))
        for (level, columns, rows) in [(MosaicLevel.l0, 6, 13), (.l1, 11, 24), (.l2, 22, 48)] {
            let image = try #require(MosaicRenderer.image(fromTiny: tiny, key: "t-\(level.rawValue)", level: level))
            #expect(image.cgImage?.width == columns)
            #expect(image.cgImage?.height == rows)
        }
        #expect(MosaicRenderer.image(fromTiny: tiny, key: "t-3", level: .l3) == nil)
    }

    @Test func brokenTinyDataGivesNoImage() {
        #expect(MosaicRenderer.makeTiny(from: Data([1, 2, 3])) == nil)
        #expect(MosaicRenderer.image(fromTiny: Data([1, 2, 3]), key: "broken", level: .l0) == nil)
    }

    @Test func aspectFillCoversTheTarget() {
        let rect = MosaicRenderer.aspectFillRect(imageSize: CGSize(width: 300, height: 400), in: CGSize(width: 22, height: 48))
        #expect(rect.height >= 48 - 1e-9)
        #expect(rect.width >= 22 - 1e-9)
        #expect(abs(rect.midX - 11) < 1e-9 && abs(rect.midY - 24) < 1e-9)
    }

    // MARK: - 撮影のあとの合図

}
