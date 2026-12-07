import SwiftUI
import UIKit

// 段階22:古い Trip の 部屋(TripRoomView ・ DEBUG だけ)は 消した。今の 部屋は TripRoomV143。のこりは TodayView が 使う データの 形だけ。

struct TripRoomData {
    struct Member: Identifiable { let id: String; var name: String; var avatar: UIImage? }
    struct Day: Identifiable { let id: String; var number: Int; var date: String; var opened: Int; var photos: [UIImage?]; var isToday = false; var isFuture = false }
    struct ChatLine { var name: String; var text: String; var face: Member? }
    var name: String
    var sub: String
    var dayNumber: Int
    var dayTotal: Int?
    var colorIndex = 0
    var cover: UIImage?
    var members: [Member]
    var shotsToday: Int
    var shooters: [Member] = []
    var perDay = 23
    var days: [Day] = []
    var chat: ChatLine? = nil
    var unread = 0
}

