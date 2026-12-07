// 自動で 作る ファイル(手で 直さない)。もと:lattag-server/src/copy.ja.json → python3 -I scripts/gen_copy.py
// アプリと サーバー(push.ts)は 同じ 表を 使う(F-Z-05)。LaterTests/Stage03bCopyTests が 表と 同じかを 見る。
import Foundation

enum LTCopy {
    /// 表(キー → 文)。{name} などは 差しこむ 所
    static let table: [String: String] = [
        "word.friend": "友だち",
        "action.request": "申請する",
        "action.requested": "申請中",
        "action.approve": "承認する",
        "action.decline": "断る",
        "friend.became": "{name}と友だちになりました",
        "friend.requests": "申請",
        "friend.requests.empty": "いま、申請はありません",
        "friend.request.received": "申請が来ています",
        "friend.request.sub": "申請・{ago}",
        "friend.request.decline.a11y": "{name}の申請を断る",
        "friend.request.cancel.title": "申請を取り消しますか",
        "friend.request.cancel.button": "取り消す",
        "friend.search.notFound": "このIDの人はいません。招待リンクを送りましょう",
        "friend.dm.started": "友だちになりました・メッセージは7日で消えます",
        "friend.dm.started.short": "友だちになりました・7日で消えます",
        "push.title": "Lattag",
        "push.request": "{name}から申請が来ました",
        "push.inviteAccepted": "{name}がLattagに来ました。友だちになりました",
        "push.dm": "{name}からメッセージ",
        "push.follow": "{name}にフォローされました",
        "s52_push.nightDigest": "夜のあいだに届いたお知らせがあります",
        "nav.home": "ホームへ",
        "trip.room.opensAt": "9:00にひらく",
        "trip.new.noFriends": "友だちがいなくても、つくれます。QRやリンクで招待するのは、発券のあとです。",
        "trip.ended.title": "このTripは、\n終わりました。",
        "trip.empty.title": "旅行の写真を、みんなで撮る",
        "trip.empty.line": "1日{n}枚、みんなで撮って朝9:00にひらく。",
        "trip.empty.create": "Tripをつくる",
        "trip.empty.join": "QRかリンクで参加",
        "trip.left.toast": "『{name}』からぬけました",
        "trip.ended.toast": "『{name}』をおわりました",
        "trip.leave.failed": "『{name}』からぬけられませんでした。もう一度ためしてください",
        "trip.end.failed": "『{name}』をおわれませんでした。もう一度ためしてください",
        "trip.chat.notify.row": "このTripのチャットの通知",
        "trip.boarding.title": "友だちをのせよう",
        "trip.boarding.linkNote": "アプリがない人も、リンクでパスが見えてそのまま入れます",
        "notif.lastCall.title": "ラストコール",
        "notif.lastCall.body": "あと10分。今日の1枚を撮ろう",
        "notif.lastCall.bodyYesterday": "あと10分。撮ると、きのうの1枚がひらく",
        "notif.setting.morning.title": "朝9:00",
        "notif.setting.morning.sub": "きのう撮った日だけ",
        "notif.setting.lastCall.sub": "23:50・今日まだ撮っていない日だけ",
        "notif.ask.friend.line": "相手が承認したら知らせます",
        "notif.ask.friend.sub": "友だちの申請・承認・Tripの招待",
        "notif.ask.trip.line": "みんなが撮ったら知らせます",
        "notif.ask.trip.sub": "Tripのチャット・9:00にひらいた",
        "notif.ask.invite.line": "招待した人が来たら知らせます",
        "notif.ask.invite.sub": "来た時と、友だちの申請・承認",
        "invite.sent.toast": "送りました。来たら知らせます",
        "notif.denied.hint": "設定からいつでもオンにできます",
        "onboarding.finish.firstShot": "きょう1枚撮ると、あしたの9:00にひらく",
        "invite.page.storeHint": "入れたら、このリンクをもう一度押してね。貼りつけでもひらきます",
        "invite.paste.title": "招待されて、来ましたか?",
        "onboarding.notify.sub": "朝の9:00と夜のラストコール、友だちとTripのこと",
        "film.sub.night": "9:00から撮れる",
        "film.sub.zero": "24:00まで、あと3枚撮れる",
        "film.sub.waiting": "撮るとひらく・24:00まで",
        "film.lead.zero": "今日撮れるのは、あと",
        "film.lead.shot": "ひらくまで",
        "film.lead.night": "9:00まで",
        "film.empty.shoot": "撮る",
        "tag.shoot": "Shoot",
        "tag.shoot.a11y": "撮る",
        "tag.shoot.bare": "つけずに撮る",
        "tag.shoot.bare.a11y": "タグをつけずに撮る",
        "tag.popular": "いま人気",
        "film.empty.a11y": "{n}枚目。まだ撮っていない",
        "film.done.title": "今日のフィルム、ぜんぶ撮った",
        "film.done.after": "あした撮るたびに、1枚ずつひらく",
        "empty.pinned.line": "のせた写真から、3枚まで",
        "empty.pinned.friend": "まだ、ピンした写真はありません",
        "empty.slot.a11y": "{n}枚目。空いています",
        "time.left": "あと{time}",
        "film.sub.shot": "あしたの9:00から、撮るとひらく",
        "film.sub.shot.short": "あした撮るとひらく",
        "film.pending.later.short": "あとで送ります",
        "night.lead.shot": "9:00から、\n1枚撮るたびに1枚ひらく",
        "film.sub.waitingCount": "きのうの{count}枚が待ってる・撮るとひらく",
        "notYet.shoot": "1枚撮るとひらく",
        "notYet.develop": "9:00にひらく",
        "reveal.noFriends.line": "今日のうちに友だちになると、この1枚が見られる",
        "reveal.noFriends.invite": "見せたい人を招待する",
        "reveal.random.first": "どの1枚がひらくかは、ひらくまでわからない",
        "night.lead.zero": "9:00から、\n今日の3枚が撮れる",
        "night.a11y": "9:00まで、{left}。{lead}",
        "morning.lead": "きのうの{count}枚が待ってる",
        "morning.sub": "今日1枚撮るたびに、1枚ずつひらきます。",
        "reveal.postRule": "24:00をすぎると、のせなかった写真は自分だけに、ひらかなかった写真は消えます",
        "faq.wait.a": "撮った写真は、あしたの9:00から、1枚撮るたびに1枚ひらきます。それまで、だれも見られません。あしたの24:00までにひらかなかった写真は消え、のせなかった写真は自分だけになります。見ないで待った時間も、その写真の一部になります。",
        "camera.denied.used.title": "今日は、ここまで",
        "camera.denied.used.detail": "3枚、撮りました",
        "camera.denied.used.spoken": "今日は、ここまで。あしたの9:00から、また3枚撮れる",
        "camera.denied.night.title": "おやすみの時間",
        "camera.denied.night.detail": "9:00から、今日の3枚が撮れる",
        "camera.denied.night.spoken": "おやすみの時間。9:00から、今日の3枚が撮れる",
        "reveal.offline": "電波がもどったらひらきます",
        "toast.sendFailed": "送れませんでした",
        "a11y.progress": "{total}枚中{n}枚",
        "a11y.step": "{total}段のうち{n}段目",
        "a11y.scene": "{total}場面のうち{n}場面目",
        "a11y.page": "{total}ページのうち{n}ページ目",
        "a11y.loading": "読みこみ中",
        "a11y.remaining": "あと{time}",
        "a11y.film.hint.develop": "現像中をひらく",
        "a11y.film.hint.sheet": "残り時間と、撮るボタンをひらく",
        "a11y.film.hint.night": "残り時間をひらく",
        "a11y.photo.locked": "まだひらいていません",
        "night.invite.line": "9:00から、いっしょに撮れる",
        "handle.hint": "友だちがさがす時に使う・14日ごとに変えられる",
        "handle.offline": "電波をたしかめて、もう一度",
        "notif.undecided": "通知はまだ決めていません",
        "notif.permission.body": "オンにすると、友だちの申請やTripの招待をすぐ受けとれます",
        "action.undo": "元にもどす",
        "action.start": "はじめる",
        "action.close": "とじる",
        "action.retry": "もう一度",
        "action.searchByID": "@IDでさがす",
        "friend.request.decline.note": "相手には知らされません",
        "friend.request.decline.undo.a11y": "{name}の申請を断りました。相手には知らされません",
        "invite.link.join": "友だちになる",
        "invite.link.how.direct": "押すと、すぐ友だちになります",
        "invite.link.how.story": "申請すると、{name}に届きます。\n{name}が承認したら友だちです",
        "invite.link.requested": "{name}に申請を送りました",
        "invite.link.requested.sub": "承認されると友だちになります",
        "invite.link.unusable": "このリンクは使えません",
        "invite.link.own": "これはあなたのリンクです",
        "invite.link.limited": "しばらくしてから、もう一度",
        "invite.link.failed": "つながりませんでした",
        "joined.line": "あしたの9:00、{name}の写真もひらきます",
        "friend.became.short": "友だちになりました",
        "invite.page.direct": "{name}からの招待です。アプリで開くと、すぐ友だちになります",
        "invite.page.get": "App Storeで入手",
        "invite.page.getSoon": "App Storeで入手(準備中)",
        "invite.page.open": "アプリで開く",
        "invite.page.about": "Lattagは、撮った次の日の9:00にひらく写真のSNSです",
        "invite.page.unusable.sub": "もう一度送ってもらうか、アプリで相手の@IDをさがしてください",
        "invite.page.searchInApp": "アプリで@IDをさがす",
        "s50_report.title": "報告する",
        "s50_report.leadShot": "{name}の写真を報告します",
        "s50_report.leadUser": "{name}を報告します",
        "s50_report.leadPlain": "運営に知らせます",
        "s50_report.pickPhoto": "どの写真ですか",
        "s50_report.photoA11y": "{n}枚目の写真",
        "s50_report.reasonHead": "理由",
        "s50_report.reason.nudity": "性的な内容",
        "s50_report.reason.violence": "暴力的な内容",
        "s50_report.reason.bullying": "いじめ・嫌がらせ",
        "s50_report.reason.spam": "スパム・なりすまし",
        "s50_report.reason.selfHarm": "自傷・自殺",
        "s50_report.reason.minorSafety": "子どもの安全",
        "s50_report.reason.other": "その他",
        "s50_report.notePlaceholder": "くわしく(書かなくてもよい)",
        "s50_report.send": "報告を送る",
        "s50_report.muteNote": "送ると、この人の投稿はあなたに見えなくなります",
        "s50_report.doneTitle": "送りました",
        "s50_report.doneBody": "ありがとうございます。運営が確認します",
        "s50_report.failed": "報告を送れませんでした",
        "s50_menu.reportPhoto": "この写真を報告",
        "s50_menu.reportUser": "{name}を報告",
        "s50_menu.block": "ブロック",
        "s50_menu.a11y": "{name}のメニュー",
        "s50_block.confirmTitle": "{name}をブロックしますか",
        "s50_block.confirmBody": "おたがいに、投稿が見えなくなります。設定からもとにもどせます",
        "s50_block.done": "{name}をブロックしました",
        "s50_block.failed": "ブロックできませんでした",
        "s50_blocked.title": "ブロックした人",
        "s50_blocked.rowSub": "ここから解除できます",
        "s50_blocked.empty": "ブロックした人はいません",
        "s50_blocked.loadFailed": "読みこめませんでした",
        "s50_blocked.unblock": "解除",
        "s50_blocked.unblockA11y": "{name}のブロックを解除",
        "s50_blocked.confirmTitle": "{name}のブロックを解除しますか",
        "s50_blocked.confirmBody": "友だちには自動でもどりません。もどる時は、もう一度申請します",
        "s50_blocked.unblocked": "{name}のブロックを解除しました",
        "s50_blocked.failed": "解除できませんでした",
        "s50_blocked.someone": "だれか",
        "s50_contact.row": "問い合わせ",
        "s50_contact.rowSub": "不具合や気づいたことを送る",
        "s50_contact.title": "問い合わせ",
        "s50_contact.lead": "運営が読みます。ひとりずつの返事はできないことがあります",
        "s50_contact.kindHead": "種類",
        "s50_contact.kind.bug": "不具合",
        "s50_contact.kind.account": "アカウント",
        "s50_contact.kind.safety": "安全・通報",
        "s50_contact.kind.other": "その他",
        "s50_contact.placeholder": "できるだけくわしく書いてください",
        "s50_contact.send": "送る",
        "s50_contact.sent": "送りました。ありがとうございます",
        "s50_contact.failed": "送れませんでした",
        "s50_contact.helpButton": "問い合わせを送る",
        "s50_age.title": "生まれた年",
        "s50_age.lead": "公開にできるのは18歳からです。入れた年は、あとから変えられません",
        "s50_age.yearLabel": "{year}年",
        "s50_age.pick": "選んでください",
        "s50_age.next": "これで公開にする",
        "s50_age.under": "18歳以上と確かめられるまで、公開にできません。生まれた年をまちがえた時は、設定の問い合わせから知らせてください",
        "s50_delete.appleNote": "最後に、Appleでもう一度たしかめます",
        "s50_delete.failed": "削除できませんでした。通信を確かめて、もう一度お試しください",
        "s50_delete.appleCancelled": "Appleでたしかめられませんでした。もう一度お試しください",
        "s50_delete.revokeFailed": "Appleとの連携を外せませんでした。もう一度長押しすると、連携だけ残して削除します。連携は、iPhoneの設定の「Appleでサインイン」から外せます",
        "s50_delete.failedRetry": "削除がとちゅうで止まりました。もう一度長押しすると、残りを消します",
        "invite.story.sheetNote": "見た人は名前とアイコンを見て申請できます。あなたが承認するまで、写真は見えません",
        "onboarding.invite.from": "{name}からの招待",
        "onboarding.invite.line": "LINEで送る",
        "onboarding.signin.kicker": "きょうの1枚が、あしたの9:00に友だちとひらく",
        "reconnect.title": "Appleでつなぎなおす",
        "reconnect.lead": "つなぐまで、友だちと通知が使えません",
        "reconnect.keep": "これまでの写真と友だちは、そのままです",
        "reconnect.later": "あとで",
        "reconnect.error.mismatch": "ちがうApple IDです。いつものApple IDでえらんでください",
        "reconnect.error.failed": "つなげませんでした。あとでもう一度ためしてください",
        "video.play.a11y": "動画を再生",
        "video.sound.on.a11y": "音を出す",
        "video.sound.off.a11y": "音を消す",
        "video.badge.a11y": "動画・{time}",
        "video.badge.plain.a11y": "動画",
        "capture.mode.photo": "PHOTO",
        "capture.mode.video": "VIDEO",
        "capture.mode.photo.a11y": "写真",
        "capture.mode.video.a11y": "動画",
        "capture.mode.a11y.hint": "左右にスワイプしても切りかわります",
        "capture.hint.photo": "長押しで撮る",
        "capture.hint.video": "押しているあいだ録画・10秒まで",
        "capture.hint.recording": "はなすと止まる",
        "capture.hint.late": "もうすぐ10秒",
        "capture.hint.done": "今日は、ここまで",
        "capture.shutter.video.a11y": "押しているあいだ録画。10秒まで",
        "capture.shutter.recording.a11y": "録画を止める",
        "zero.heading.lead": "Open it",
        "zero.heading.em": "together.",
        "zero.sub": "きょうの1枚は、あしたの9:00に同時にひらく。",
        "zero.sub.shot": "この1枚は、あしたの9:00にひらく。",
        "zero.sub.yesterday": "1枚撮ると、きのうの1枚がひらく。",
        "zero.cheki.tap": "タップで撮る",
        "zero.cheki.sealed": "9:00までひみつ",
        "zero.cheki.yesterday": "撮るとひらく",
        "zero.cheki.a11y.ready": "きょうの1枚を撮る",
        "zero.cheki.a11y.sealed": "じぶんのきょうの1枚。あしたの9:00にひらく",
        "zero.cheki.a11y.yesterday": "じぶんのきのうの1枚。1枚撮るとひらく",
        "zero.cta": "友だちをよぶ",
        "zero.cta.inbox": "お知らせを見る",
        "zero.hint": "LINEかQRなら、すぐつながる",
        "zero.hint.inbox": "承認すると、友だちに",
        "invite.sheet.heading": "Bring someone.",
        "zero.envelope.from": "FROM",
        "zero.envelope.to": "TO",
        "zero.envelope.to.empty": "だれに送る？",
        "zero.envelope.to.inbox": "だれか来ています",
        "zero.envelope.tap": "タップして送る",
        "zero.envelope.tap.inbox": "タップして、お知らせを見る",
        "invite.sheet.title": "友だちをよぶ",
        "invite.sheet.sub": "LINE・QR・リンクは、来たらすぐ友だち。\nストーリーから来た人は、あなたが承認してから。",
        "invite.sheet.line": "LINEで送る",
        "invite.sheet.qr": "QRを見せる",
        "invite.sheet.link": "リンクをコピー",
        "invite.sheet.story": "ストーリーに貼る",
        "invite.sheet.direct": "すぐ友だち",
        "invite.sheet.approve": "承認してから",
        "invite.sheet.copied": "コピーしました",
        "invite.sheet.later": "あとで",
        "public.settings.title": "アカウントの公開",
        "public.settings.subPrivate": "鍵・写真は友だちだけ",
        "public.settings.subPublic": "公開・だれでも写真を見られる",
        "public.followers": "フォロワー",
        "public.followers.sub": "あなたをフォローしている人",
        "public.following": "フォロー中",
        "public.following.sub": "あなたがフォローしている人",
        "public.option.private": "鍵",
        "public.option.privateSub": "写真は友だちだけ",
        "public.option.public": "公開",
        "public.option.publicSub": "だれでも写真を見られる",
        "public.confirm.toPublic.title": "公開にしますか",
        "public.confirm.toPublic.anyone": "@IDを知っている人なら、だれでも写真を見られます",
        "public.confirm.toPublic.follow": "承認なしでフォローされます",
        "public.confirm.toPublic.place": "場所は出ません",
        "public.confirm.toPublic.back": "鍵にもどすと、フォロワーは全員外れます",
        "public.confirm.toPublic.button": "公開にする",
        "public.confirm.toPrivate.title": "鍵にもどしますか",
        "public.confirm.toPrivate.followers": "フォロワーは全員外れます。相手には知らされません",
        "public.confirm.toPrivate.friends": "友だちはそのままです",
        "public.confirm.toPrivate.photos": "公開だった写真も、友だちだけに見えます",
        "public.confirm.toPrivate.button": "鍵にする",
        "public.limited": "今日はもう切りかえられません",
        "public.follow": "フォロー",
        "public.requestFriend": "友だち申請",
        "public.unfollow.title": "フォローをやめますか",
        "public.unfollow.button": "フォローをやめる",
        "public.unfollow.note": "相手には知らされません",
        "public.privateAccount": "友だちだけに写真を見せています",
        "public.privateAccount.toast": "鍵アカウントです。友だち申請をしてください",
        "public.recent.note": "公開の写真・7日で消えます",
        "public.recent.locked": "9:00にひらきます",
        "public.recent.empty": "公開の写真はまだありません",
        "public.feed.sub": "フォロー中の人の公開の写真",
        "public.chip.friendsOnly": "友だちだけ",
        "public.chip.hint": "オンにすると、この1枚は友だちだけに見えます",
        "public.list.remove": "外す",
        "public.list.removeTitle": "{name}をフォロワーから外しますか",
        "public.list.removeNote": "相手には知らされません。またフォローされることがあります。止めたい時はブロックしてください",
        "public.list.unfollow": "やめる",
        "public.list.emptyFollowers": "まだフォロワーはいません",
        "public.list.emptyFollowing": "まだだれもフォローしていません",
        "public.pref.newFollower": "新しいフォロワー",
        "public.pref.newFollowerSub": "だれかにフォローされた時",
        "public.rateLimited": "しばらくしてから、もう一度",
    ]

    /// 表の 文に 値を 1回で 差しこむ(値の 中の {…} は そのまま)
    static func text(_ key: String, _ values: [String: String] = [:]) -> String {
        let s = table[key] ?? key
        var out = ""
        var i = s.startIndex
        while i < s.endIndex {
            if s[i] == "{", let close = s[i...].firstIndex(of: "}"), let v = values[String(s[s.index(after: i)..<close])] {
                out += v
                i = s.index(after: close)
            } else {
                out.append(s[i])
                i = s.index(after: i)
            }
        }
        return out
    }

    /// 友だち
    static var wordFriend: String { text("word.friend") }
    /// 申請する
    static var actionRequest: String { text("action.request") }
    /// 申請中
    static var actionRequested: String { text("action.requested") }
    /// 承認する
    static var actionApprove: String { text("action.approve") }
    /// 断る
    static var actionDecline: String { text("action.decline") }
    /// {name}と友だちになりました
    static func friendBecame(name: String) -> String { text("friend.became", ["name": name]) }
    /// 申請
    static var friendRequests: String { text("friend.requests") }
    /// いま、申請はありません
    static var friendRequestsEmpty: String { text("friend.requests.empty") }
    /// 申請が来ています
    static var friendRequestReceived: String { text("friend.request.received") }
    /// 申請・{ago}
    static func friendRequestSub(ago: String) -> String { text("friend.request.sub", ["ago": ago]) }
    /// {name}の申請を断る
    static func friendRequestDeclineA11y(name: String) -> String { text("friend.request.decline.a11y", ["name": name]) }
    /// 申請を取り消しますか
    static var friendRequestCancelTitle: String { text("friend.request.cancel.title") }
    /// 取り消す
    static var friendRequestCancelButton: String { text("friend.request.cancel.button") }
    /// このIDの人はいません。招待リンクを送りましょう
    static var friendSearchNotFound: String { text("friend.search.notFound") }
    /// 友だちになりました・メッセージは7日で消えます
    static var friendDmStarted: String { text("friend.dm.started") }
    /// 友だちになりました・7日で消えます
    static var friendDmStartedShort: String { text("friend.dm.started.short") }
    /// Lattag
    static var pushTitle: String { text("push.title") }
    /// {name}から申請が来ました
    static func pushRequest(name: String) -> String { text("push.request", ["name": name]) }
    /// {name}がLattagに来ました。友だちになりました
    static func pushInviteAccepted(name: String) -> String { text("push.inviteAccepted", ["name": name]) }
    /// {name}からメッセージ
    static func pushDm(name: String) -> String { text("push.dm", ["name": name]) }
    /// {name}にフォローされました
    static func pushFollow(name: String) -> String { text("push.follow", ["name": name]) }
    /// 夜のあいだに届いたお知らせがあります
    static var s52PushNightDigest: String { text("s52_push.nightDigest") }
    /// ホームへ
    static var navHome: String { text("nav.home") }
    /// 9:00にひらく
    static var tripRoomOpensAt: String { text("trip.room.opensAt") }
    /// 友だちがいなくても、つくれます。QRやリンクで招待するのは、発券のあとです。
    static var tripNewNoFriends: String { text("trip.new.noFriends") }
    /// このTripは、⏎終わりました。
    static var tripEndedTitle: String { text("trip.ended.title") }
    /// 旅行の写真を、みんなで撮る
    static var tripEmptyTitle: String { text("trip.empty.title") }
    /// 1日{n}枚、みんなで撮って朝9:00にひらく。
    static func tripEmptyLine(n: String) -> String { text("trip.empty.line", ["n": n]) }
    /// Tripをつくる
    static var tripEmptyCreate: String { text("trip.empty.create") }
    /// QRかリンクで参加
    static var tripEmptyJoin: String { text("trip.empty.join") }
    /// 『{name}』からぬけました
    static func tripLeftToast(name: String) -> String { text("trip.left.toast", ["name": name]) }
    /// 『{name}』をおわりました
    static func tripEndedToast(name: String) -> String { text("trip.ended.toast", ["name": name]) }
    /// 『{name}』からぬけられませんでした。もう一度ためしてください
    static func tripLeaveFailed(name: String) -> String { text("trip.leave.failed", ["name": name]) }
    /// 『{name}』をおわれませんでした。もう一度ためしてください
    static func tripEndFailed(name: String) -> String { text("trip.end.failed", ["name": name]) }
    /// このTripのチャットの通知
    static var tripChatNotifyRow: String { text("trip.chat.notify.row") }
    /// 友だちをのせよう
    static var tripBoardingTitle: String { text("trip.boarding.title") }
    /// アプリがない人も、リンクでパスが見えてそのまま入れます
    static var tripBoardingLinkNote: String { text("trip.boarding.linkNote") }
    /// ラストコール
    static var notifLastCallTitle: String { text("notif.lastCall.title") }
    /// あと10分。今日の1枚を撮ろう
    static var notifLastCallBody: String { text("notif.lastCall.body") }
    /// あと10分。撮ると、きのうの1枚がひらく
    static var notifLastCallBodyYesterday: String { text("notif.lastCall.bodyYesterday") }
    /// 朝9:00
    static var notifSettingMorningTitle: String { text("notif.setting.morning.title") }
    /// きのう撮った日だけ
    static var notifSettingMorningSub: String { text("notif.setting.morning.sub") }
    /// 23:50・今日まだ撮っていない日だけ
    static var notifSettingLastCallSub: String { text("notif.setting.lastCall.sub") }
    /// 相手が承認したら知らせます
    static var notifAskFriendLine: String { text("notif.ask.friend.line") }
    /// 友だちの申請・承認・Tripの招待
    static var notifAskFriendSub: String { text("notif.ask.friend.sub") }
    /// みんなが撮ったら知らせます
    static var notifAskTripLine: String { text("notif.ask.trip.line") }
    /// Tripのチャット・9:00にひらいた
    static var notifAskTripSub: String { text("notif.ask.trip.sub") }
    /// 招待した人が来たら知らせます
    static var notifAskInviteLine: String { text("notif.ask.invite.line") }
    /// 来た時と、友だちの申請・承認
    static var notifAskInviteSub: String { text("notif.ask.invite.sub") }
    /// 送りました。来たら知らせます
    static var inviteSentToast: String { text("invite.sent.toast") }
    /// 設定からいつでもオンにできます
    static var notifDeniedHint: String { text("notif.denied.hint") }
    /// きょう1枚撮ると、あしたの9:00にひらく
    static var onboardingFinishFirstShot: String { text("onboarding.finish.firstShot") }
    /// 入れたら、このリンクをもう一度押してね。貼りつけでもひらきます
    static var invitePageStoreHint: String { text("invite.page.storeHint") }
    /// 招待されて、来ましたか?
    static var invitePasteTitle: String { text("invite.paste.title") }
    /// 朝の9:00と夜のラストコール、友だちとTripのこと
    static var onboardingNotifySub: String { text("onboarding.notify.sub") }
    /// 9:00から撮れる
    static var filmSubNight: String { text("film.sub.night") }
    /// 24:00まで、あと3枚撮れる
    static var filmSubZero: String { text("film.sub.zero") }
    /// 撮るとひらく・24:00まで
    static var filmSubWaiting: String { text("film.sub.waiting") }
    /// 今日撮れるのは、あと
    static var filmLeadZero: String { text("film.lead.zero") }
    /// ひらくまで
    static var filmLeadShot: String { text("film.lead.shot") }
    /// 9:00まで
    static var filmLeadNight: String { text("film.lead.night") }
    /// 撮る
    static var filmEmptyShoot: String { text("film.empty.shoot") }
    /// Shoot
    static var tagShoot: String { text("tag.shoot") }
    /// 撮る
    static var tagShootA11y: String { text("tag.shoot.a11y") }
    /// つけずに撮る
    static var tagShootBare: String { text("tag.shoot.bare") }
    /// タグをつけずに撮る
    static var tagShootBareA11y: String { text("tag.shoot.bare.a11y") }
    /// いま人気
    static var tagPopular: String { text("tag.popular") }
    /// {n}枚目。まだ撮っていない
    static func filmEmptyA11y(n: String) -> String { text("film.empty.a11y", ["n": n]) }
    /// 今日のフィルム、ぜんぶ撮った
    static var filmDoneTitle: String { text("film.done.title") }
    /// あした撮るたびに、1枚ずつひらく
    static var filmDoneAfter: String { text("film.done.after") }
    /// のせた写真から、3枚まで
    static var emptyPinnedLine: String { text("empty.pinned.line") }
    /// まだ、ピンした写真はありません
    static var emptyPinnedFriend: String { text("empty.pinned.friend") }
    /// {n}枚目。空いています
    static func emptySlotA11y(n: String) -> String { text("empty.slot.a11y", ["n": n]) }
    /// あと{time}
    static func timeLeft(time: String) -> String { text("time.left", ["time": time]) }
    /// あしたの9:00から、撮るとひらく
    static var filmSubShot: String { text("film.sub.shot") }
    /// あした撮るとひらく
    static var filmSubShotShort: String { text("film.sub.shot.short") }
    /// あとで送ります
    static var filmPendingLaterShort: String { text("film.pending.later.short") }
    /// 9:00から、⏎1枚撮るたびに1枚ひらく
    static var nightLeadShot: String { text("night.lead.shot") }
    /// きのうの{count}枚が待ってる・撮るとひらく
    static func filmSubWaitingCount(count: String) -> String { text("film.sub.waitingCount", ["count": count]) }
    /// 1枚撮るとひらく
    static var notYetShoot: String { text("notYet.shoot") }
    /// 9:00にひらく
    static var notYetDevelop: String { text("notYet.develop") }
    /// 今日のうちに友だちになると、この1枚が見られる
    static var revealNoFriendsLine: String { text("reveal.noFriends.line") }
    /// 見せたい人を招待する
    static var revealNoFriendsInvite: String { text("reveal.noFriends.invite") }
    /// どの1枚がひらくかは、ひらくまでわからない
    static var revealRandomFirst: String { text("reveal.random.first") }
    /// 9:00から、⏎今日の3枚が撮れる
    static var nightLeadZero: String { text("night.lead.zero") }
    /// 9:00まで、{left}。{lead}
    static func nightA11y(left: String, lead: String) -> String { text("night.a11y", ["left": left, "lead": lead]) }
    /// きのうの{count}枚が待ってる
    static func morningLead(count: String) -> String { text("morning.lead", ["count": count]) }
    /// 今日1枚撮るたびに、1枚ずつひらきます。
    static var morningSub: String { text("morning.sub") }
    /// 24:00をすぎると、のせなかった写真は自分だけに、ひらかなかった写真は消えます
    static var revealPostRule: String { text("reveal.postRule") }
    /// 撮った写真は、あしたの9:00から、1枚撮るたびに1枚ひらきます。それまで、だれも見られません。あしたの24:00までにひらかなかった写真は消え、のせなかった写真は自分だけになります。見ないで待った時間も、その写真の一部になります。
    static var faqWaitA: String { text("faq.wait.a") }
    /// 今日は、ここまで
    static var cameraDeniedUsedTitle: String { text("camera.denied.used.title") }
    /// 3枚、撮りました
    static var cameraDeniedUsedDetail: String { text("camera.denied.used.detail") }
    /// 今日は、ここまで。あしたの9:00から、また3枚撮れる
    static var cameraDeniedUsedSpoken: String { text("camera.denied.used.spoken") }
    /// おやすみの時間
    static var cameraDeniedNightTitle: String { text("camera.denied.night.title") }
    /// 9:00から、今日の3枚が撮れる
    static var cameraDeniedNightDetail: String { text("camera.denied.night.detail") }
    /// おやすみの時間。9:00から、今日の3枚が撮れる
    static var cameraDeniedNightSpoken: String { text("camera.denied.night.spoken") }
    /// 電波がもどったらひらきます
    static var revealOffline: String { text("reveal.offline") }
    /// 送れませんでした
    static var toastSendFailed: String { text("toast.sendFailed") }
    /// {total}枚中{n}枚
    static func a11yProgress(total: String, n: String) -> String { text("a11y.progress", ["total": total, "n": n]) }
    /// {total}段のうち{n}段目
    static func a11yStep(total: String, n: String) -> String { text("a11y.step", ["total": total, "n": n]) }
    /// {total}場面のうち{n}場面目
    static func a11yScene(total: String, n: String) -> String { text("a11y.scene", ["total": total, "n": n]) }
    /// {total}ページのうち{n}ページ目
    static func a11yPage(total: String, n: String) -> String { text("a11y.page", ["total": total, "n": n]) }
    /// 読みこみ中
    static var a11yLoading: String { text("a11y.loading") }
    /// あと{time}
    static func a11yRemaining(time: String) -> String { text("a11y.remaining", ["time": time]) }
    /// 現像中をひらく
    static var a11yFilmHintDevelop: String { text("a11y.film.hint.develop") }
    /// 残り時間と、撮るボタンをひらく
    static var a11yFilmHintSheet: String { text("a11y.film.hint.sheet") }
    /// 残り時間をひらく
    static var a11yFilmHintNight: String { text("a11y.film.hint.night") }
    /// まだひらいていません
    static var a11yPhotoLocked: String { text("a11y.photo.locked") }
    /// 9:00から、いっしょに撮れる
    static var nightInviteLine: String { text("night.invite.line") }
    /// 友だちがさがす時に使う・14日ごとに変えられる
    static var handleHint: String { text("handle.hint") }
    /// 電波をたしかめて、もう一度
    static var handleOffline: String { text("handle.offline") }
    /// 通知はまだ決めていません
    static var notifUndecided: String { text("notif.undecided") }
    /// オンにすると、友だちの申請やTripの招待をすぐ受けとれます
    static var notifPermissionBody: String { text("notif.permission.body") }
    /// 元にもどす
    static var actionUndo: String { text("action.undo") }
    /// はじめる
    static var actionStart: String { text("action.start") }
    /// とじる
    static var actionClose: String { text("action.close") }
    /// もう一度
    static var actionRetry: String { text("action.retry") }
    /// @IDでさがす
    static var actionSearchByID: String { text("action.searchByID") }
    /// 相手には知らされません
    static var friendRequestDeclineNote: String { text("friend.request.decline.note") }
    /// {name}の申請を断りました。相手には知らされません
    static func friendRequestDeclineUndoA11y(name: String) -> String { text("friend.request.decline.undo.a11y", ["name": name]) }
    /// 友だちになる
    static var inviteLinkJoin: String { text("invite.link.join") }
    /// 押すと、すぐ友だちになります
    static var inviteLinkHowDirect: String { text("invite.link.how.direct") }
    /// 申請すると、{name}に届きます。⏎{name}が承認したら友だちです
    static func inviteLinkHowStory(name: String) -> String { text("invite.link.how.story", ["name": name]) }
    /// {name}に申請を送りました
    static func inviteLinkRequested(name: String) -> String { text("invite.link.requested", ["name": name]) }
    /// 承認されると友だちになります
    static var inviteLinkRequestedSub: String { text("invite.link.requested.sub") }
    /// このリンクは使えません
    static var inviteLinkUnusable: String { text("invite.link.unusable") }
    /// これはあなたのリンクです
    static var inviteLinkOwn: String { text("invite.link.own") }
    /// しばらくしてから、もう一度
    static var inviteLinkLimited: String { text("invite.link.limited") }
    /// つながりませんでした
    static var inviteLinkFailed: String { text("invite.link.failed") }
    /// あしたの9:00、{name}の写真もひらきます
    static func joinedLine(name: String) -> String { text("joined.line", ["name": name]) }
    /// 友だちになりました
    static var friendBecameShort: String { text("friend.became.short") }
    /// {name}からの招待です。アプリで開くと、すぐ友だちになります
    static func invitePageDirect(name: String) -> String { text("invite.page.direct", ["name": name]) }
    /// App Storeで入手
    static var invitePageGet: String { text("invite.page.get") }
    /// App Storeで入手(準備中)
    static var invitePageGetSoon: String { text("invite.page.getSoon") }
    /// アプリで開く
    static var invitePageOpen: String { text("invite.page.open") }
    /// Lattagは、撮った次の日の9:00にひらく写真のSNSです
    static var invitePageAbout: String { text("invite.page.about") }
    /// もう一度送ってもらうか、アプリで相手の@IDをさがしてください
    static var invitePageUnusableSub: String { text("invite.page.unusable.sub") }
    /// アプリで@IDをさがす
    static var invitePageSearchInApp: String { text("invite.page.searchInApp") }
    /// 報告する
    static var s50ReportTitle: String { text("s50_report.title") }
    /// {name}の写真を報告します
    static func s50ReportLeadShot(name: String) -> String { text("s50_report.leadShot", ["name": name]) }
    /// {name}を報告します
    static func s50ReportLeadUser(name: String) -> String { text("s50_report.leadUser", ["name": name]) }
    /// 運営に知らせます
    static var s50ReportLeadPlain: String { text("s50_report.leadPlain") }
    /// どの写真ですか
    static var s50ReportPickPhoto: String { text("s50_report.pickPhoto") }
    /// {n}枚目の写真
    static func s50ReportPhotoA11y(n: String) -> String { text("s50_report.photoA11y", ["n": n]) }
    /// 理由
    static var s50ReportReasonHead: String { text("s50_report.reasonHead") }
    /// 性的な内容
    static var s50ReportReasonNudity: String { text("s50_report.reason.nudity") }
    /// 暴力的な内容
    static var s50ReportReasonViolence: String { text("s50_report.reason.violence") }
    /// いじめ・嫌がらせ
    static var s50ReportReasonBullying: String { text("s50_report.reason.bullying") }
    /// スパム・なりすまし
    static var s50ReportReasonSpam: String { text("s50_report.reason.spam") }
    /// 自傷・自殺
    static var s50ReportReasonSelfHarm: String { text("s50_report.reason.selfHarm") }
    /// 子どもの安全
    static var s50ReportReasonMinorSafety: String { text("s50_report.reason.minorSafety") }
    /// その他
    static var s50ReportReasonOther: String { text("s50_report.reason.other") }
    /// くわしく(書かなくてもよい)
    static var s50ReportNotePlaceholder: String { text("s50_report.notePlaceholder") }
    /// 報告を送る
    static var s50ReportSend: String { text("s50_report.send") }
    /// 送ると、この人の投稿はあなたに見えなくなります
    static var s50ReportMuteNote: String { text("s50_report.muteNote") }
    /// 送りました
    static var s50ReportDoneTitle: String { text("s50_report.doneTitle") }
    /// ありがとうございます。運営が確認します
    static var s50ReportDoneBody: String { text("s50_report.doneBody") }
    /// 報告を送れませんでした
    static var s50ReportFailed: String { text("s50_report.failed") }
    /// この写真を報告
    static var s50MenuReportPhoto: String { text("s50_menu.reportPhoto") }
    /// {name}を報告
    static func s50MenuReportUser(name: String) -> String { text("s50_menu.reportUser", ["name": name]) }
    /// ブロック
    static var s50MenuBlock: String { text("s50_menu.block") }
    /// {name}のメニュー
    static func s50MenuA11y(name: String) -> String { text("s50_menu.a11y", ["name": name]) }
    /// {name}をブロックしますか
    static func s50BlockConfirmTitle(name: String) -> String { text("s50_block.confirmTitle", ["name": name]) }
    /// おたがいに、投稿が見えなくなります。設定からもとにもどせます
    static var s50BlockConfirmBody: String { text("s50_block.confirmBody") }
    /// {name}をブロックしました
    static func s50BlockDone(name: String) -> String { text("s50_block.done", ["name": name]) }
    /// ブロックできませんでした
    static var s50BlockFailed: String { text("s50_block.failed") }
    /// ブロックした人
    static var s50BlockedTitle: String { text("s50_blocked.title") }
    /// ここから解除できます
    static var s50BlockedRowSub: String { text("s50_blocked.rowSub") }
    /// ブロックした人はいません
    static var s50BlockedEmpty: String { text("s50_blocked.empty") }
    /// 読みこめませんでした
    static var s50BlockedLoadFailed: String { text("s50_blocked.loadFailed") }
    /// 解除
    static var s50BlockedUnblock: String { text("s50_blocked.unblock") }
    /// {name}のブロックを解除
    static func s50BlockedUnblockA11y(name: String) -> String { text("s50_blocked.unblockA11y", ["name": name]) }
    /// {name}のブロックを解除しますか
    static func s50BlockedConfirmTitle(name: String) -> String { text("s50_blocked.confirmTitle", ["name": name]) }
    /// 友だちには自動でもどりません。もどる時は、もう一度申請します
    static var s50BlockedConfirmBody: String { text("s50_blocked.confirmBody") }
    /// {name}のブロックを解除しました
    static func s50BlockedUnblocked(name: String) -> String { text("s50_blocked.unblocked", ["name": name]) }
    /// 解除できませんでした
    static var s50BlockedFailed: String { text("s50_blocked.failed") }
    /// だれか
    static var s50BlockedSomeone: String { text("s50_blocked.someone") }
    /// 問い合わせ
    static var s50ContactRow: String { text("s50_contact.row") }
    /// 不具合や気づいたことを送る
    static var s50ContactRowSub: String { text("s50_contact.rowSub") }
    /// 問い合わせ
    static var s50ContactTitle: String { text("s50_contact.title") }
    /// 運営が読みます。ひとりずつの返事はできないことがあります
    static var s50ContactLead: String { text("s50_contact.lead") }
    /// 種類
    static var s50ContactKindHead: String { text("s50_contact.kindHead") }
    /// 不具合
    static var s50ContactKindBug: String { text("s50_contact.kind.bug") }
    /// アカウント
    static var s50ContactKindAccount: String { text("s50_contact.kind.account") }
    /// 安全・通報
    static var s50ContactKindSafety: String { text("s50_contact.kind.safety") }
    /// その他
    static var s50ContactKindOther: String { text("s50_contact.kind.other") }
    /// できるだけくわしく書いてください
    static var s50ContactPlaceholder: String { text("s50_contact.placeholder") }
    /// 送る
    static var s50ContactSend: String { text("s50_contact.send") }
    /// 送りました。ありがとうございます
    static var s50ContactSent: String { text("s50_contact.sent") }
    /// 送れませんでした
    static var s50ContactFailed: String { text("s50_contact.failed") }
    /// 問い合わせを送る
    static var s50ContactHelpButton: String { text("s50_contact.helpButton") }
    /// 生まれた年
    static var s50AgeTitle: String { text("s50_age.title") }
    /// 公開にできるのは18歳からです。入れた年は、あとから変えられません
    static var s50AgeLead: String { text("s50_age.lead") }
    /// {year}年
    static func s50AgeYearLabel(year: String) -> String { text("s50_age.yearLabel", ["year": year]) }
    /// 選んでください
    static var s50AgePick: String { text("s50_age.pick") }
    /// これで公開にする
    static var s50AgeNext: String { text("s50_age.next") }
    /// 18歳以上と確かめられるまで、公開にできません。生まれた年をまちがえた時は、設定の問い合わせから知らせてください
    static var s50AgeUnder: String { text("s50_age.under") }
    /// 最後に、Appleでもう一度たしかめます
    static var s50DeleteAppleNote: String { text("s50_delete.appleNote") }
    /// 削除できませんでした。通信を確かめて、もう一度お試しください
    static var s50DeleteFailed: String { text("s50_delete.failed") }
    /// Appleでたしかめられませんでした。もう一度お試しください
    static var s50DeleteAppleCancelled: String { text("s50_delete.appleCancelled") }
    /// Appleとの連携を外せませんでした。もう一度長押しすると、連携だけ残して削除します。連携は、iPhoneの設定の「Appleでサインイン」から外せます
    static var s50DeleteRevokeFailed: String { text("s50_delete.revokeFailed") }
    /// 削除がとちゅうで止まりました。もう一度長押しすると、残りを消します
    static var s50DeleteFailedRetry: String { text("s50_delete.failedRetry") }
    /// 見た人は名前とアイコンを見て申請できます。あなたが承認するまで、写真は見えません
    static var inviteStorySheetNote: String { text("invite.story.sheetNote") }
    /// {name}からの招待
    static func onboardingInviteFrom(name: String) -> String { text("onboarding.invite.from", ["name": name]) }
    /// LINEで送る
    static var onboardingInviteLine: String { text("onboarding.invite.line") }
    /// きょうの1枚が、あしたの9:00に友だちとひらく
    static var onboardingSigninKicker: String { text("onboarding.signin.kicker") }
    /// Appleでつなぎなおす
    static var reconnectTitle: String { text("reconnect.title") }
    /// つなぐまで、友だちと通知が使えません
    static var reconnectLead: String { text("reconnect.lead") }
    /// これまでの写真と友だちは、そのままです
    static var reconnectKeep: String { text("reconnect.keep") }
    /// あとで
    static var reconnectLater: String { text("reconnect.later") }
    /// ちがうApple IDです。いつものApple IDでえらんでください
    static var reconnectErrorMismatch: String { text("reconnect.error.mismatch") }
    /// つなげませんでした。あとでもう一度ためしてください
    static var reconnectErrorFailed: String { text("reconnect.error.failed") }
    /// 動画を再生
    static var videoPlayA11y: String { text("video.play.a11y") }
    /// 音を出す
    static var videoSoundOnA11y: String { text("video.sound.on.a11y") }
    /// 音を消す
    static var videoSoundOffA11y: String { text("video.sound.off.a11y") }
    /// 動画・{time}
    static func videoBadgeA11y(time: String) -> String { text("video.badge.a11y", ["time": time]) }
    /// 動画
    static var videoBadgePlainA11y: String { text("video.badge.plain.a11y") }
    /// PHOTO
    static var captureModePhoto: String { text("capture.mode.photo") }
    /// VIDEO
    static var captureModeVideo: String { text("capture.mode.video") }
    /// 写真
    static var captureModePhotoA11y: String { text("capture.mode.photo.a11y") }
    /// 動画
    static var captureModeVideoA11y: String { text("capture.mode.video.a11y") }
    /// 左右にスワイプしても切りかわります
    static var captureModeA11yHint: String { text("capture.mode.a11y.hint") }
    /// 長押しで撮る
    static var captureHintPhoto: String { text("capture.hint.photo") }
    /// 押しているあいだ録画・10秒まで
    static var captureHintVideo: String { text("capture.hint.video") }
    /// はなすと止まる
    static var captureHintRecording: String { text("capture.hint.recording") }
    /// もうすぐ10秒
    static var captureHintLate: String { text("capture.hint.late") }
    /// 今日は、ここまで
    static var captureHintDone: String { text("capture.hint.done") }
    /// 押しているあいだ録画。10秒まで
    static var captureShutterVideoA11y: String { text("capture.shutter.video.a11y") }
    /// 録画を止める
    static var captureShutterRecordingA11y: String { text("capture.shutter.recording.a11y") }
    /// Open it
    static var zeroHeadingLead: String { text("zero.heading.lead") }
    /// together.
    static var zeroHeadingEm: String { text("zero.heading.em") }
    /// きょうの1枚は、あしたの9:00に同時にひらく。
    static var zeroSub: String { text("zero.sub") }
    /// この1枚は、あしたの9:00にひらく。
    static var zeroSubShot: String { text("zero.sub.shot") }
    /// 1枚撮ると、きのうの1枚がひらく。
    static var zeroSubYesterday: String { text("zero.sub.yesterday") }
    /// タップで撮る
    static var zeroChekiTap: String { text("zero.cheki.tap") }
    /// 9:00までひみつ
    static var zeroChekiSealed: String { text("zero.cheki.sealed") }
    /// 撮るとひらく
    static var zeroChekiYesterday: String { text("zero.cheki.yesterday") }
    /// きょうの1枚を撮る
    static var zeroChekiA11yReady: String { text("zero.cheki.a11y.ready") }
    /// じぶんのきょうの1枚。あしたの9:00にひらく
    static var zeroChekiA11ySealed: String { text("zero.cheki.a11y.sealed") }
    /// じぶんのきのうの1枚。1枚撮るとひらく
    static var zeroChekiA11yYesterday: String { text("zero.cheki.a11y.yesterday") }
    /// 友だちをよぶ
    static var zeroCta: String { text("zero.cta") }
    /// お知らせを見る
    static var zeroCtaInbox: String { text("zero.cta.inbox") }
    /// LINEかQRなら、すぐつながる
    static var zeroHint: String { text("zero.hint") }
    /// 承認すると、友だちに
    static var zeroHintInbox: String { text("zero.hint.inbox") }
    /// Bring someone.
    static var inviteSheetHeading: String { text("invite.sheet.heading") }
    /// FROM
    static var zeroEnvelopeFrom: String { text("zero.envelope.from") }
    /// TO
    static var zeroEnvelopeTo: String { text("zero.envelope.to") }
    /// だれに送る？
    static var zeroEnvelopeToEmpty: String { text("zero.envelope.to.empty") }
    /// だれか来ています
    static var zeroEnvelopeToInbox: String { text("zero.envelope.to.inbox") }
    /// タップして送る
    static var zeroEnvelopeTap: String { text("zero.envelope.tap") }
    /// タップして、お知らせを見る
    static var zeroEnvelopeTapInbox: String { text("zero.envelope.tap.inbox") }
    /// 友だちをよぶ
    static var inviteSheetTitle: String { text("invite.sheet.title") }
    /// LINE・QR・リンクは、来たらすぐ友だち。⏎ストーリーから来た人は、あなたが承認してから。
    static var inviteSheetSub: String { text("invite.sheet.sub") }
    /// LINEで送る
    static var inviteSheetLine: String { text("invite.sheet.line") }
    /// QRを見せる
    static var inviteSheetQr: String { text("invite.sheet.qr") }
    /// リンクをコピー
    static var inviteSheetLink: String { text("invite.sheet.link") }
    /// ストーリーに貼る
    static var inviteSheetStory: String { text("invite.sheet.story") }
    /// すぐ友だち
    static var inviteSheetDirect: String { text("invite.sheet.direct") }
    /// 承認してから
    static var inviteSheetApprove: String { text("invite.sheet.approve") }
    /// コピーしました
    static var inviteSheetCopied: String { text("invite.sheet.copied") }
    /// あとで
    static var inviteSheetLater: String { text("invite.sheet.later") }
    /// アカウントの公開
    static var publicSettingsTitle: String { text("public.settings.title") }
    /// 鍵・写真は友だちだけ
    static var publicSettingsSubPrivate: String { text("public.settings.subPrivate") }
    /// 公開・だれでも写真を見られる
    static var publicSettingsSubPublic: String { text("public.settings.subPublic") }
    /// フォロワー
    static var publicFollowers: String { text("public.followers") }
    /// あなたをフォローしている人
    static var publicFollowersSub: String { text("public.followers.sub") }
    /// フォロー中
    static var publicFollowing: String { text("public.following") }
    /// あなたがフォローしている人
    static var publicFollowingSub: String { text("public.following.sub") }
    /// 鍵
    static var publicOptionPrivate: String { text("public.option.private") }
    /// 写真は友だちだけ
    static var publicOptionPrivateSub: String { text("public.option.privateSub") }
    /// 公開
    static var publicOptionPublic: String { text("public.option.public") }
    /// だれでも写真を見られる
    static var publicOptionPublicSub: String { text("public.option.publicSub") }
    /// 公開にしますか
    static var publicConfirmToPublicTitle: String { text("public.confirm.toPublic.title") }
    /// @IDを知っている人なら、だれでも写真を見られます
    static var publicConfirmToPublicAnyone: String { text("public.confirm.toPublic.anyone") }
    /// 承認なしでフォローされます
    static var publicConfirmToPublicFollow: String { text("public.confirm.toPublic.follow") }
    /// 場所は出ません
    static var publicConfirmToPublicPlace: String { text("public.confirm.toPublic.place") }
    /// 鍵にもどすと、フォロワーは全員外れます
    static var publicConfirmToPublicBack: String { text("public.confirm.toPublic.back") }
    /// 公開にする
    static var publicConfirmToPublicButton: String { text("public.confirm.toPublic.button") }
    /// 鍵にもどしますか
    static var publicConfirmToPrivateTitle: String { text("public.confirm.toPrivate.title") }
    /// フォロワーは全員外れます。相手には知らされません
    static var publicConfirmToPrivateFollowers: String { text("public.confirm.toPrivate.followers") }
    /// 友だちはそのままです
    static var publicConfirmToPrivateFriends: String { text("public.confirm.toPrivate.friends") }
    /// 公開だった写真も、友だちだけに見えます
    static var publicConfirmToPrivatePhotos: String { text("public.confirm.toPrivate.photos") }
    /// 鍵にする
    static var publicConfirmToPrivateButton: String { text("public.confirm.toPrivate.button") }
    /// 今日はもう切りかえられません
    static var publicLimited: String { text("public.limited") }
    /// フォロー
    static var publicFollow: String { text("public.follow") }
    /// 友だち申請
    static var publicRequestFriend: String { text("public.requestFriend") }
    /// フォローをやめますか
    static var publicUnfollowTitle: String { text("public.unfollow.title") }
    /// フォローをやめる
    static var publicUnfollowButton: String { text("public.unfollow.button") }
    /// 相手には知らされません
    static var publicUnfollowNote: String { text("public.unfollow.note") }
    /// 友だちだけに写真を見せています
    static var publicPrivateAccount: String { text("public.privateAccount") }
    /// 鍵アカウントです。友だち申請をしてください
    static var publicPrivateAccountToast: String { text("public.privateAccount.toast") }
    /// 公開の写真・7日で消えます
    static var publicRecentNote: String { text("public.recent.note") }
    /// 9:00にひらきます
    static var publicRecentLocked: String { text("public.recent.locked") }
    /// 公開の写真はまだありません
    static var publicRecentEmpty: String { text("public.recent.empty") }
    /// フォロー中の人の公開の写真
    static var publicFeedSub: String { text("public.feed.sub") }
    /// 友だちだけ
    static var publicChipFriendsOnly: String { text("public.chip.friendsOnly") }
    /// オンにすると、この1枚は友だちだけに見えます
    static var publicChipHint: String { text("public.chip.hint") }
    /// 外す
    static var publicListRemove: String { text("public.list.remove") }
    /// {name}をフォロワーから外しますか
    static func publicListRemoveTitle(name: String) -> String { text("public.list.removeTitle", ["name": name]) }
    /// 相手には知らされません。またフォローされることがあります。止めたい時はブロックしてください
    static var publicListRemoveNote: String { text("public.list.removeNote") }
    /// やめる
    static var publicListUnfollow: String { text("public.list.unfollow") }
    /// まだフォロワーはいません
    static var publicListEmptyFollowers: String { text("public.list.emptyFollowers") }
    /// まだだれもフォローしていません
    static var publicListEmptyFollowing: String { text("public.list.emptyFollowing") }
    /// 新しいフォロワー
    static var publicPrefNewFollower: String { text("public.pref.newFollower") }
    /// だれかにフォローされた時
    static var publicPrefNewFollowerSub: String { text("public.pref.newFollowerSub") }
    /// しばらくしてから、もう一度
    static var publicRateLimited: String { text("public.rateLimited") }
}
