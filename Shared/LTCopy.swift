// 自動で 作る ファイル(手で 直さない)。もと:lattag-server/src/copy.ja.json → python3 -I scripts/gen_copy.py
// アプリと サーバー(push.ts)は 同じ 表を 使う(F-Z-05)。LaterTests/Stage03bCopyTests が 表と 同じかを 見る。
import Foundation

nonisolated enum LTCopy {      // 段階54:どこからでも 呼べる(表は 変わらない 値)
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
        "trip.empty.heading.lead": "Go",
        "trip.empty.heading.em": "somewhere.",
        "trip.empty.tap": "タップして発券",
        "trip.empty.perDay": "1日の枚数",
        "trip.empty.opens": "ひらく",
        "trip.left.toast": "『{name}』からぬけました",
        "trip.ended.toast": "『{name}』をおわりました",
        "trip.leave.failed": "『{name}』からぬけられませんでした。もう一度ためしてください",
        "trip.end.failed": "『{name}』をおわれませんでした。もう一度ためしてください",
        "trip.chat.notify.row": "このTripのチャットの通知",
        "trip.boarding.title": "友だちをのせよう",
        "trip.boarding.linkNote": "アプリがない人も、リンクでパスが見えてそのまま入れます",
        "s58_hub.upcoming": "これから",
        "s58_hub.ended": "おわったTrip",
        "s58_hub.recapReady": "Recapができています",
        "s58_hub.opened": "{day}日目にひらいた{n}枚",
        "s58_hub.notYet": "まだひらいた写真はありません",
        "s58_pass.startsIn": "あと{n}日",
        "s58_pass.dayOf": "{day}日目 / {total}日間",
        "s58_pass.day": "{day}日目",
        "s58_pass.from": "出発",
        "s58_pass.to": "帰り",
        "s58_pass.today": "きょう",
        "s58_pass.qrA11y": "{name}のQRをひらく",
        "s58_pass.until": "みんなの写真がひらくまで",
        "s58_pass.tomorrow": "あしたの",
        "s58_pass.departIn": "出発まで",
        "s58_pass.startDay": "はじまる日",
        "s58_pass.film": "旅のフィルム",
        "s58_pass.allOpened": "ぜんぶひらいた",
        "s58_empty.chipA11y": "{place}で新しいTripをつくる",
        "s58_room.menu.settings": "設定",
        "s58_room.menu.invite": "メンバーを追加",
        "s58_room.menu.recap": "Recapを見る",
        "s58_room.menu.leave": "Tripをぬける",
        "s58_room.menu.a11y": "メニュー",
        "s58_room.chat.title": "トーク",
        "s58_room.chat.empty": "最初のひとことを送る",
        "s58_room.chat.a11y": "トークをひらく",
        "s58_room.chat.unread": "未読{n}件",
        "s58_room.pileEmpty": "まだ",
        "s58_settings.title": "Tripの設定",
        "s58_settings.cover": "表紙",
        "s58_settings.name": "名前",
        "s58_settings.when": "日にち",
        "s58_settings.color": "色",
        "s58_settings.members": "メンバー",
        "s58_settings.notice": "通知",
        "s58_settings.pickPhoto": "写真をえらぶ",
        "s58_settings.namePlaceholder": "Tripの名前",
        "s58_settings.addDates": "日にちを入れる",
        "s58_settings.start": "はじまり",
        "s58_settings.end": "おわり",
        "s58_settings.invite": "よぶ",
        "s58_settings.leave": "Tripをぬける",
        "s58_settings.leaveSub": "あなただけ",
        "s58_settings.endTrip": "Tripをおわる",
        "s58_settings.endSub": "みんな",
        "s58_settings.saved": "Tripを更新しました",
        "s58_settings.failed": "つながっていません。あとでもう一度",
        "s58_gate.skip": "スキップ",
        "s58_gate.passenger": "乗る人",
        "s58_gate.seat": "席",
        "s58_gate.opens": "ひらく",
        "s58_gate.front": "前",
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
        "onboarding.finish.firstShot": "今日の1枚は、あしたの9:00から、撮るとひらく",
        "invite.page.storeHint": "入れたら、このリンクをもう一度押してね。貼りつけでもひらきます",
        "invite.paste.title": "招待されて、来ましたか?",
        "onboarding.notify.sub": "朝の9:00と夜のラストコール、友だちとTripのこと",
        "film.sub.night": "9:00から撮れる",
        "film.sub.zero": "24:00まで、あと3枚撮れる",
        "film.sub.waiting": "撮るとひらく・24:00まで",
        "film.lead.zero": "今日撮れるのは、あと",
        "film.lead.shot": "9:00まで",
        "film.lead.night": "9:00まで",
        "film.empty.shoot": "撮る",
        "tag.shoot": "Shoot",
        "tag.shoot.a11y": "撮る",
        "tag.shoot.bare": "つけずに撮る",
        "tag.shoot.bare.a11y": "タグをつけずに撮る",
        "tag.popular": "いま人気",
        "s64_tag.same": "さっきと同じ",
        "s64_tag.music.a11y": "曲をつける",
        "s64_tag.music.on": "曲。{title}",
        "s64_tag.place.a11y": "場所をつける",
        "s64_tag.place.on": "場所。{place}",
        "s64_place.allow": "位置情報をつかう",
        "s64_place.settings": "設定で位置情報をオンにする",
        "s64_place.retry": "もう一度さがす",
        "film.empty.a11y": "{n}枚目。まだ撮っていない",
        "film.done.title": "今日のフィルム、ぜんぶ撮った",
        "film.done.after": "あしたの9:00から、1枚撮るたびに1枚ひらく",
        "empty.pinned.line": "のせた写真から、3枚まで",
        "empty.pinned.friend": "まだ、ピンした写真はありません",
        "empty.slot.a11y": "{n}枚目。空いています",
        "time.left": "あと{time}",
        "film.sub.shot": "あしたの9:00から、撮るとひらく",
        "film.sub.shot.short": "あした撮るとひらく",
        "s54_rule.open": "あしたの9:00から、1枚撮るたびに1枚ひらく",
        "s54_rule.short": "撮るとひらく",
        "s54_rule.friend": "友だちの写真は、のせた時から見られる",
        "s54_time.hm": "{h}時間{m}分",
        "s54_time.h": "{h}時間",
        "s54_unit.h": "h",
        "s54_unit.m": "m",
        "s54_shotAt": "{time}に撮った",
        "s54_noPlace": "場所なし",
        "s54_sep": "・",
        "film.pending.later.short": "あとで送ります",
        "night.lead.shot": "9:00から、\n1枚撮るたびに1枚ひらく",
        "film.sub.waitingCount": "きのうの{count}枚が待ってる・撮るとひらく",
        "notYet.shoot": "1枚撮るとひらく",
        "notYet.develop": "9:00から、撮るとひらく",
        "reveal.noFriends.line": "今日のうちに友だちになると、この1枚が見られる",
        "reveal.noFriends.invite": "見せたい人を招待する",
        "reveal.random.first": "どの1枚がひらくかは、ひらくまでわからない",
        "s54_reveal.rest": "あと{n}枚は、今日撮るたびにひらく",
        "s54_reveal.allDone": "きのうの写真は、これでぜんぶ",
        "s54_landing.photo.a11y": "写真。あしたの9:00から、撮るとひらく",
        "s54_landing.video.a11y": "動画。あしたの9:00から、撮るとひらく",
        "s54_developing.empty": "撮った写真は、ここに入ります",
        "s54_developing.a11y": "{time}に撮った写真。あしたの9:00から、撮るとひらく",
        "s54_developing.end": "あしたの9:00",
        "s54_widget.today": "今日の写真は、あしたの9:00から撮るとひらく",
        "s54_live.yesterday": "きのうは9:00から、撮るとひらく",
        "s54_widget.yesterdayLine": "きのうの写真",
        "s54_widget.yesterdayDesc": "友だちがのせた、きのうの写真",
        "s54_share.friend": "{name}の「きのう」が届いています。友だちになると、{name}がのせた写真が見られます。",
        "s54_share.story": "撮った1枚を、つぎの日に見せあおう",
        "s54_live.yesterday.a11y": "きのうの写真は、9:00から撮るとひらく",
        "s54_teaser.shotDay": "{day}に撮った",
        "s54_teaser.opens": "ひらくのは",
        "s54_teaser.kind": "かたち",
        "s54_teaser.sealed": "Hide",
        "s54_teaser.guess": "Guess",
        "s54_teaser.guess.answer": "あしたの9:00から、答え合わせ",
        "s54_api.lightsOff": "いまは撮れません。9:00から撮れます",
        "s54_api.tooEarly": "9:00をすぎてから、撮るとひらきます",
        "s54_profile.since": "{year}年{month}月から",
        "s54_profile.edit": "編集",
        "s54_profile.share": "送る",
        "s54_profile.scan": "読む",
        "s54_action.share": "送る",
        "s54_action.save": "保存",
        "s54_action.copy": "コピー",
        "s54_action.copied": "コピーしました",
        "s54_action.copyKey": "KEYをコピー",
        "s54_yesterday.posted": "{friend}のHomeに出ています",
        "s54_yesterday.private": "自分だけ。{friend}には見えません",
        "night.lead.zero": "9:00から、\n今日の3枚が撮れる",
        "night.a11y": "9:00まで、{left}。{lead}",
        "morning.lead": "きのうの{count}枚が待ってる",
        "morning.sub": "今日1枚撮るたびに、きのうの1枚がひらく",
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
        "a11y.film.hint.develop": "今日撮った写真を見る",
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
        "joined.line": "{name}の写真は、のせた時から見られる",
        "friend.became.short": "友だちになりました",
        "invite.page.direct": "{name}からの招待です。アプリで開くと、すぐ友だちになります",
        "invite.page.get": "App Storeで入手",
        "invite.page.getSoon": "App Storeで入手(準備中)",
        "invite.page.open": "アプリで開く",
        "invite.page.about": "Lattagは、撮った1枚が次の日の9:00からひらく写真のSNSです",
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
        "onboarding.name.iconPick": "アイコンの写真をえらぶ",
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
        "capture.mode.photo": "写真",
        "capture.mode.video": "動画",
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
        "zero.sub": "今日の1枚は、あしたの9:00から、撮るとひらく。",
        "zero.sub.shot": "この1枚は、あしたの9:00から、撮るとひらく。",
        "zero.sub.yesterday": "1枚撮ると、きのうの1枚がひらく。",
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
        "public.recent.locked": "9:00から見られる",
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
        "s51_friends_took": "{names}が撮った",
        "s51_dm_report": "通報する",
        "s51_dm_block": "ブロックする",
        "s51_dm_block_title": "{name}をブロックしますか",
        "s51_dm_block_failed": "ブロックできませんでした",
        "s51_dm_send_failed": "送れませんでした。書いた文はのこっています",
        "s51_dm_menu_a11y": "そのほか",
        "s51_dm_send_a11y": "送る",
        "s51_dm_cancel": "やめる",
        "s51_settings_notif_sub": "9:00と、申請",
        "s51_yesterday_sub": "きのう",
        "s61_chat.placeholder": "メッセージ",
        "s61_chat.empty": "最初のひとことを送ろう",
        "s61_chat.offline": "オフラインです。つながってから送ってください",
        "s61_chat.sending": "送信中",
        "s61_chat.failed": "送れませんでした。タップでもう一度",
        "s61_chat.read": "既読",
        "s61_chat.read.a11y": "{names}が読みました",
        "s61_chat.plus.a11y": "写真をえらぶ",
        "s61_chat.sticker.a11y": "ステッカー",
        "s61_chat.reactions.a11y": "リアクション{n}",
        "s61_chat.unsend": "送信を取り消す",
        "s61_chat.photo": "写真",
        "s61_chat.photo.loading.a11y": "写真を読みこんでいます",
        "s61_chat.day.a11y": "{n}日目",
        "s61_chat.reply": "この写真に返信",
        "s61_chat.reply.cancel": "返信をやめる",
        "s61_chat.reply.button": "これに返信",
        "s61_chat.menu.a11y": "メニュー",
        "s61_sticker.heart": "ハート",
        "s61_sticker.star": "星",
        "s61_sticker.spark": "キラキラ",
        "s61_sticker.flower": "花",
        "s61_sticker.hash": "#",
        "s61_dm.sub": "ふたり・7日で消えます",
        "s61_chat.unsend.failed": "取り消せませんでした。電波のよい所でもう一度",
        "s61_chat.reaction.failed": "リアクションを送れませんでした。電波のよい所でもう一度",
        "s61_chat.reaction.unavailable": "いまはリアクションできません。少しあとでもう一度",
        "s61_chat.photo.gone": "この写真は見られません",
        "s55_film.bar.zero": "あと3枚撮れる",
        "s55_pending.title": "まだひらいていない",
        "s55_pending.a11y": "{name}。まだひらいていない",
        "s55_feedCaption.more": "など",
        "s55_card.shootShort": "撮ると1枚ひらく",
        "s57_ago.now": "たった今",
        "s57_ago.m": "{n}分前",
        "s57_ago.h": "{n}時間前",
        "s57_ago.d": "{n}日前",
        "s57_friends.myID": "あなたのID",
        "s57_friends.setID": "IDを決める",
        "s57_friends.copyID": "IDをコピー",
        "s57_friends.editID": "IDを変える",
        "s57_friends.myQR.a11y": "自分のQRを見せる",
        "s57_friends.sendLink": "リンクを送る",
        "s57_friends.empty": "リンクを送ると、すぐ友だちになれます",
        "s57_friends.noneToday": "まだだれも撮っていません",
        "s57_friends.took": "今日撮った",
        "s57_friends.notYet": "まだ撮っていない",
        "s57_friends.prefix": "@{id}ではじまるID",
        "s57_friends.menu.profile": "プロフィールを見る",
        "s57_friends.menu.trip": "Tripに誘う",
        "s57_friends.row.hint": "押すとプロフィール、長押しで早見",
        "s57_card.today": "今日",
        "s57_card.count": "今日{n}枚",
        "s57_inbox.band": "申請とTripの招待がすぐ届きます",
        "s57_inbox.bandOff": "通知がオフです。申請とTripの招待は知らせません",
        "s57_inbox.trips": "Tripの招待",
        "s57_inbox.joined": "参加しました",
        "s57_profile.sealed": "友だちになると見られる",
        "s57_profile.sealedTop": "友だちになると",
        "s57_profile.sealedBottom": "見られる",
        "s57_stat.shots": "撮った",
        "s57_stat.kept": "のこした",
        "s57_stat.waited": "待った",
        "s57_public.requestNote": "毎日の写真を、おたがいに見せあえる",
        "s57_public.followNote": "公開の写真だけ見られる",
        "s57_link.missing": "見つかりませんでした",
        "s57_link.missingSub": "リンクをもう一度送ってもらってください",
        "s57_link.showMine": "自分のQRを見る",
        "s56_wait.line": "きのうの1枚を、ひらく準備をしています",
        "s56_wait.a11y": "きのうの1枚を、ひらく準備をしています。少し待ってください",
        "s56_more": "ほかの操作",
        "s56_reveal.delete": "この写真を消す",
        "s56_reveal.postRule": "24:00をすぎると、のせなかった写真は自分だけに。\nひらかなかった写真は消えます",
        "s56_teaser.sealedNote": "写真は、あなたにもまだ見えない",
        "s56_teaser.guessNote": "見た人に、なにを撮ったか当ててもらう",
        "s56_teaser.stickerNote": "押すとリンクをコピー。ストーリーの「リンク」スタンプに貼る",
        "s59_settings.title": "設定",
        "s59_settings.hapticsSub": "オフで全部止まる",
        "s59_settings.widget": "ウィジェット",
        "s59_settings.widgetSub": "ホーム画面に置く",
        "s59_settings.meHint": "プロフィールを編集",
        "s59_settings.noHandle": "IDはまだありません",
        "s59_settings.logoutTitle": "ログアウトしますか?",
        "s59_settings.logoutBody": "またサインインすれば、同じアカウントにもどれます",
        "s59_notif.title": "通知",
        "s59_notif.offTitle": "通知がオフです",
        "s59_notif.offBody": "9:00と、友だちの申請を知らせます",
        "s59_notif.onTitle": "通知はオンです",
        "s59_notif.onBody": "このiPhoneに届きます",
        "s59_notif.blockedBody": "iPhoneの設定で止まっています",
        "s59_notif.turnOn": "オンにする",
        "s59_notif.test": "テスト通知を送る",
        "s59_notif.openSettings": "設定アプリをひらく",
        "s59_notif.footnote": "届かない時は、iPhoneの設定›通知›Lattagと、集中モードを確かめてください",
        "s59_notif.needPermission": "先に通知をオンにしてください",
        "s59_notif.saveFailed": "保存できませんでした。つながったら送ります",
        "s59_widget.lens": "レンズ",
        "s59_widget.lensDesc": "押すとすぐ撮れる",
        "s59_widget.until9": "9:00まで",
        "s59_widget.until9Desc": "9:00までの時間が見られる",
        "s59_widget.friend": "友だちの1枚",
        "s59_widget.friendDesc": "きのうの友だちの写真が1枚ずつ見られる",
        "s59_widget.friends": "友だち",
        "s59_widget.friendsDesc": "今日撮った友だちが見られる",
        "s59_widget.tripDesc": "Tripでみんなが撮った枚数が見られる",
        "s59_widget.board": "ボード",
        "s59_widget.boardDesc": "きのうの友だちと今日が見られる",
        "s59_widget.count": "のこりの枚数",
        "s59_widget.countDesc": "今日あと何枚撮れるかが見られる",
        "s59_widget.rect": "24:00まで",
        "s59_widget.rectDesc": "24:00までの時間と、きのうの写真が見られる",
        "s59_widget.inline": "時計の上の1行",
        "s59_widget.inlineDesc": "のこりの枚数と24:00までの時間が見られる",
        "s59_widget.guideTitle": "ウィジェット、置きますか?",
        "s59_widget.guideSub": "1つえらぶと、アプリを開かずに見られます",
        "s59_widget.place": "ホームで置く",
        "s59_widget.later": "あとで・設定からできます",
        "s59_widget.placed": "ウィジェットを置けました",
        "s59_widget.notYet": "あとで、設定›ウィジェットからできます",
        "s59_widget.tripEmpty": "旅行・合宿・イベント。1日23枚を、みんなで。",
        "s59_widget.tripCount": "/ {total}枚・みんなで",
        "s59_live.badgeFilm": "撮影中",
        "s59_live.badgeLastCall": "のこり10分",
        "s59_live.badgeOpening": "もうすぐ9:00",
        "s59_live.badgeOpen": "ひらいた",
        "s59_live.opened": "ひらいた・見る",
        "s59_share.title": "ストーリーにのせる",
        "s59_share.waited": "見ないで待った",
        "s59_share.waitedOne": "見ないで待った1枚",
        "s59_share.saved": "写真に保存しました",
        "s59_share.saveFailed": "保存できませんでした",
        "s59_share.saveDenied": "写真への保存がオフです",
        "s59_share.openSettings": "設定をひらく",
        "s59_share.noPhoto": "この写真はカードにできません",
        "s59_share.answer": "答え合わせ",
        "s59_qr.saved": "チェキを写真に保存しました",
        "s59_qr.message": "メッセージ",
        "s59_qr.more": "その他",
        "s59_icon.title": "アイコン",
        "s59_icon.camera": "写真を撮る",
        "s59_icon.library": "ライブラリ",
        "s59_icon.remove": "写真を消す",
        "s59_icon.recent": "最近の写真",
        "s59_icon.pinch": "ピンチで大きさを変えられます",
        "s59_icon.save": "これにする",
        "s59_iconCam.guide": "まるの中に顔をあわせて",
        "s59_iconCam.hint": "タップで撮る",
        "s59_iconCam.retake": "撮りなおす",
        "s59_iconCam.use": "この写真にする",
        "s59_onb.progress": "{total}段のうち{n}段目",
        "s59_onb.tagPick": "3つえらぶ",
        "s59_onb.tagCount": "{need}つのうち{n}つえらんだ",
        "s59_onb.tagHeading": "じぶんを、タグで。",
        "s59_onb.frHeading": "友だちをよぶ",
        "s59_onb.contacts": "連絡先から招待",
        "s59_onb.link": "リンクを送る",
        "s59_onb.ntHeading": "9:00に、しらせる。",
        "s59_onb.lockSample": "9:00のロック画面の見本。{body}",
        "s60_unlock.count": "きのう・1/{n}",
        "s60_unlock.shake": "指で左右にふると、色が出る",
        "s60_unlock.keepShaking": "そのまま、ふって",
        "s60_unlock.post": "のせる",
        "s60_unlock.keep": "自分だけ",
        "s60_unlock.keptToast": "自分だけにしました\n友だちには見えません",
        "s60_join.invitation": "招待",
        "s63_camera.tabCamera": "カメラ",
        "s63_camera.tabAlbum": "アルバム",
        "s63_camera.tabAlbumA11y": "アルバム。新しく{n}件",
        "s63_camera.label": "{code} {name}・{day}日目",
        "s63_camera.labelA11y": "{name}のアルバムをひらく。{day}日目",
        "s63_camera.shutterA11y": "撮る。あと{n}枚",
        "s63_camera.stackA11y": "きょうの写真。あと{n}枚。アルバムをひらく",
        "s63_camera.flashAuto": "フラッシュ、オート",
        "s63_camera.flashOff": "フラッシュ、オフ",
        "s63_camera.timerOff": "セルフタイマー、なし",
        "s63_camera.timerOn": "セルフタイマー、{n}秒",
        "s63_camera.flip": "カメラを切りかえる",
        "s63_camera.night": "9:00から撮れる",
        "s63_camera.full": "きょうの{n}枚は、撮りきりました。あしたの9:00から、また撮れる",
        "s63_camera.failed": "撮れませんでした。もう一度どうぞ",
        "s63_camera.timerCancel": "タイマーを止めました",
        "s73_suggest.title": "知り合いかも",
        "s73_suggest.header": "知り合いかも・共通の友だちがいる人",
        "s73_suggest.more": "{names}ほか",
        "s73_suggest.dismissA11y": "{name}を知り合いかもから外す",
        "s73_suggest.homeA11y": "知り合いかも。{names}。Friendsで見る",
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

    // MARK: 時間の 書き方(段階54 ・ アプリ全体で これ 1つ。ウィジェットも 同じ)

    /// のこり時間。1時間 以上 =「19時間59分」(分は 切りすて ・ ちょうどは「19時間」)、1時間 未満 =「59:12」(分:秒)
    static func remaining(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        guard s >= 3600 else { return String(format: "%d:%02d", s / 60, s % 60) }
        let h = s / 3600, m = (s % 3600) / 60
        return m == 0 ? s54TimeH(h: "\(h)") : s54TimeHm(h: "\(h)", m: "\(m)")
    }

    /// 時刻は H:mm(先頭の 0 なし ・ 12時間制の 端末でも 24時間 ・「午前」を 出さない)。例「9:12」「16:42」
    static func clock(_ date: Date, timeZone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.hour, .minute], from: date)
        return "\(c.hour ?? 0):" + String(format: "%02d", c.minute ?? 0)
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
    /// Go
    static var tripEmptyHeadingLead: String { text("trip.empty.heading.lead") }
    /// somewhere.
    static var tripEmptyHeadingEm: String { text("trip.empty.heading.em") }
    /// タップして発券
    static var tripEmptyTap: String { text("trip.empty.tap") }
    /// 1日の枚数
    static var tripEmptyPerDay: String { text("trip.empty.perDay") }
    /// ひらく
    static var tripEmptyOpens: String { text("trip.empty.opens") }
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
    /// これから
    static var s58HubUpcoming: String { text("s58_hub.upcoming") }
    /// おわったTrip
    static var s58HubEnded: String { text("s58_hub.ended") }
    /// Recapができています
    static var s58HubRecapReady: String { text("s58_hub.recapReady") }
    /// {day}日目にひらいた{n}枚
    static func s58HubOpened(day: String, n: String) -> String { text("s58_hub.opened", ["day": day, "n": n]) }
    /// まだひらいた写真はありません
    static var s58HubNotYet: String { text("s58_hub.notYet") }
    /// あと{n}日
    static func s58PassStartsIn(n: String) -> String { text("s58_pass.startsIn", ["n": n]) }
    /// {day}日目 / {total}日間
    static func s58PassDayOf(day: String, total: String) -> String { text("s58_pass.dayOf", ["day": day, "total": total]) }
    /// {day}日目
    static func s58PassDay(day: String) -> String { text("s58_pass.day", ["day": day]) }
    /// 出発
    static var s58PassFrom: String { text("s58_pass.from") }
    /// 帰り
    static var s58PassTo: String { text("s58_pass.to") }
    /// きょう
    static var s58PassToday: String { text("s58_pass.today") }
    /// {name}のQRをひらく
    static func s58PassQrA11y(name: String) -> String { text("s58_pass.qrA11y", ["name": name]) }
    /// みんなの写真がひらくまで
    static var s58PassUntil: String { text("s58_pass.until") }
    /// あしたの
    static var s58PassTomorrow: String { text("s58_pass.tomorrow") }
    /// 出発まで
    static var s58PassDepartIn: String { text("s58_pass.departIn") }
    /// はじまる日
    static var s58PassStartDay: String { text("s58_pass.startDay") }
    /// 旅のフィルム
    static var s58PassFilm: String { text("s58_pass.film") }
    /// ぜんぶひらいた
    static var s58PassAllOpened: String { text("s58_pass.allOpened") }
    /// {place}で新しいTripをつくる
    static func s58EmptyChipA11y(place: String) -> String { text("s58_empty.chipA11y", ["place": place]) }
    /// 設定
    static var s58RoomMenuSettings: String { text("s58_room.menu.settings") }
    /// メンバーを追加
    static var s58RoomMenuInvite: String { text("s58_room.menu.invite") }
    /// Recapを見る
    static var s58RoomMenuRecap: String { text("s58_room.menu.recap") }
    /// Tripをぬける
    static var s58RoomMenuLeave: String { text("s58_room.menu.leave") }
    /// メニュー
    static var s58RoomMenuA11y: String { text("s58_room.menu.a11y") }
    /// トーク
    static var s58RoomChatTitle: String { text("s58_room.chat.title") }
    /// 最初のひとことを送る
    static var s58RoomChatEmpty: String { text("s58_room.chat.empty") }
    /// トークをひらく
    static var s58RoomChatA11y: String { text("s58_room.chat.a11y") }
    /// 未読{n}件
    static func s58RoomChatUnread(n: String) -> String { text("s58_room.chat.unread", ["n": n]) }
    /// まだ
    static var s58RoomPileEmpty: String { text("s58_room.pileEmpty") }
    /// Tripの設定
    static var s58SettingsTitle: String { text("s58_settings.title") }
    /// 表紙
    static var s58SettingsCover: String { text("s58_settings.cover") }
    /// 名前
    static var s58SettingsName: String { text("s58_settings.name") }
    /// 日にち
    static var s58SettingsWhen: String { text("s58_settings.when") }
    /// 色
    static var s58SettingsColor: String { text("s58_settings.color") }
    /// メンバー
    static var s58SettingsMembers: String { text("s58_settings.members") }
    /// 通知
    static var s58SettingsNotice: String { text("s58_settings.notice") }
    /// 写真をえらぶ
    static var s58SettingsPickPhoto: String { text("s58_settings.pickPhoto") }
    /// Tripの名前
    static var s58SettingsNamePlaceholder: String { text("s58_settings.namePlaceholder") }
    /// 日にちを入れる
    static var s58SettingsAddDates: String { text("s58_settings.addDates") }
    /// はじまり
    static var s58SettingsStart: String { text("s58_settings.start") }
    /// おわり
    static var s58SettingsEnd: String { text("s58_settings.end") }
    /// よぶ
    static var s58SettingsInvite: String { text("s58_settings.invite") }
    /// Tripをぬける
    static var s58SettingsLeave: String { text("s58_settings.leave") }
    /// あなただけ
    static var s58SettingsLeaveSub: String { text("s58_settings.leaveSub") }
    /// Tripをおわる
    static var s58SettingsEndTrip: String { text("s58_settings.endTrip") }
    /// みんな
    static var s58SettingsEndSub: String { text("s58_settings.endSub") }
    /// Tripを更新しました
    static var s58SettingsSaved: String { text("s58_settings.saved") }
    /// つながっていません。あとでもう一度
    static var s58SettingsFailed: String { text("s58_settings.failed") }
    /// スキップ
    static var s58GateSkip: String { text("s58_gate.skip") }
    /// 乗る人
    static var s58GatePassenger: String { text("s58_gate.passenger") }
    /// 席
    static var s58GateSeat: String { text("s58_gate.seat") }
    /// ひらく
    static var s58GateOpens: String { text("s58_gate.opens") }
    /// 前
    static var s58GateFront: String { text("s58_gate.front") }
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
    /// 今日の1枚は、あしたの9:00から、撮るとひらく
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
    /// 9:00まで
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
    /// さっきと同じ
    static var s64TagSame: String { text("s64_tag.same") }
    /// 曲をつける
    static var s64TagMusicA11y: String { text("s64_tag.music.a11y") }
    /// 曲。{title}
    static func s64TagMusicOn(title: String) -> String { text("s64_tag.music.on", ["title": title]) }
    /// 場所をつける
    static var s64TagPlaceA11y: String { text("s64_tag.place.a11y") }
    /// 場所。{place}
    static func s64TagPlaceOn(place: String) -> String { text("s64_tag.place.on", ["place": place]) }
    /// 位置情報をつかう
    static var s64PlaceAllow: String { text("s64_place.allow") }
    /// 設定で位置情報をオンにする
    static var s64PlaceSettings: String { text("s64_place.settings") }
    /// もう一度さがす
    static var s64PlaceRetry: String { text("s64_place.retry") }
    /// {n}枚目。まだ撮っていない
    static func filmEmptyA11y(n: String) -> String { text("film.empty.a11y", ["n": n]) }
    /// 今日のフィルム、ぜんぶ撮った
    static var filmDoneTitle: String { text("film.done.title") }
    /// あしたの9:00から、1枚撮るたびに1枚ひらく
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
    /// あしたの9:00から、1枚撮るたびに1枚ひらく
    static var s54RuleOpen: String { text("s54_rule.open") }
    /// 撮るとひらく
    static var s54RuleShort: String { text("s54_rule.short") }
    /// 友だちの写真は、のせた時から見られる
    static var s54RuleFriend: String { text("s54_rule.friend") }
    /// {h}時間{m}分
    static func s54TimeHm(h: String, m: String) -> String { text("s54_time.hm", ["h": h, "m": m]) }
    /// {h}時間
    static func s54TimeH(h: String) -> String { text("s54_time.h", ["h": h]) }
    /// h
    static var s54UnitH: String { text("s54_unit.h") }
    /// m
    static var s54UnitM: String { text("s54_unit.m") }
    /// {time}に撮った
    static func s54ShotAt(time: String) -> String { text("s54_shotAt", ["time": time]) }
    /// 場所なし
    static var s54NoPlace: String { text("s54_noPlace") }
    /// ・
    static var s54Sep: String { text("s54_sep") }
    /// あとで送ります
    static var filmPendingLaterShort: String { text("film.pending.later.short") }
    /// 9:00から、⏎1枚撮るたびに1枚ひらく
    static var nightLeadShot: String { text("night.lead.shot") }
    /// きのうの{count}枚が待ってる・撮るとひらく
    static func filmSubWaitingCount(count: String) -> String { text("film.sub.waitingCount", ["count": count]) }
    /// 1枚撮るとひらく
    static var notYetShoot: String { text("notYet.shoot") }
    /// 9:00から、撮るとひらく
    static var notYetDevelop: String { text("notYet.develop") }
    /// 今日のうちに友だちになると、この1枚が見られる
    static var revealNoFriendsLine: String { text("reveal.noFriends.line") }
    /// 見せたい人を招待する
    static var revealNoFriendsInvite: String { text("reveal.noFriends.invite") }
    /// どの1枚がひらくかは、ひらくまでわからない
    static var revealRandomFirst: String { text("reveal.random.first") }
    /// あと{n}枚は、今日撮るたびにひらく
    static func s54RevealRest(n: String) -> String { text("s54_reveal.rest", ["n": n]) }
    /// きのうの写真は、これでぜんぶ
    static var s54RevealAllDone: String { text("s54_reveal.allDone") }
    /// 写真。あしたの9:00から、撮るとひらく
    static var s54LandingPhotoA11y: String { text("s54_landing.photo.a11y") }
    /// 動画。あしたの9:00から、撮るとひらく
    static var s54LandingVideoA11y: String { text("s54_landing.video.a11y") }
    /// 撮った写真は、ここに入ります
    static var s54DevelopingEmpty: String { text("s54_developing.empty") }
    /// {time}に撮った写真。あしたの9:00から、撮るとひらく
    static func s54DevelopingA11y(time: String) -> String { text("s54_developing.a11y", ["time": time]) }
    /// あしたの9:00
    static var s54DevelopingEnd: String { text("s54_developing.end") }
    /// 今日の写真は、あしたの9:00から撮るとひらく
    static var s54WidgetToday: String { text("s54_widget.today") }
    /// きのうは9:00から、撮るとひらく
    static var s54LiveYesterday: String { text("s54_live.yesterday") }
    /// きのうの写真
    static var s54WidgetYesterdayLine: String { text("s54_widget.yesterdayLine") }
    /// 友だちがのせた、きのうの写真
    static var s54WidgetYesterdayDesc: String { text("s54_widget.yesterdayDesc") }
    /// {name}の「きのう」が届いています。友だちになると、{name}がのせた写真が見られます。
    static func s54ShareFriend(name: String) -> String { text("s54_share.friend", ["name": name]) }
    /// 撮った1枚を、つぎの日に見せあおう
    static var s54ShareStory: String { text("s54_share.story") }
    /// きのうの写真は、9:00から撮るとひらく
    static var s54LiveYesterdayA11y: String { text("s54_live.yesterday.a11y") }
    /// {day}に撮った
    static func s54TeaserShotDay(day: String) -> String { text("s54_teaser.shotDay", ["day": day]) }
    /// ひらくのは
    static var s54TeaserOpens: String { text("s54_teaser.opens") }
    /// かたち
    static var s54TeaserKind: String { text("s54_teaser.kind") }
    /// Hide
    static var s54TeaserSealed: String { text("s54_teaser.sealed") }
    /// Guess
    static var s54TeaserGuess: String { text("s54_teaser.guess") }
    /// あしたの9:00から、答え合わせ
    static var s54TeaserGuessAnswer: String { text("s54_teaser.guess.answer") }
    /// いまは撮れません。9:00から撮れます
    static var s54ApiLightsOff: String { text("s54_api.lightsOff") }
    /// 9:00をすぎてから、撮るとひらきます
    static var s54ApiTooEarly: String { text("s54_api.tooEarly") }
    /// {year}年{month}月から
    static func s54ProfileSince(year: String, month: String) -> String { text("s54_profile.since", ["year": year, "month": month]) }
    /// 編集
    static var s54ProfileEdit: String { text("s54_profile.edit") }
    /// 送る
    static var s54ProfileShare: String { text("s54_profile.share") }
    /// 読む
    static var s54ProfileScan: String { text("s54_profile.scan") }
    /// 送る
    static var s54ActionShare: String { text("s54_action.share") }
    /// 保存
    static var s54ActionSave: String { text("s54_action.save") }
    /// コピー
    static var s54ActionCopy: String { text("s54_action.copy") }
    /// コピーしました
    static var s54ActionCopied: String { text("s54_action.copied") }
    /// KEYをコピー
    static var s54ActionCopyKey: String { text("s54_action.copyKey") }
    /// {friend}のHomeに出ています
    static func s54YesterdayPosted(friend: String) -> String { text("s54_yesterday.posted", ["friend": friend]) }
    /// 自分だけ。{friend}には見えません
    static func s54YesterdayPrivate(friend: String) -> String { text("s54_yesterday.private", ["friend": friend]) }
    /// 9:00から、⏎今日の3枚が撮れる
    static var nightLeadZero: String { text("night.lead.zero") }
    /// 9:00まで、{left}。{lead}
    static func nightA11y(left: String, lead: String) -> String { text("night.a11y", ["left": left, "lead": lead]) }
    /// きのうの{count}枚が待ってる
    static func morningLead(count: String) -> String { text("morning.lead", ["count": count]) }
    /// 今日1枚撮るたびに、きのうの1枚がひらく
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
    /// 今日撮った写真を見る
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
    /// {name}の写真は、のせた時から見られる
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
    /// Lattagは、撮った1枚が次の日の9:00からひらく写真のSNSです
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
    /// アイコンの写真をえらぶ
    static var onboardingNameIconPick: String { text("onboarding.name.iconPick") }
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
    /// 写真
    static var captureModePhoto: String { text("capture.mode.photo") }
    /// 動画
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
    /// 今日の1枚は、あしたの9:00から、撮るとひらく。
    static var zeroSub: String { text("zero.sub") }
    /// この1枚は、あしたの9:00から、撮るとひらく。
    static var zeroSubShot: String { text("zero.sub.shot") }
    /// 1枚撮ると、きのうの1枚がひらく。
    static var zeroSubYesterday: String { text("zero.sub.yesterday") }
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
    /// 9:00から見られる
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
    /// {names}が撮った
    static func s51FriendsTook(names: String) -> String { text("s51_friends_took", ["names": names]) }
    /// 通報する
    static var s51DmReport: String { text("s51_dm_report") }
    /// ブロックする
    static var s51DmBlock: String { text("s51_dm_block") }
    /// {name}をブロックしますか
    static func s51DmBlockTitle(name: String) -> String { text("s51_dm_block_title", ["name": name]) }
    /// ブロックできませんでした
    static var s51DmBlockFailed: String { text("s51_dm_block_failed") }
    /// 送れませんでした。書いた文はのこっています
    static var s51DmSendFailed: String { text("s51_dm_send_failed") }
    /// そのほか
    static var s51DmMenuA11y: String { text("s51_dm_menu_a11y") }
    /// 送る
    static var s51DmSendA11y: String { text("s51_dm_send_a11y") }
    /// やめる
    static var s51DmCancel: String { text("s51_dm_cancel") }
    /// 9:00と、申請
    static var s51SettingsNotifSub: String { text("s51_settings_notif_sub") }
    /// きのう
    static var s51YesterdaySub: String { text("s51_yesterday_sub") }
    /// メッセージ
    static var s61ChatPlaceholder: String { text("s61_chat.placeholder") }
    /// 最初のひとことを送ろう
    static var s61ChatEmpty: String { text("s61_chat.empty") }
    /// オフラインです。つながってから送ってください
    static var s61ChatOffline: String { text("s61_chat.offline") }
    /// 送信中
    static var s61ChatSending: String { text("s61_chat.sending") }
    /// 送れませんでした。タップでもう一度
    static var s61ChatFailed: String { text("s61_chat.failed") }
    /// 既読
    static var s61ChatRead: String { text("s61_chat.read") }
    /// {names}が読みました
    static func s61ChatReadA11y(names: String) -> String { text("s61_chat.read.a11y", ["names": names]) }
    /// 写真をえらぶ
    static var s61ChatPlusA11y: String { text("s61_chat.plus.a11y") }
    /// ステッカー
    static var s61ChatStickerA11y: String { text("s61_chat.sticker.a11y") }
    /// リアクション{n}
    static func s61ChatReactionsA11y(n: String) -> String { text("s61_chat.reactions.a11y", ["n": n]) }
    /// 送信を取り消す
    static var s61ChatUnsend: String { text("s61_chat.unsend") }
    /// 写真
    static var s61ChatPhoto: String { text("s61_chat.photo") }
    /// 写真を読みこんでいます
    static var s61ChatPhotoLoadingA11y: String { text("s61_chat.photo.loading.a11y") }
    /// {n}日目
    static func s61ChatDayA11y(n: String) -> String { text("s61_chat.day.a11y", ["n": n]) }
    /// この写真に返信
    static var s61ChatReply: String { text("s61_chat.reply") }
    /// 返信をやめる
    static var s61ChatReplyCancel: String { text("s61_chat.reply.cancel") }
    /// これに返信
    static var s61ChatReplyButton: String { text("s61_chat.reply.button") }
    /// メニュー
    static var s61ChatMenuA11y: String { text("s61_chat.menu.a11y") }
    /// ハート
    static var s61StickerHeart: String { text("s61_sticker.heart") }
    /// 星
    static var s61StickerStar: String { text("s61_sticker.star") }
    /// キラキラ
    static var s61StickerSpark: String { text("s61_sticker.spark") }
    /// 花
    static var s61StickerFlower: String { text("s61_sticker.flower") }
    /// #
    static var s61StickerHash: String { text("s61_sticker.hash") }
    /// ふたり・7日で消えます
    static var s61DmSub: String { text("s61_dm.sub") }
    /// 取り消せませんでした。電波のよい所でもう一度
    static var s61ChatUnsendFailed: String { text("s61_chat.unsend.failed") }
    /// リアクションを送れませんでした。電波のよい所でもう一度
    static var s61ChatReactionFailed: String { text("s61_chat.reaction.failed") }
    /// いまはリアクションできません。少しあとでもう一度
    static var s61ChatReactionUnavailable: String { text("s61_chat.reaction.unavailable") }
    /// この写真は見られません
    static var s61ChatPhotoGone: String { text("s61_chat.photo.gone") }
    /// あと3枚撮れる
    static var s55FilmBarZero: String { text("s55_film.bar.zero") }
    /// まだひらいていない
    static var s55PendingTitle: String { text("s55_pending.title") }
    /// {name}。まだひらいていない
    static func s55PendingA11y(name: String) -> String { text("s55_pending.a11y", ["name": name]) }
    /// など
    static var s55FeedCaptionMore: String { text("s55_feedCaption.more") }
    /// 撮ると1枚ひらく
    static var s55CardShootShort: String { text("s55_card.shootShort") }
    /// たった今
    static var s57AgoNow: String { text("s57_ago.now") }
    /// {n}分前
    static func s57AgoM(n: String) -> String { text("s57_ago.m", ["n": n]) }
    /// {n}時間前
    static func s57AgoH(n: String) -> String { text("s57_ago.h", ["n": n]) }
    /// {n}日前
    static func s57AgoD(n: String) -> String { text("s57_ago.d", ["n": n]) }
    /// あなたのID
    static var s57FriendsMyID: String { text("s57_friends.myID") }
    /// IDを決める
    static var s57FriendsSetID: String { text("s57_friends.setID") }
    /// IDをコピー
    static var s57FriendsCopyID: String { text("s57_friends.copyID") }
    /// IDを変える
    static var s57FriendsEditID: String { text("s57_friends.editID") }
    /// 自分のQRを見せる
    static var s57FriendsMyQRA11y: String { text("s57_friends.myQR.a11y") }
    /// リンクを送る
    static var s57FriendsSendLink: String { text("s57_friends.sendLink") }
    /// リンクを送ると、すぐ友だちになれます
    static var s57FriendsEmpty: String { text("s57_friends.empty") }
    /// まだだれも撮っていません
    static var s57FriendsNoneToday: String { text("s57_friends.noneToday") }
    /// 今日撮った
    static var s57FriendsTook: String { text("s57_friends.took") }
    /// まだ撮っていない
    static var s57FriendsNotYet: String { text("s57_friends.notYet") }
    /// @{id}ではじまるID
    static func s57FriendsPrefix(id: String) -> String { text("s57_friends.prefix", ["id": id]) }
    /// プロフィールを見る
    static var s57FriendsMenuProfile: String { text("s57_friends.menu.profile") }
    /// Tripに誘う
    static var s57FriendsMenuTrip: String { text("s57_friends.menu.trip") }
    /// 押すとプロフィール、長押しで早見
    static var s57FriendsRowHint: String { text("s57_friends.row.hint") }
    /// 今日
    static var s57CardToday: String { text("s57_card.today") }
    /// 今日{n}枚
    static func s57CardCount(n: String) -> String { text("s57_card.count", ["n": n]) }
    /// 申請とTripの招待がすぐ届きます
    static var s57InboxBand: String { text("s57_inbox.band") }
    /// 通知がオフです。申請とTripの招待は知らせません
    static var s57InboxBandOff: String { text("s57_inbox.bandOff") }
    /// Tripの招待
    static var s57InboxTrips: String { text("s57_inbox.trips") }
    /// 参加しました
    static var s57InboxJoined: String { text("s57_inbox.joined") }
    /// 友だちになると見られる
    static var s57ProfileSealed: String { text("s57_profile.sealed") }
    /// 友だちになると
    static var s57ProfileSealedTop: String { text("s57_profile.sealedTop") }
    /// 見られる
    static var s57ProfileSealedBottom: String { text("s57_profile.sealedBottom") }
    /// 撮った
    static var s57StatShots: String { text("s57_stat.shots") }
    /// のこした
    static var s57StatKept: String { text("s57_stat.kept") }
    /// 待った
    static var s57StatWaited: String { text("s57_stat.waited") }
    /// 毎日の写真を、おたがいに見せあえる
    static var s57PublicRequestNote: String { text("s57_public.requestNote") }
    /// 公開の写真だけ見られる
    static var s57PublicFollowNote: String { text("s57_public.followNote") }
    /// 見つかりませんでした
    static var s57LinkMissing: String { text("s57_link.missing") }
    /// リンクをもう一度送ってもらってください
    static var s57LinkMissingSub: String { text("s57_link.missingSub") }
    /// 自分のQRを見る
    static var s57LinkShowMine: String { text("s57_link.showMine") }
    /// きのうの1枚を、ひらく準備をしています
    static var s56WaitLine: String { text("s56_wait.line") }
    /// きのうの1枚を、ひらく準備をしています。少し待ってください
    static var s56WaitA11y: String { text("s56_wait.a11y") }
    /// ほかの操作
    static var s56More: String { text("s56_more") }
    /// この写真を消す
    static var s56RevealDelete: String { text("s56_reveal.delete") }
    /// 24:00をすぎると、のせなかった写真は自分だけに。⏎ひらかなかった写真は消えます
    static var s56RevealPostRule: String { text("s56_reveal.postRule") }
    /// 写真は、あなたにもまだ見えない
    static var s56TeaserSealedNote: String { text("s56_teaser.sealedNote") }
    /// 見た人に、なにを撮ったか当ててもらう
    static var s56TeaserGuessNote: String { text("s56_teaser.guessNote") }
    /// 押すとリンクをコピー。ストーリーの「リンク」スタンプに貼る
    static var s56TeaserStickerNote: String { text("s56_teaser.stickerNote") }
    /// 設定
    static var s59SettingsTitle: String { text("s59_settings.title") }
    /// オフで全部止まる
    static var s59SettingsHapticsSub: String { text("s59_settings.hapticsSub") }
    /// ウィジェット
    static var s59SettingsWidget: String { text("s59_settings.widget") }
    /// ホーム画面に置く
    static var s59SettingsWidgetSub: String { text("s59_settings.widgetSub") }
    /// プロフィールを編集
    static var s59SettingsMeHint: String { text("s59_settings.meHint") }
    /// IDはまだありません
    static var s59SettingsNoHandle: String { text("s59_settings.noHandle") }
    /// ログアウトしますか?
    static var s59SettingsLogoutTitle: String { text("s59_settings.logoutTitle") }
    /// またサインインすれば、同じアカウントにもどれます
    static var s59SettingsLogoutBody: String { text("s59_settings.logoutBody") }
    /// 通知
    static var s59NotifTitle: String { text("s59_notif.title") }
    /// 通知がオフです
    static var s59NotifOffTitle: String { text("s59_notif.offTitle") }
    /// 9:00と、友だちの申請を知らせます
    static var s59NotifOffBody: String { text("s59_notif.offBody") }
    /// 通知はオンです
    static var s59NotifOnTitle: String { text("s59_notif.onTitle") }
    /// このiPhoneに届きます
    static var s59NotifOnBody: String { text("s59_notif.onBody") }
    /// iPhoneの設定で止まっています
    static var s59NotifBlockedBody: String { text("s59_notif.blockedBody") }
    /// オンにする
    static var s59NotifTurnOn: String { text("s59_notif.turnOn") }
    /// テスト通知を送る
    static var s59NotifTest: String { text("s59_notif.test") }
    /// 設定アプリをひらく
    static var s59NotifOpenSettings: String { text("s59_notif.openSettings") }
    /// 届かない時は、iPhoneの設定›通知›Lattagと、集中モードを確かめてください
    static var s59NotifFootnote: String { text("s59_notif.footnote") }
    /// 先に通知をオンにしてください
    static var s59NotifNeedPermission: String { text("s59_notif.needPermission") }
    /// 保存できませんでした。つながったら送ります
    static var s59NotifSaveFailed: String { text("s59_notif.saveFailed") }
    /// レンズ
    static var s59WidgetLens: String { text("s59_widget.lens") }
    /// 押すとすぐ撮れる
    static var s59WidgetLensDesc: String { text("s59_widget.lensDesc") }
    /// 9:00まで
    static var s59WidgetUntil9: String { text("s59_widget.until9") }
    /// 9:00までの時間が見られる
    static var s59WidgetUntil9Desc: String { text("s59_widget.until9Desc") }
    /// 友だちの1枚
    static var s59WidgetFriend: String { text("s59_widget.friend") }
    /// きのうの友だちの写真が1枚ずつ見られる
    static var s59WidgetFriendDesc: String { text("s59_widget.friendDesc") }
    /// 友だち
    static var s59WidgetFriends: String { text("s59_widget.friends") }
    /// 今日撮った友だちが見られる
    static var s59WidgetFriendsDesc: String { text("s59_widget.friendsDesc") }
    /// Tripでみんなが撮った枚数が見られる
    static var s59WidgetTripDesc: String { text("s59_widget.tripDesc") }
    /// ボード
    static var s59WidgetBoard: String { text("s59_widget.board") }
    /// きのうの友だちと今日が見られる
    static var s59WidgetBoardDesc: String { text("s59_widget.boardDesc") }
    /// のこりの枚数
    static var s59WidgetCount: String { text("s59_widget.count") }
    /// 今日あと何枚撮れるかが見られる
    static var s59WidgetCountDesc: String { text("s59_widget.countDesc") }
    /// 24:00まで
    static var s59WidgetRect: String { text("s59_widget.rect") }
    /// 24:00までの時間と、きのうの写真が見られる
    static var s59WidgetRectDesc: String { text("s59_widget.rectDesc") }
    /// 時計の上の1行
    static var s59WidgetInline: String { text("s59_widget.inline") }
    /// のこりの枚数と24:00までの時間が見られる
    static var s59WidgetInlineDesc: String { text("s59_widget.inlineDesc") }
    /// ウィジェット、置きますか?
    static var s59WidgetGuideTitle: String { text("s59_widget.guideTitle") }
    /// 1つえらぶと、アプリを開かずに見られます
    static var s59WidgetGuideSub: String { text("s59_widget.guideSub") }
    /// ホームで置く
    static var s59WidgetPlace: String { text("s59_widget.place") }
    /// あとで・設定からできます
    static var s59WidgetLater: String { text("s59_widget.later") }
    /// ウィジェットを置けました
    static var s59WidgetPlaced: String { text("s59_widget.placed") }
    /// あとで、設定›ウィジェットからできます
    static var s59WidgetNotYet: String { text("s59_widget.notYet") }
    /// 旅行・合宿・イベント。1日23枚を、みんなで。
    static var s59WidgetTripEmpty: String { text("s59_widget.tripEmpty") }
    /// / {total}枚・みんなで
    static func s59WidgetTripCount(total: String) -> String { text("s59_widget.tripCount", ["total": total]) }
    /// 撮影中
    static var s59LiveBadgeFilm: String { text("s59_live.badgeFilm") }
    /// のこり10分
    static var s59LiveBadgeLastCall: String { text("s59_live.badgeLastCall") }
    /// もうすぐ9:00
    static var s59LiveBadgeOpening: String { text("s59_live.badgeOpening") }
    /// ひらいた
    static var s59LiveBadgeOpen: String { text("s59_live.badgeOpen") }
    /// ひらいた・見る
    static var s59LiveOpened: String { text("s59_live.opened") }
    /// ストーリーにのせる
    static var s59ShareTitle: String { text("s59_share.title") }
    /// 見ないで待った
    static var s59ShareWaited: String { text("s59_share.waited") }
    /// 見ないで待った1枚
    static var s59ShareWaitedOne: String { text("s59_share.waitedOne") }
    /// 写真に保存しました
    static var s59ShareSaved: String { text("s59_share.saved") }
    /// 保存できませんでした
    static var s59ShareSaveFailed: String { text("s59_share.saveFailed") }
    /// 写真への保存がオフです
    static var s59ShareSaveDenied: String { text("s59_share.saveDenied") }
    /// 設定をひらく
    static var s59ShareOpenSettings: String { text("s59_share.openSettings") }
    /// この写真はカードにできません
    static var s59ShareNoPhoto: String { text("s59_share.noPhoto") }
    /// 答え合わせ
    static var s59ShareAnswer: String { text("s59_share.answer") }
    /// チェキを写真に保存しました
    static var s59QrSaved: String { text("s59_qr.saved") }
    /// メッセージ
    static var s59QrMessage: String { text("s59_qr.message") }
    /// その他
    static var s59QrMore: String { text("s59_qr.more") }
    /// アイコン
    static var s59IconTitle: String { text("s59_icon.title") }
    /// 写真を撮る
    static var s59IconCamera: String { text("s59_icon.camera") }
    /// ライブラリ
    static var s59IconLibrary: String { text("s59_icon.library") }
    /// 写真を消す
    static var s59IconRemove: String { text("s59_icon.remove") }
    /// 最近の写真
    static var s59IconRecent: String { text("s59_icon.recent") }
    /// ピンチで大きさを変えられます
    static var s59IconPinch: String { text("s59_icon.pinch") }
    /// これにする
    static var s59IconSave: String { text("s59_icon.save") }
    /// まるの中に顔をあわせて
    static var s59IconCamGuide: String { text("s59_iconCam.guide") }
    /// タップで撮る
    static var s59IconCamHint: String { text("s59_iconCam.hint") }
    /// 撮りなおす
    static var s59IconCamRetake: String { text("s59_iconCam.retake") }
    /// この写真にする
    static var s59IconCamUse: String { text("s59_iconCam.use") }
    /// {total}段のうち{n}段目
    static func s59OnbProgress(total: String, n: String) -> String { text("s59_onb.progress", ["total": total, "n": n]) }
    /// 3つえらぶ
    static var s59OnbTagPick: String { text("s59_onb.tagPick") }
    /// {need}つのうち{n}つえらんだ
    static func s59OnbTagCount(need: String, n: String) -> String { text("s59_onb.tagCount", ["need": need, "n": n]) }
    /// じぶんを、タグで。
    static var s59OnbTagHeading: String { text("s59_onb.tagHeading") }
    /// 友だちをよぶ
    static var s59OnbFrHeading: String { text("s59_onb.frHeading") }
    /// 連絡先から招待
    static var s59OnbContacts: String { text("s59_onb.contacts") }
    /// リンクを送る
    static var s59OnbLink: String { text("s59_onb.link") }
    /// 9:00に、しらせる。
    static var s59OnbNtHeading: String { text("s59_onb.ntHeading") }
    /// 9:00のロック画面の見本。{body}
    static func s59OnbLockSample(body: String) -> String { text("s59_onb.lockSample", ["body": body]) }
    /// きのう・1/{n}
    static func s60UnlockCount(n: String) -> String { text("s60_unlock.count", ["n": n]) }
    /// 指で左右にふると、色が出る
    static var s60UnlockShake: String { text("s60_unlock.shake") }
    /// そのまま、ふって
    static var s60UnlockKeepShaking: String { text("s60_unlock.keepShaking") }
    /// のせる
    static var s60UnlockPost: String { text("s60_unlock.post") }
    /// 自分だけ
    static var s60UnlockKeep: String { text("s60_unlock.keep") }
    /// 自分だけにしました⏎友だちには見えません
    static var s60UnlockKeptToast: String { text("s60_unlock.keptToast") }
    /// 招待
    static var s60JoinInvitation: String { text("s60_join.invitation") }
    /// カメラ
    static var s63CameraTabCamera: String { text("s63_camera.tabCamera") }
    /// アルバム
    static var s63CameraTabAlbum: String { text("s63_camera.tabAlbum") }
    /// アルバム。新しく{n}件
    static func s63CameraTabAlbumA11y(n: String) -> String { text("s63_camera.tabAlbumA11y", ["n": n]) }
    /// {code} {name}・{day}日目
    static func s63CameraLabel(code: String, name: String, day: String) -> String { text("s63_camera.label", ["code": code, "name": name, "day": day]) }
    /// {name}のアルバムをひらく。{day}日目
    static func s63CameraLabelA11y(name: String, day: String) -> String { text("s63_camera.labelA11y", ["name": name, "day": day]) }
    /// 撮る。あと{n}枚
    static func s63CameraShutterA11y(n: String) -> String { text("s63_camera.shutterA11y", ["n": n]) }
    /// きょうの写真。あと{n}枚。アルバムをひらく
    static func s63CameraStackA11y(n: String) -> String { text("s63_camera.stackA11y", ["n": n]) }
    /// フラッシュ、オート
    static var s63CameraFlashAuto: String { text("s63_camera.flashAuto") }
    /// フラッシュ、オフ
    static var s63CameraFlashOff: String { text("s63_camera.flashOff") }
    /// セルフタイマー、なし
    static var s63CameraTimerOff: String { text("s63_camera.timerOff") }
    /// セルフタイマー、{n}秒
    static func s63CameraTimerOn(n: String) -> String { text("s63_camera.timerOn", ["n": n]) }
    /// カメラを切りかえる
    static var s63CameraFlip: String { text("s63_camera.flip") }
    /// 9:00から撮れる
    static var s63CameraNight: String { text("s63_camera.night") }
    /// きょうの{n}枚は、撮りきりました。あしたの9:00から、また撮れる
    static func s63CameraFull(n: String) -> String { text("s63_camera.full", ["n": n]) }
    /// 撮れませんでした。もう一度どうぞ
    static var s63CameraFailed: String { text("s63_camera.failed") }
    /// タイマーを止めました
    static var s63CameraTimerCancel: String { text("s63_camera.timerCancel") }
    /// 知り合いかも
    static var s73SuggestTitle: String { text("s73_suggest.title") }
    /// 知り合いかも・共通の友だちがいる人
    static var s73SuggestHeader: String { text("s73_suggest.header") }
    /// {names}ほか
    static func s73SuggestMore(names: String) -> String { text("s73_suggest.more", ["names": names]) }
    /// {name}を知り合いかもから外す
    static func s73SuggestDismissA11y(name: String) -> String { text("s73_suggest.dismissA11y", ["name": name]) }
    /// 知り合いかも。{names}。Friendsで見る
    static func s73SuggestHomeA11y(names: String) -> String { text("s73_suggest.homeA11y", ["names": names]) }
}
