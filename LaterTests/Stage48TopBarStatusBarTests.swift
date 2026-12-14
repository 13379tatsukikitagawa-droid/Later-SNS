import Testing
import Foundation
import CoreGraphics
@testable import Later_再度

// 段階48:SE(ホームボタンの 端末)で 上の バーが ステータスバー(時計)と 重なり「Lattag」が 見えなかった。
// 本物の 起動では 上の セーフエリアが 20pt あり 重ならない。重なって いたのは 見本どりの 窓(-debugRoute):
// 下の 画面が ステータスバーを 隠して セーフエリアが 0 に なり、さらに ノッチ端末用の アイランドを 描いて 題を かくして いた。

private enum Stage48Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }
}

struct Stage48TopBarStatusBarTests {
    @Test("ホームボタンの 端末で ステータスバーが 隠れて いる 時 だけ、20pt に なるまで 足す")
    func extraTopOnlyForHomeButton() {
        #expect(DebugDeviceChrome.extraTop(windowTop: 0, windowBottom: 0) == 20)
        #expect(DebugDeviceChrome.extraTop(windowTop: 20, windowBottom: 0) == 0)      // 本物の ステータスバーが ある:2重に しない
        #expect(DebugDeviceChrome.extraTop(windowTop: 59, windowBottom: 34) == 0)     // ノッチ / アイランドの 端末
        #expect(DebugDeviceChrome.extraTop(windowTop: 0, windowBottom: 34) == 0)
    }

    @Test("Home の 上の バーは セーフエリアの 下から 置く(決めうちの 上の 余白 ・ 題を 隠す 条件を 足さない)")
    func homeHeaderFollowsSafeArea() {
        let s = Stage48Source.text("Today/V134/HomeV134View.swift")
        #expect(s.contains("header(safeTop: g.safeAreaInsets.top, width: g.size.width)"))
        #expect(s.contains("accessibilityIdentifier(\"topBar.title\")"))
        #expect(s.contains("accessibilityIdentifier(\"topBar.bell\")"))
        #expect(s.contains("accessibilityIdentifier(\"topBar.profile\")"))
    }

    @Test("見本どりの 窓は ホームボタンの 端末で アイランドを 描かない")
    func mockChromeHasNoIslandOnHomeButton() {
        let s = Stage48Source.text("Debug/DebugRouter.swift")
        #expect(s.contains("DebugDeviceChrome.keyWindowIsHomeButton"))
        #expect(s.contains("DebugHostVC(rootView:"))
    }
}
