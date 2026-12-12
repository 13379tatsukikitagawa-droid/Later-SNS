import Foundation
import SwiftData

/// v108 §5-2:LINE などへ 送る 文。リンクは すべて https(`?openExternalBrowser=1`)。絵文字は 使わない。
enum ShareTextV108 {
    static func friend(name: String, handle: String) -> String? {
        guard !handle.isEmpty, let url = AppLinks.friendURL(handle: handle) else { return nil }
        return LTCopy.s54ShareFriend(name: name) + String(localized: "\n\n↓ タップでひらく(アプリがひらきます)\n\(url.absoluteString)")
    }

    /// 招待リンク(lattag-server の `/i/<コード>`)で 送る 文(v164):「{名前}が Lattag で待ってる」+ 改行 1つ + リンク。
    /// 空行・説明・日付・時刻・`?openExternalBrowser=1` は 入れない(LINE の 中の ひらき方は /i/ ページの JavaScript が やる)
    static func friend(name: String, link: URL) -> String { ShareCardRulesV164.friendText(name: name, link: link) }

    /// `?openExternalBrowser=1` を 足す(すでに 付いて いれば そのまま・ほかの 引数は のこす)
    static func withExternalBrowser(_ url: URL) -> URL {
        guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        var q = c.queryItems ?? []
        if !q.contains(where: { $0.name == "openExternalBrowser" }) { q.append(URLQueryItem(name: "openExternalBrowser", value: "1")) }
        c.queryItems = q
        return c.url ?? url
    }

    /// Trip の 送る 文(v164):「「{Trip名}」の写真、みんなで撮ろう」+ 改行 1つ + リンク(今の /t/<KEY>・`?openExternalBrowser=1` なし)。
    /// `host` / `dates` / `members` は 今は 文に 入れない(日付・時刻を 文に 書かない)。KEY は「#maple24」でも「maple24」でも よい
    static func trip(host: String, name: String, dates: String?, members: Int?, key: String) -> String {
        let k = key.hasPrefix("#") ? String(key.dropFirst()) : key
        _ = (host, dates, members)
        guard let url = AppLinks.tripURL(token: k) else { return String(localized: "「\(name)」の写真、みんなで撮ろう") }
        return ShareCardRulesV164.tripText(name: name, link: url)
    }

    /// "NOV 17" → "11/17"
    static func shortDate(_ s: String) -> String? {
        let months = ["JAN": 1, "FEB": 2, "MAR": 3, "APR": 4, "MAY": 5, "JUN": 6, "JUL": 7, "AUG": 8, "SEP": 9, "OCT": 10, "NOV": 11, "DEC": 12]
        let parts = s.uppercased().split(separator: " ")
        guard parts.count == 2, let m = months[String(parts[0])], let d = Int(parts[1]) else { return nil }
        return "\(m)/\(d)"
    }

    @MainActor static var me: (name: String, handle: String) {
        let p = UserProfile.current(from: (try? LaterApp.sharedModelContainer.mainContext.fetch(FetchDescriptor<UserProfile>())) ?? [])
        return (p?.name ?? "", HandleRules.normalize(p?.username ?? ""))
    }
}

extension FriendRules {
    /// v162:共有の 入口(プロフィール・Friends・初回設定など)。API モードでは 招待リンク(`/i/<コード>`)を 作って(先読みずみなら すぐ)から 返す。
    /// 作れなかった 時は nil(呼ぶ 側が「リンクを 作れませんでした」を 出す。古い firebaseapp.com の リンクには 落とさない)。API モードでない 版は 今までどおり
    /// F-D-03:direct(すぐ友だち)と story(申請制)の 2つを 用意して、行き先で 分ける。どちらかが 作れなければ nil(SNS に direct を 流さない)
    @MainActor static func shareItemAsync(myName: String, recordName: String) async -> LattagShareItem? {
        guard SocialBackend.isAPI else { return shareItem(myName: myName, recordName: recordName) }
        return await inviteShareItem(myName: myName)
    }
    /// F-D-03(決まり5):API の 共有シートに わたす 友だちの 招待は、かならず ここで 作る。
    /// direct と story の 両方が 作れて ちがう 時だけ(古い サーバーで story が direct と 同じ・作れない 時は nil → 呼ぶ 側は ひらかずに「作れませんでした」)。
    /// カード(v164)は 両方の コードに 上げる(3秒まで・失敗しても つづける)
    @MainActor static func inviteShareItem(myName: String) async -> LattagShareItem? {
        guard SocialBackend.isAPI, let links = await LattagInvite.splitLinks(timeout: 5) else { return nil }
        let name = myName.isEmpty ? ShareTextV108.me.name : myName
        await InviteCardShareV164.uploadBoth(name: name, direct: links.direct, story: links.story)
        return LattagShareItem.friendInvite(name: name, direct: links.direct, story: links.story)
    }
    /// F-F-10(v164「招待を 作る 時に 上げる」):リンクの 先読みに つづけて カードも 描いて 上げて おく(手の すいた 時・失敗しても 何も 出さない)。
    /// あとで 押した 時は リンク(10分 おぼえる)と カード(その日・その コードで 上げずみ)が すぐ そろうので、待たずに 共有シートが ひらく
    @MainActor static func warmInviteShare(myName: String, after delay: TimeInterval = 1.2) {
        guard SocialBackend.isAPI, !warming else { return }
        warming = true
        Task(priority: .utility) { @MainActor in
            defer { warming = false }
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            _ = await inviteShareItem(myName: myName)
        }
    }
    @MainActor private static var warming = false
    /// QR に 入れる リンク(API モードは 招待リンク。作れなければ nil)
    @MainActor static func qrLinkAsync(recordName: String) async -> URL? {
        guard SocialBackend.isAPI else { return shareLink(recordName: recordName) }
        return await LattagInvite.myLink(timeout: 5)
    }
    static let linkFailedMessage = String(localized: "リンクを作れませんでした。電波のよい所でもう一度")

    /// 自分の Friendリンク(QR にも 入る)。ID が あれば https、無い 時だけ 古い later://friend(送る 文には 使わない)
    @MainActor static func shareLink(recordName: String) -> URL {
        let h = ShareTextV108.me.handle
        if !h.isEmpty, let u = AppLinks.friendURL(handle: h) { return u }
        return link(recordName: recordName)
    }
    /// 共有シートに 渡す 物(Friend ・ v111 §2)
    @MainActor static func shareItem(myName: String, recordName: String) -> LattagShareItem {
        let me = ShareTextV108.me
        return .friend(text: shareText(myName: myName, recordName: recordName), name: myName.isEmpty ? me.name : myName)
    }
    /// 送る 文(Friend)。ID が 無い 時だけ 名前 + リンクの 古い 文
    @MainActor static func shareText(myName: String, recordName: String) -> String {
        let me = ShareTextV108.me
        return ShareTextV108.friend(name: myName.isEmpty ? me.name : myName, handle: me.handle) ?? String(localized: "\(myName)とLattagでつながろう\n\(link(recordName: recordName).absoluteString)")
    }
}
