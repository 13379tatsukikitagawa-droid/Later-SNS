import SwiftUI

// 段階20(F-G-11):空の 部品と 読みこみ中の 部品(1つの 家族)。
// ・空 = 点線の 枠 ・ 番号の 丸 ・ 1行の 説明 ・ 行動 1つ(Today の ひもと 同じ 形)。今日の フィルム(シート)と プロフィールの Pinned で 使う。
// ・読みこみ中 = 形の 見本(.redacted)・ もどる ・ 5秒で「読みこめませんでした」［もう一度］(DESIGN_SPEC_final 7.6 ・ 8.5)。
// 0人の Home の まんなか(決まり4)は ここでは 変えない。番号の 字の 書体は 質問1 まで 今の まま(LTFont.ui)。

/// 空の コマの 並び方(どこに 行動を 置くか)。行動は いつも 1つ だけ(最初の 空き)
enum EmptySlotRulesV171 {
    enum Slot: Equatable {
        /// 中身が ある(呼ぶ 側が 描く)
        case filled(Int)
        /// 最初の 空き:行動 1つ(撮る ・ ピンを 足す)
        case action(Int)
        /// のこりの 空き:番号の 丸(1から)
        case number(Int)
    }

    /// total こ の うち filled こ が 埋まって いる。canAct の 時だけ 最初の 空きを 行動に する
    static func slots(total: Int, filled: Int, canAct: Bool) -> [Slot] {
        let used = min(max(0, filled), max(0, total))
        return (0..<max(0, total)).map { i in
            if i < used { return .filled(i) }
            if canAct && i == used { return .action(i) }
            return .number(i + 1)
        }
    }

    /// 1行の 説明を 出すか(1つも 埋まって いない 時 だけ)
    static func showsLine(filled: Int) -> Bool { filled <= 0 }
}

/// 段階53:部品は DesignSystem/LTStates.swift の LTEmptySlot ・ LTEmptyLine。前の 名前で 使える(見た目は 同じ)
typealias EmptySlotFrameV171<Action: View> = LTEmptySlot<Action>
typealias EmptyStateLineV171 = LTEmptyLine

// MARK: 読みこみ中

/// 読みこみ中の 決まり:5秒 たったら「読みこめませんでした」［もう一度］へ
enum LoadingRulesV171 {
    static let timeout: TimeInterval = 5
    enum Phase: Equatable { case loading, failed }
    static func phase(elapsed: TimeInterval) -> Phase { elapsed >= timeout ? .failed : .loading }
}

/// 段階53:部品は DesignSystem/LTStates.swift の LTLoading。前の 名前で 使える(見た目は 同じ)
typealias LoadingSkeletonV171 = LTLoading
