import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// S110:知り合いかもの 決まり(「〇〇と友だち」)。0人の Home の カードと 封筒は S116 で 作りなおし(S116ZeroDiscoverTests)

private func person(_ uid: String, handle: String = "", names: [String] = [], count: Int = 0) -> FriendSuggestionS73 {
    .init(uid: uid, handle: handle, name: uid, mutualCount: count, mutualNames: names)
}

struct S110SuggestRulesTests {
    @Test("「〇〇と友だち」:名前は 2人まで ・ 空の 名前は 飛ばす ・ 名前が ない 時は nil ・ 数字を 出さない")
    func mutualLine() {
        #expect(FriendSuggestRulesS73.mutualLine(person("a")) == nil)
        #expect(FriendSuggestRulesS73.mutualLine(person("a", names: ["ゆうな"])) == "ゆうなと友だち")
        #expect(FriendSuggestRulesS73.mutualLine(person("a", names: ["ゆうな", "かいと"])) == "ゆうな、かいとと友だち")
        #expect(FriendSuggestRulesS73.mutualLine(person("a", names: [" ", "かいと", "そうた"])) == "かいと、そうたと友だち")
        let line = FriendSuggestRulesS73.mutualLine(person("a", names: ["A", "B", "C", "D"], count: 9)) ?? ""
        #expect(!line.contains("C") && !line.contains("9") && !line.contains("他") && !line.contains("ほか"))
    }

    @Test("サーバーの mutualNames を 読む(無い 古い 返事は 空)")
    func decode() {
        let new = #"{"suggestions":[{"uid":"x","handle":"x_1","name":"X","avatarUrl":null,"mutualCount":2,"mutualNames":["B","C"]}]}"#
        let old = #"{"suggestions":[{"uid":"y","handle":"y_1","name":"Y","mutualCount":1}]}"#
        #expect(FriendSuggestRulesS73.decode(Data(new.utf8))?.first?.mutualNames == ["B", "C"])
        #expect(FriendSuggestRulesS73.decode(Data(old.utf8))?.first?.mutualNames == [])
    }

    @Test("言葉:人数を 出さない(数字 ・「他」「ほか」が ない)")
    func copyHasNoCounts() {
        for s in [LTCopy.s110SuggestHeading, LTCopy.s110SuggestFootnote, LTCopy.s110SuggestSeeAll, LTCopy.s110InviteHeading, LTCopy.s110InviteSub, LTCopy.s110InviteSearch,
                  LTCopy.s110SuggestMutualOne(a: "A"), LTCopy.s110SuggestMutualTwo(a: "A", b: "B")] {
            #expect(s.rangeOfCharacter(from: .decimalDigits) == nil && !s.contains("他") && !s.contains("ほか"), "\(s)")
        }
    }
}
