import SwiftUI

// v89 C:今日の お題(毎日 かわる ・ その日は みんな 同じ)。index = (その年の 何日目 + 年 × 7) % 31(モックの q8Today)
enum DailyQuestion {
    static let ja = ["今日は、どんな日?", "今日のいちばんは?", "いま、なにしてる?", "今日の空は、どんな色?", "今日の気分をひとことで", "今日、ちょっとうれしかったこと", "いま、だれといる?", "今日の帰り道は?", "今日のごはん、なに?", "今日、なにを見つけた?", "今日のBGMは?", "いまの机の上は?", "今日、笑ったこと", "今日の推しポイント", "いまいる場所のすきな所", "今日の「エモい」", "今日の「なんで?」", "今日がんばったこと", "今日のおやつは?", "いまの手元", "今日のくつ", "窓の外は、どんな景色?", "今日のちいさな発見", "今日、言いたいことは?", "今日の天気をひとことで", "今日の色は?", "今日の「はじめて」", "いまほしいもの", "今日のあなたを1枚で", "明日の自分へ", "今日の「ちょうどいい」"]
    static let en = ["What's today like?", "Best part of today?", "What are you up to?", "What color is the sky?", "Your mood in a word", "Something that made you smile", "Who are you with?", "How was the walk home?", "What's for dinner?", "What did you find today?", "Today's BGM?", "What's on your desk?", "What made you laugh?", "Today's favorite thing", "Your favorite spot here", "Today's “feels”", "Today's “why?”", "What did you work on?", "Today's snack?", "What's in your hands?", "Today's shoes", "What's outside the window?", "A tiny discovery", "What do you want to say?", "Today's weather in a word", "Today's color?", "Today's “first”", "What do you want right now?", "You, in one shot", "A note to tomorrow's you", "Today's “just right”"]

    /// offset:v143 お題を タップで 次へ(その 画面の 間だけ。保存しない)
    static func text(for date: Date = Date(), english: Bool = AppLanguage.isEnglish, offset: Int = 0) -> String {
        let cal = Calendar.current
        let day = cal.ordinality(of: .day, in: .year, for: date) ?? 1
        let year = cal.component(.year, from: date)
        let list = english ? en : ja
        return list[((day + year * 7 + offset) % list.count + list.count) % list.count]
    }
}
