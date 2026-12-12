import Testing
import Foundation
import SwiftUI
@testable import Later_再度

// S110:0人の Home の 知り合いかもの カード(BeReal 型)と 封筒の 登場

private enum S110Source {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    static func text(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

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

    @Test("カード:いない 時は 招待 ・ 行は 3人 まで ・ 4人目から もっと見る ・ 下の 1行は 名前 → @ID → 共通の友だちがいます")
    func card() {
        typealias R = ZeroSuggestRulesS110
        #expect(R.kind([]) == .invite)
        let five = (0..<5).map { person("p\($0)") }
        #expect(R.kind(five) == .suggest && R.rows(five).count == 3 && R.hasMore(five) && !R.hasMore(Array(five.prefix(3))))
        #expect(R.sub(person("a", handle: "aa", names: ["ゆうな"])) == "ゆうなと友だち")
        #expect(R.sub(person("a", handle: "aa")) == "@aa")
        #expect(R.sub(person("a", count: 3)) == LTCopy.s74FriendsMutual)
        #expect(R.sub(person("a")) == nil)
        #expect(R.corner == 32 && R.avatar == 56)
        // Friends の 画面の 行も 同じ「〇〇と友だち」
        #expect(FriendsV68Rules.suggestNote(person("a", names: ["ゆうな"], count: 1)) == "ゆうなと友だち")
    }

    @Test("言葉:人数を 出さない(数字 ・「他」「ほか」が ない)")
    func copyHasNoCounts() {
        for s in [LTCopy.s110SuggestHeading, LTCopy.s110SuggestFootnote, LTCopy.s110SuggestSeeAll, LTCopy.s110InviteHeading, LTCopy.s110InviteSub, LTCopy.s110InviteSearch,
                  LTCopy.s110SuggestMutualOne(a: "A"), LTCopy.s110SuggestMutualTwo(a: "A", b: "B")] {
            #expect(s.rangeOfCharacter(from: .decimalDigits) == nil && !s.contains("他") && !s.contains("ほか"), "\(s)")
        }
    }
}

struct S110EnvelopeIntroTests {
    typealias I = ZeroEnvelopeIntroS110

    @Test("登場は 1回 だけ ・ 視差効果を減らす では しない ・ 夜の 封筒では しない")
    func plays() {
        #expect(I.shouldPlay(intro: true, reduceMotion: false, alreadyPlayed: false))
        #expect(!I.shouldPlay(intro: true, reduceMotion: true, alreadyPlayed: false))
        #expect(!I.shouldPlay(intro: true, reduceMotion: false, alreadyPlayed: true))
        #expect(!I.shouldPlay(intro: false, reduceMotion: false, alreadyPlayed: false))
    }

    @Test("終わりの 形は ふだんの 封筒と 同じ ・ 順番は 紙 → 封蝋 → 消印 → 光 ・ 光は 外へ 抜ける")
    func stages() {
        let d = I.Stage.done
        #expect(I.paperOpacity(d) == 1 && I.paperOffset(d) == 0 && I.paperScale(d) == 1 && I.paperExtraTilt(d) == 0)
        #expect(I.sealScale(d) == 1 && I.sealOpacity(d) == 1 && I.stampScale(d) == 1 && I.stampOpacity(d) == 1)
        #expect(I.paperOpacity(.hidden) == 0 && I.sealOpacity(.settled) == 0 && I.sealOpacity(.sealed) == 1 && I.stampOpacity(.sealed) == 0 && I.stampOpacity(.stamped) == 1)
        #expect(0 < I.sealAt && I.sealAt < I.stampAt && I.stampAt < I.sheenAt && I.sheenAt + I.sheenDuration < 3)
        #expect(abs(I.sheenX(d)) > 1 && abs(I.sheenX(.hidden)) > 1 && I.sheenX(.hidden) < 0)
        #expect(I.sealHaptic == .thud && I.stampHaptic == .tick)
    }
}

struct S110SourceTests {
    @Test("ソース:動きは transform と opacity だけ ・ くり返さない ・ ぼかしの 半径を 動かさない ・ ライムは 切手 1つ ・ 人数を 出さない")
    func rules() {
        guard let zero = S110Source.text("Today/V172/ZeroFriendsHomeV172.swift"),
              let card = S110Source.text("Today/V172/ZeroSuggestCardS110.swift"),
              let home = S110Source.text("Today/V134/HomeV134View.swift") else { return }
        for bad in ["repeatForever", "TimelineView", "PhaseAnimator", "keyframeAnimator", "blur(radius: ZeroEnvelopeIntro", "UIScreen.main"] {
            #expect(!zero.contains(bad) && !card.contains(bad), "\(bad)")
        }
        #expect(!card.contains("LTColor.lime") && zero.components(separatedBy: "LTColor.lime)").count - 1 == 1)
        #expect(!card.contains("mutualCount)") && !card.contains("\\(people.count") && !card.contains("他"))
        // 画面いっぱいに 引きのばさない(上の 黒い あき)・ 古い 小さな 列は のこさない
        #expect(!zero.contains("minHeight: available") && !zero.contains("Spacer(minLength") && !zero.contains("ZeroSuggestRowV178"))
        #expect(zero.contains(".task(id: onScreen) { await playIntro() }"))
        #expect(zero.contains("ZeroEnvelopeV172(state: state, myName: myName, now: now, k: m.k, intro: true"))
        // 押した 時の 行き先は 前の まま(よぶ シート / お知らせ)。S112:封筒が 飛んで いく 間に ひらく
        #expect(zero.contains("Button { sendTapped() }") && zero.contains("let open = { state.inbox ? onInbox() : onInvite() }"))
        #expect(home.contains("onInvite: { actions.openInviteCard() }, onInbox: { actions.openRequests() }"))
        #expect(home.contains("onShareLink: { actions.shareLink() }, onSearch: { actions.searchByID() }"))
        #expect(home.contains("onRequest: requestSuggested"))
    }
}
