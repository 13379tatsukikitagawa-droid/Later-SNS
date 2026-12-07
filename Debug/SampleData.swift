#if DEBUG
import SwiftUI

/// DEBUG だけ。本物の データが 無くても 全画面を 確かめる ための 見本(メモリ上のみ。保存・送信しない)。
/// 写真は 色の 面(後の フェーズで 画像に 差しかえる)。
enum SampleData {
    struct Friend: Identifiable { let id: String; let name: String; let handle: String; let color: Color; let tags: [String] }
    struct TripSample { let name: String; let key: String; let members: [String]; let range: String }

    static let friends: [Friend] = [
        .init(id: "yui", name: "ゆい", handle: "@yui_0612", color: Color(hex: "EE5E9C"), tags: ["#夕焼け", "#ひるね"]),
        .init(id: "ren", name: "れん", handle: "@ren_k", color: Color(hex: "9ED8FF"), tags: ["#散歩", "#コーヒー"]),
        .init(id: "mio", name: "みお", handle: "@mio.m", color: LattagPalette.lime, tags: ["#ねこ", "#本"]),
    ]
    static let requests: [Friend] = [
        .init(id: "sou", name: "そう", handle: "@sou_7", color: Color(hex: "FFD60A"), tags: ["#朝"]),
    ]
    static let trip = TripSample(name: "京都 2泊3日", key: "K7M2QX", members: ["あなた", "ゆい", "れん"], range: "NOV 20 – 22")
    static func friendCount(_ n: Int) -> [Friend] { Array(friends.prefix(max(0, min(friends.count, n)))) }
}
#endif
