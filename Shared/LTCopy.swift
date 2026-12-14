// 自動で 作る ファイル(手で 直さない)。もと:lattag-server/src/copy.ja.json → python3 -I scripts/gen_copy.py
// アプリと サーバー(push.ts)は 同じ 表を 使う(F-Z-05)。LaterTests/Stage03bCopyTests が 表と 同じかを 見る。
import Foundation

nonisolated enum LTCopy {      // 段階54:どこからでも 呼べる(表は 変わらない 値)
    /// 表(キー → 文)。{name} などは 差しこむ 所
    static let table: [String: String] = [
        "word.friend": "友達",
        "action.request": "追加",
        "action.requested": "リクエスト済み",
        "action.approve": "追加",
        "action.decline": "断る",
        "friend.became": "{name}と友達になりました",
        "friend.requests": "友達リクエスト",
        "friend.requests.empty": "今、友達リクエストはありません",
        "friend.request.received": "友達リクエストが届いています",
        "friend.request.sub": "リクエスト・{ago}",
        "friend.request.decline.a11y": "{name}のリクエストを断る",
        "friend.request.cancel.title": "リクエストを取り消しますか",
        "friend.request.cancel.button": "取り消す",
        "friend.search.notFound": "このIDの人はいません。招待リンクを送りましょう",
        "friend.search.placeholder": "名前か@IDで探す",
        "friend.search.note": "名前で出ない人も、@IDを全部入れると出ます",
        "friend.search.noMatch": "見つかりませんでした。招待リンクを送りましょう",
        "friend.search.tooShort": "英数字は2字から探せます",
        "search.findByName": "名前で見つかる",
        "search.findByNameSub": "オフでも、@IDを全部入れると見つかります",
        "friend.dm.started": "友達になりました・メッセージは7日で消えます",
        "friend.dm.started.short": "友達になりました・7日で消えます",
        "push.title": "Lattag",
        "push.request": "{name}から友達リクエストが届きました",
        "push.inviteAccepted": "{name}がLattagに来ました。友達になりました",
        "push.dm": "{name}からメッセージ",
        "push.dmPhoto": "写真",
        "push.follow": "{name}にフォローされました",
        "push.tripInvite": "{name}からTripに招待されました",
        "s52_push.nightDigest": "夜の間に届いたお知らせがあります",
        "nav.home": "ホームへ",
        "trip.room.opensAt": "9:00に開く",
        "trip.new.noFriends": "友達がいなくても、作れます。QRやリンクで招待するのは、発券の後です。",
        "trip.new.invitesFailed": "友達に招待を送れませんでした。リンクで追加してください",
        "trip.ended.title": "このTripは、\n終わりました。",
        "trip.empty.title": "旅行の写真を、みんなで撮る",
        "trip.empty.line": "1日{n}枚、みんなで撮って朝9:00に開く。",
        "trip.empty.create": "Tripを作る",
        "trip.empty.join": "QRかリンクで参加",
        "trip.empty.joinQR": "QRを読む",
        "trip.empty.joinQRA11y": "QRを読んでTripに参加",
        "trip.empty.joinLink": "リンク・KEY",
        "trip.empty.joinLinkA11y": "リンクかKEYでTripに参加",
        "trip.empty.heading.lead": "Go",
        "trip.empty.heading.em": "somewhere.",
        "trip.empty.tap": "タップして発券",
        "trip.empty.perDay": "1日の枚数",
        "trip.empty.opens": "開く",
        "trip.left.toast": "『{name}』から抜けました",
        "trip.ended.toast": "『{name}』を終わりました",
        "trip.leave.failed": "『{name}』から抜けられませんでした。もう一度試してください",
        "trip.end.failed": "『{name}』を終われませんでした。もう一度試してください",
        "trip.chat.notify.row": "このTripのチャットの通知",
        "trip.boarding.title": "友達を載せよう",
        "trip.boarding.linkNote": "アプリがない人も、リンクでパスが見えてそのまま入れます",
        "s58_hub.upcoming": "これから",
        "s58_hub.ended": "終わったTrip",
        "s58_hub.recapReady": "Recapができています",
        "s58_hub.opened": "{day}日目に開いた{n}枚",
        "s58_hub.notYet": "まだ開いた写真はありません",
        "s58_pass.startsIn": "あと{n}日",
        "s58_pass.dayOf": "{day}日目 / {total}日間",
        "s58_pass.day": "{day}日目",
        "s58_pass.from": "出発",
        "s58_pass.to": "帰り",
        "s58_pass.today": "今日",
        "s58_pass.qrA11y": "{name}のQRを開く",
        "s58_pass.until": "みんなの写真が開くまで",
        "s58_pass.tomorrow": "明日の",
        "s58_pass.departIn": "出発まで",
        "s58_pass.startDay": "始まる日",
        "s58_pass.film": "旅のフィルム",
        "s58_pass.allOpened": "全部開いた",
        "s58_empty.chipA11y": "{place}で新しいTripを作る",
        "s58_room.menu.settings": "設定",
        "s58_room.menu.invite": "メンバーを追加",
        "s58_room.menu.recap": "Recapを見る",
        "s58_room.menu.leave": "Tripを抜ける",
        "s58_room.menu.a11y": "メニュー",
        "s58_room.chat.title": "トーク",
        "s58_room.chat.empty": "最初の一言を送る",
        "s58_room.chat.a11y": "トークを開く",
        "s58_room.chat.unread": "未読{n}件",
        "s58_room.pileEmpty": "まだ",
        "s58_settings.title": "Tripの設定",
        "s58_settings.cover": "表紙",
        "s58_settings.name": "名前",
        "s58_settings.when": "日にち",
        "s58_settings.color": "色",
        "s58_settings.members": "メンバー",
        "s58_settings.notice": "通知",
        "s58_settings.pickPhoto": "写真を選ぶ",
        "s58_settings.namePlaceholder": "Tripの名前",
        "s58_settings.addDates": "日にちを入れる",
        "s58_settings.start": "始まり",
        "s58_settings.end": "終わり",
        "s58_settings.invite": "招待",
        "s58_settings.leave": "Tripを抜ける",
        "s58_settings.leaveSub": "あなただけ",
        "s58_settings.endTrip": "Tripを終わる",
        "s58_settings.endSub": "みんな",
        "s58_settings.saved": "Tripを更新しました",
        "s58_settings.failed": "つながっていません。あとでもう一度",
        "s58_gate.skip": "スキップ",
        "s58_gate.passenger": "乗る人",
        "s58_gate.seat": "席",
        "s58_gate.opens": "開く",
        "s58_gate.front": "前",
        "notif.lastCall.title": "ラストコール",
        "notif.lastCall.body": "あと10分。今日の1枚を撮ろう",
        "notif.lastCall.bodyYesterday": "あと10分。撮ると、昨日の1枚が開く",
        "notif.setting.morning.title": "朝9:00",
        "notif.setting.morning.sub": "昨日撮った日だけ",
        "notif.setting.lastCall.sub": "23:50・今日まだ撮っていない日だけ",
        "notif.ask.friend.line": "相手も追加したら知らせます",
        "notif.ask.friend.sub": "友達リクエスト・Tripの招待",
        "notif.ask.trip.line": "みんなが撮ったら知らせます",
        "notif.ask.trip.sub": "Tripのチャット・9:00に開いた",
        "notif.ask.invite.line": "招待した人が来たら知らせます",
        "notif.ask.invite.sub": "来た時と、友達リクエスト",
        "invite.sent.toast": "送りました。来たら知らせます",
        "notif.denied.hint": "設定からいつでもオンにできます",
        "onboarding.finish.firstShot": "今日の1枚は、明日の9:00から、撮ると開く",
        "invite.page.storeHint": "入れたら、このリンクをもう一度押してね。貼り付けでも開きます",
        "invite.paste.title": "招待されて、来ましたか?",
        "onboarding.notify.sub": "朝の9:00と夜のラストコール、友達とTripのこと",
        "film.sub.night": "9:00から撮れる",
        "film.sub.zero": "24:00まで、あと3枚撮れる",
        "film.sub.waiting": "撮ると開く・24:00まで",
        "film.lead.zero": "今日撮れるのは、あと",
        "film.lead.shot": "9:00まで",
        "film.lead.night": "9:00まで",
        "film.empty.shoot": "撮る",
        "tag.shoot": "撮る",
        "tag.shoot.a11y": "撮る",
        "tag.shoot.bare": "付けずに撮る",
        "tag.shoot.bare.a11y": "タグを付けずに撮る",
        "tag.popular": "今人気",
        "s64_tag.same": "さっきと同じ",
        "s64_tag.music.a11y": "曲を付ける",
        "s64_tag.music.on": "曲。{title}",
        "s64_tag.place.a11y": "場所を付ける",
        "s64_tag.place.on": "場所。{place}",
        "s64_place.allow": "位置情報を使う",
        "s64_place.settings": "設定で位置情報をオンにする",
        "s64_place.retry": "もう一度探す",
        "film.empty.a11y": "{n}枚目。まだ撮っていない",
        "film.done.title": "今日のフィルム、全部撮った",
        "film.done.after": "明日の9:00から、1枚撮るたびに1枚開く",
        "empty.pinned.line": "投稿した写真から、3枚まで",
        "empty.pinned.friend": "まだ、ピンした写真はありません",
        "empty.slot.a11y": "{n}枚目。空いています",
        "time.left": "あと{time}",
        "film.sub.shot": "明日の9:00から、撮ると開く",
        "film.sub.shot.short": "明日撮ると開く",
        "s54_rule.open": "明日の9:00から、1枚撮るたびに1枚開く",
        "s54_rule.short": "撮ると開く",
        "s54_rule.friend": "友達の写真は、投稿した時から見られる",
        "s54_time.hm": "{h}時間{m}分",
        "s54_time.h": "{h}時間",
        "s54_unit.h": "h",
        "s54_unit.m": "m",
        "s54_shotAt": "{time}に撮った",
        "s54_noPlace": "場所なし",
        "s54_sep": "・",
        "film.pending.later.short": "あとで送ります",
        "night.lead.shot": "9:00から、\n1枚撮るたびに1枚開く",
        "film.sub.waitingCount": "昨日の{count}枚が待ってる・撮ると開く",
        "notYet.shoot": "1枚撮ると開く",
        "notYet.develop": "9:00から、撮ると開く",
        "reveal.noFriends.line": "今日のうちに友達になると、この1枚が見られる",
        "reveal.noFriends.invite": "見せたい人を招待する",
        "reveal.random.first": "どの1枚が開くかは、開くまで分からない",
        "s54_reveal.rest": "あと{n}枚は、今日撮るたびに開く",
        "s54_reveal.allDone": "昨日の写真は、これで全部",
        "s54_landing.photo.a11y": "写真。明日の9:00から、撮ると開く",
        "s54_landing.video.a11y": "動画。明日の9:00から、撮ると開く",
        "s54_developing.empty": "撮った写真は、ここに入ります",
        "s54_developing.a11y": "{time}に撮った写真。明日の9:00から、撮ると開く",
        "s54_developing.end": "明日の9:00",
        "s54_widget.today": "今日の写真は、明日の9:00から撮ると開く",
        "s54_live.yesterday": "昨日は9:00から、撮ると開く",
        "s54_widget.yesterdayLine": "昨日の写真",
        "s54_widget.yesterdayDesc": "友達が投稿した、昨日の写真",
        "s54_share.friend": "{name}の「昨日」が届いています。友達になると、{name}が投稿した写真が見られます。",
        "s54_share.story": "撮った1枚を、次の日に見せ合おう",
        "s54_live.yesterday.a11y": "昨日の写真は、9:00から撮ると開く",
        "s54_teaser.shotDay": "{day}に撮った",
        "s54_teaser.opens": "開くのは",
        "s54_teaser.kind": "形",
        "s54_teaser.sealed": "Hide",
        "s54_teaser.guess": "Guess",
        "s54_teaser.guess.answer": "明日の9:00から、答え合わせ",
        "s54_api.lightsOff": "今は撮れません。9:00から撮れます",
        "s54_api.tooEarly": "9:00を過ぎてから、撮ると開きます",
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
        "morning.lead": "昨日の{count}枚が待ってる",
        "morning.sub": "今日1枚撮るたびに、昨日の1枚が開く",
        "reveal.postRule": "24:00を過ぎると、投稿しなかった写真は自分だけに、開かなかった写真は消えます",
        "faq.wait.a": "撮った写真は、明日の9:00から、1枚撮るたびに1枚開きます。それまで、誰も見られません。明日の24:00までに開かなかった写真は消え、投稿しなかった写真は自分だけになります。見ないで待った時間も、その写真の一部になります。",
        "camera.denied.used.title": "今日は、ここまで",
        "camera.denied.used.detail": "3枚、撮りました",
        "camera.denied.used.spoken": "今日は、ここまで。明日の9:00から、また3枚撮れる",
        "camera.denied.night.title": "おやすみの時間",
        "camera.denied.night.detail": "9:00から、今日の3枚が撮れる",
        "camera.denied.night.spoken": "おやすみの時間。9:00から、今日の3枚が撮れる",
        "reveal.offline": "電波が戻ったら開きます",
        "toast.sendFailed": "送れませんでした",
        "a11y.progress": "{total}枚中{n}枚",
        "a11y.step": "{total}段のうち{n}段目",
        "a11y.scene": "{total}場面のうち{n}場面目",
        "a11y.page": "{total}ページのうち{n}ページ目",
        "a11y.loading": "読み込み中",
        "a11y.remaining": "あと{time}",
        "a11y.film.hint.develop": "今日撮った写真を見る",
        "a11y.film.hint.sheet": "残り時間と、撮るボタンを開く",
        "a11y.film.hint.night": "残り時間を開く",
        "a11y.photo.locked": "まだ開いていません",
        "handle.hint": "友達が探す時に使う・14日ごとに変えられる",
        "handle.offline": "電波を確かめて、もう一度",
        "notif.undecided": "通知はまだ決めていません",
        "notif.permission.body": "オンにすると、友達リクエストやTripの招待をすぐ受け取れます",
        "action.undo": "元に戻す",
        "action.start": "始める",
        "action.close": "閉じる",
        "action.retry": "もう一度",
        "action.searchByID": "@IDで探す",
        "friend.request.decline.note": "相手には知らされません",
        "friend.request.decline.undo.a11y": "{name}のリクエストを断りました。相手には知らされません",
        "invite.link.join": "友達になる",
        "invite.link.how.direct": "追加すると相手にリクエストが届きます。相手も追加したら友達です",
        "invite.link.how.story": "追加すると、{name}にリクエストが届きます。\n{name}も追加したら友達です",
        "invite.link.requested": "{name}にリクエストを送りました",
        "invite.link.requested.sub": "相手も追加すると友達になります",
        "invite.link.unusable": "このリンクは使えません",
        "invite.link.own": "これはあなたのリンクです",
        "invite.link.limited": "しばらくしてから、もう一度",
        "invite.link.failed": "つながりませんでした",
        "joined.line": "{name}の写真は、投稿した時から見られる",
        "friend.became.short": "友達になりました",
        "invite.page.direct": "{name}からの招待です。アプリで追加して、{name}も追加したら友達です",
        "invite.page.get": "App Storeで入手",
        "invite.page.getSoon": "App Storeで入手(準備中)",
        "invite.page.open": "アプリで開く",
        "invite.page.about": "Lattagは、その日の最初の1枚「First Take」を見ずに撮って、次の日の9:00に友達と一緒に開く写真のSNSです",
        "invite.page.unusable.sub": "もう一度送ってもらうか、アプリで相手の@IDを探してください",
        "invite.page.searchInApp": "アプリで@IDを探す",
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
        "s50_report.notePlaceholder": "詳しく(書かなくてもよい)",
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
        "s50_block.confirmBody": "お互いに、投稿が見えなくなります。設定から元に戻せます",
        "s50_block.done": "{name}をブロックしました",
        "s50_block.failed": "ブロックできませんでした",
        "s50_blocked.title": "ブロックした人",
        "s50_blocked.rowSub": "ここから解除できます",
        "s50_blocked.empty": "ブロックした人はいません",
        "s50_blocked.loadFailed": "読み込めませんでした",
        "s50_blocked.unblock": "解除",
        "s50_blocked.unblockA11y": "{name}のブロックを解除",
        "s50_blocked.confirmTitle": "{name}のブロックを解除しますか",
        "s50_blocked.confirmBody": "友達には自動で戻りません。戻る時は、もう一度追加します",
        "s50_blocked.unblocked": "{name}のブロックを解除しました",
        "s50_blocked.failed": "解除できませんでした",
        "s50_blocked.someone": "誰か",
        "s50_contact.row": "問い合わせ",
        "s50_contact.rowSub": "不具合や気づいたことを送る",
        "s50_contact.title": "問い合わせ",
        "s50_contact.lead": "運営が読みます。一人ずつの返事はできないことがあります",
        "s50_contact.kindHead": "種類",
        "s50_contact.kind.bug": "不具合",
        "s50_contact.kind.account": "アカウント",
        "s50_contact.kind.safety": "安全・通報",
        "s50_contact.kind.other": "その他",
        "s50_contact.placeholder": "できるだけ詳しく書いてください",
        "s50_contact.send": "送る",
        "s50_contact.sent": "送りました。ありがとうございます",
        "s50_contact.failed": "送れませんでした",
        "s50_contact.helpButton": "問い合わせを送る",
        "s50_age.title": "生まれた年",
        "s50_age.lead": "公開にできるのは18歳からです。入れた年は、あとから変えられません",
        "s50_age.yearLabel": "{year}年",
        "s50_age.pick": "選んでください",
        "s50_age.next": "これで公開にする",
        "s50_age.under": "18歳以上と確かめられるまで、公開にできません。生まれた年を間違えた時は、設定の問い合わせから知らせてください",
        "s50_delete.appleNote": "最後に、Appleでもう一度たしかめます",
        "s50_delete.failed": "削除できませんでした。通信を確かめて、もう一度お試しください",
        "s50_delete.appleCancelled": "Appleで確かめられませんでした。もう一度お試しください",
        "s50_delete.revokeFailed": "Appleとの連携を外せませんでした。もう一度長押しすると、連携だけ残して削除します。連携は、iPhoneの設定の「Appleでサインイン」から外せます",
        "s50_delete.failedRetry": "削除が途中で止まりました。もう一度長押しすると、残りを消します",
        "invite.story.sheetNote": "見た人は名前とアイコンを見て追加できます。あなたが追加するまで、写真は見えません",
        "onboarding.invite.from": "{name}からの招待",
        "onboarding.invite.line": "LINEで送る",
        "onboarding.name.iconPick": "アイコンの写真を選ぶ",
        "reconnect.title": "Appleでつなぎ直す",
        "reconnect.lead": "つなぐまで、友達と通知が使えません",
        "reconnect.keep": "これまでの写真と友達は、そのままです",
        "reconnect.later": "あとで",
        "reconnect.error.mismatch": "違うApple IDです。いつものApple IDで選んでください",
        "reconnect.error.failed": "つなげませんでした。あとでもう一度試してください",
        "video.play.a11y": "動画を再生",
        "video.sound.on.a11y": "音を出す",
        "video.sound.off.a11y": "音を消す",
        "video.badge.a11y": "動画・{time}",
        "video.badge.plain.a11y": "動画",
        "capture.mode.photo": "写真",
        "capture.mode.video": "動画",
        "capture.mode.photo.a11y": "写真",
        "capture.mode.video.a11y": "動画",
        "capture.mode.a11y.hint": "左右にスワイプしても切り替わります",
        "capture.hint.photo": "長押しで撮る・撮り直しなし",
        "capture.hint.video": "押している間、録画・10秒まで",
        "capture.hint.recording": "離すと止まる",
        "capture.hint.late": "もうすぐ10秒",
        "capture.hint.done": "今日は、ここまで",
        "capture.shutter.video.a11y": "押している間、録画。10秒まで",
        "capture.shutter.recording.a11y": "録画を止める",
        "zero.heading.lead": "Open it",
        "zero.heading.em": "together.",
        "zero.sub": "今日の1枚は、明日の9:00から、撮ると開く。",
        "zero.sub.shot": "撮った分は、明日の9:00から、撮ると開く。",
        "zero.sub.yesterday": "1枚撮ると、昨日の1枚が開く。",
        "zero.cta": "友達を招待",
        "zero.cta.inbox": "お知らせを見る",
        "zero.hint": "LINEかQRで、簡単につながる",
        "zero.hint.inbox": "追加すると、友達に",
        "invite.sheet.heading": "Bring someone.",
        "zero.envelope.from": "FROM",
        "zero.envelope.to": "TO",
        "zero.envelope.to.empty": "誰に送る？",
        "zero.envelope.to.inbox": "誰か来ています",
        "zero.envelope.tap": "タップして送る",
        "zero.envelope.tap.inbox": "タップして、お知らせを見る",
        "invite.sheet.title": "友達を招待",
        "invite.sheet.sub": "LINE・QR・リンク・ストーリー、どれから来ても友達リクエストが届きます。\nあなたが追加したら友達です。",
        "invite.sheet.line": "LINEで送る",
        "invite.sheet.qr": "QRを見せる",
        "invite.sheet.link": "リンクをコピー",
        "invite.sheet.story": "ストーリーに貼る",
        "invite.sheet.direct": "リクエストが届く",
        "invite.sheet.approve": "追加してから",
        "invite.sheet.copied": "コピーしました",
        "invite.sheet.later": "あとで",
        "public.settings.title": "アカウントの公開",
        "public.settings.subPrivate": "鍵・写真は友達だけ",
        "public.settings.subPublic": "公開・誰でも写真を見られる",
        "public.followers": "フォロワー",
        "public.followers.sub": "あなたをフォローしている人",
        "public.following": "フォロー中",
        "public.following.sub": "あなたがフォローしている人",
        "public.option.private": "鍵",
        "public.option.privateSub": "写真は友達だけ",
        "public.option.public": "公開",
        "public.option.publicSub": "誰でも写真を見られる",
        "public.confirm.toPublic.title": "公開にしますか",
        "public.confirm.toPublic.anyone": "@IDを知っている人なら、誰でも写真を見られます",
        "public.confirm.toPublic.follow": "承認なしでフォローされます",
        "public.confirm.toPublic.place": "場所は出ません",
        "public.confirm.toPublic.back": "鍵に戻すと、フォロワーは全員外れます",
        "public.confirm.toPublic.button": "公開にする",
        "public.confirm.toPrivate.title": "鍵に戻しますか",
        "public.confirm.toPrivate.followers": "フォロワーは全員外れます。相手には知らされません",
        "public.confirm.toPrivate.friends": "友達はそのままです",
        "public.confirm.toPrivate.photos": "公開だった写真も、友達だけに見えます",
        "public.confirm.toPrivate.button": "鍵にする",
        "public.limited": "今日はもう切り替えられません",
        "public.follow": "フォロー",
        "public.requestFriend": "友達に追加",
        "public.unfollow.title": "フォローをやめますか",
        "public.unfollow.button": "フォローをやめる",
        "public.unfollow.note": "相手には知らされません",
        "public.privateAccount": "友達だけに写真を見せています",
        "public.privateAccount.toast": "鍵アカウントです。友達に追加してください",
        "public.recent.note": "公開の写真・7日で消えます",
        "public.recent.locked": "9:00から見られる",
        "public.recent.empty": "公開の写真はまだありません",
        "public.feed.sub": "フォロー中の人の公開の写真",
        "public.chip.friendsOnly": "友達だけ",
        "public.chip.hint": "オンにすると、この1枚は友達だけに見えます",
        "public.list.remove": "外す",
        "public.list.removeTitle": "{name}をフォロワーから外しますか",
        "public.list.removeNote": "相手には知らされません。またフォローされることがあります。止めたい時はブロックしてください",
        "public.list.unfollow": "やめる",
        "public.list.emptyFollowers": "まだフォロワーはいません",
        "public.list.emptyFollowing": "まだ誰もフォローしていません",
        "public.pref.newFollower": "新しいフォロワー",
        "public.pref.newFollowerSub": "誰かにフォローされた時",
        "public.rateLimited": "しばらくしてから、もう一度",
        "s51_friends_took": "{names}が撮った",
        "s51_dm_report": "通報する",
        "s51_dm_block": "ブロックする",
        "s51_dm_block_title": "{name}をブロックしますか",
        "s51_dm_block_failed": "ブロックできませんでした",
        "s51_dm_send_failed": "送れませんでした。書いた文は残っています",
        "s51_dm_menu_a11y": "そのほか",
        "s51_dm_send_a11y": "送る",
        "s51_dm_cancel": "やめる",
        "s51_settings_notif_sub": "9:00と、友達リクエスト",
        "s51_yesterday_sub": "昨日",
        "s61_chat.placeholder": "メッセージ",
        "s61_chat.empty": "最初の一言を送ろう",
        "s61_chat.offline": "オフラインです。つながってから送ってください",
        "s61_chat.sending": "送信中",
        "s61_chat.failed": "送れませんでした。タップでもう一度",
        "s61_chat.read": "既読",
        "s61_chat.read.a11y": "{names}が読みました",
        "s61_chat.plus.a11y": "写真を選ぶ",
        "s61_chat.sticker.a11y": "ステッカー",
        "s61_chat.reactions.a11y": "リアクション{n}",
        "s61_chat.unsend": "送信を取り消す",
        "s61_chat.photo": "写真",
        "s61_chat.photo.loading.a11y": "写真を読み込んでいます",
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
        "dm.hello.title": "{name}に挨拶しよう",
        "dm.hello.chip": "やっほー",
        "dm.hello.send.a11y": "「{message}」を送る",
        "s61_chat.unsend.failed": "取り消せませんでした。電波の良い所でもう一度",
        "s61_chat.reaction.failed": "リアクションを送れませんでした。電波の良い所でもう一度",
        "s61_chat.reaction.unavailable": "今はリアクションできません。少しあとでもう一度",
        "s61_chat.photo.gone": "この写真は見られません",
        "s55_film.bar.zero": "あと3枚撮れる",
        "s55_pending.title": "まだ開いていない",
        "s55_pending.a11y": "{name}。まだ開いていない",
        "s55_feedCaption.more": "など",
        "s55_card.shootShort": "撮ると1枚開く",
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
        "s57_friends.noneToday": "まだ誰も撮っていません",
        "s57_friends.took": "今日撮った",
        "s57_friends.notYet": "まだ撮っていない",
        "s57_friends.menu.profile": "プロフィールを見る",
        "s57_friends.menu.trip": "Tripに誘う",
        "s57_friends.row.hint": "押すとプロフィール、長押しで早見",
        "s57_card.today": "今日",
        "s57_card.count": "今日{n}枚",
        "s57_inbox.band": "友達リクエストとTripの招待がすぐ届きます",
        "s57_inbox.bandOff": "通知がオフです。友達リクエストとTripの招待は知らせません",
        "s57_inbox.trips": "Tripの招待",
        "s57_inbox.joined": "参加しました",
        "s57_profile.sealed": "友達になると見られる",
        "s57_profile.sealedTop": "友達になると",
        "s57_profile.sealedBottom": "見られる",
        "s57_stat.shots": "撮った",
        "s57_stat.waited": "待った",
        "s57_public.requestNote": "毎日の写真を、お互いに見せ合える",
        "s57_public.followNote": "公開の写真だけ見られる",
        "s57_link.missing": "見つかりませんでした",
        "s57_link.missingSub": "リンクをもう一度送ってもらってください",
        "s57_link.showMine": "自分のQRを見る",
        "s56_wait.line": "昨日の1枚を、開く準備をしています",
        "s56_wait.a11y": "昨日の1枚を、開く準備をしています。少し待ってください",
        "s56_more": "他の操作",
        "s56_reveal.delete": "この写真を消す",
        "s56_reveal.postRule": "24:00を過ぎると、投稿しなかった写真は自分だけに。\n開かなかった写真は消えます",
        "s56_teaser.sealedNote": "写真は、あなたにもまだ見えない",
        "s56_teaser.guessNote": "見た人に、何を撮ったか当ててもらう",
        "s56_teaser.stickerNote": "押すとリンクをコピー。ストーリーの「リンク」スタンプに貼る",
        "s59_settings.title": "設定",
        "s59_settings.hapticsSub": "オフで全部止まる",
        "s59_settings.widget": "ウィジェット",
        "s59_settings.widgetSub": "ホーム画面に置く",
        "s59_settings.meHint": "プロフィールを編集",
        "s59_settings.noHandle": "IDはまだありません",
        "s59_settings.logoutTitle": "ログアウトしますか?",
        "s59_settings.logoutBody": "またサインインすれば、同じアカウントに戻れます",
        "s59_notif.title": "通知",
        "s59_notif.offTitle": "通知がオフです",
        "s59_notif.offBody": "9:00と、友達リクエストを知らせます",
        "s59_notif.onTitle": "通知はオンです",
        "s59_notif.onBody": "このiPhoneに届きます",
        "s59_notif.blockedBody": "iPhoneの設定で止まっています",
        "s59_notif.turnOn": "オンにする",
        "s59_notif.test": "テスト通知を送る",
        "s59_notif.openSettings": "設定アプリを開く",
        "s59_notif.footnote": "届かない時は、iPhoneの設定›通知›Lattagと、集中モードを確かめてください",
        "s59_notif.needPermission": "先に通知をオンにしてください",
        "s59_notif.saveFailed": "保存できませんでした。つながったら送ります",
        "s59_widget.lens": "レンズ",
        "s59_widget.lensDesc": "押すとすぐ撮れる",
        "s59_widget.until9": "9:00まで",
        "s59_widget.until9Desc": "9:00までの時間が見られる",
        "s59_widget.friend": "友達の1枚",
        "s59_widget.friendDesc": "昨日の友達の写真が1枚ずつ見られる",
        "s59_widget.friends": "友達",
        "s59_widget.friendsDesc": "今日撮った友達が見られる",
        "s59_widget.tripDesc": "Tripでみんなが撮った枚数が見られる",
        "s59_widget.board": "ボード",
        "s59_widget.boardDesc": "昨日の友達と今日が見られる",
        "s59_widget.count": "残りの枚数",
        "s59_widget.countDesc": "今日あと何枚撮れるかが見られる",
        "s59_widget.rect": "24:00まで",
        "s59_widget.rectDesc": "24:00までの時間と、昨日の写真が見られる",
        "s59_widget.inline": "時計の上の1行",
        "s59_widget.inlineDesc": "残りの枚数と24:00までの時間が見られる",
        "s59_widget.guideTitle": "ウィジェット、置きますか?",
        "s59_widget.guideSub": "1つ選ぶと、アプリを開かずに見られます",
        "s59_widget.place": "ホームで置く",
        "s59_widget.later": "あとで・設定からできます",
        "s59_widget.placed": "ウィジェットを置けました",
        "s59_widget.notYet": "あとで、設定›ウィジェットからできます",
        "s59_widget.tripEmpty": "旅行・合宿・イベント。1日23枚を、みんなで。",
        "s59_widget.tripCount": "/ {total}枚・みんなで",
        "s59_live.badgeFilm": "撮影中",
        "s59_live.badgeLastCall": "残り10分",
        "s59_live.badgeOpening": "もうすぐ9:00",
        "s59_live.badgeOpen": "開いた",
        "s59_live.opened": "開いた・見る",
        "s59_share.title": "ストーリーに投稿",
        "s59_share.waited": "見ないで待った",
        "s59_share.waitedOne": "見ないで待った1枚",
        "s59_share.saved": "写真に保存しました",
        "s59_share.saveFailed": "保存できませんでした",
        "s59_share.saveDenied": "写真への保存がオフです",
        "s59_share.openSettings": "設定を開く",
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
        "s59_iconCam.guide": "丸の中に顔を合わせて",
        "s59_iconCam.hint": "タップで撮る",
        "s59_iconCam.retake": "撮り直す",
        "s59_iconCam.use": "この写真にする",
        "s59_onb.progress": "{total}段のうち{n}段目",
        "s59_onb.tagPick": "3つ選ぶ",
        "s59_onb.tagCount": "{need}つのうち{n}つ選んだ",
        "s59_onb.tagHeading": "自分を、タグで。",
        "s59_onb.frHeading": "友達を招待",
        "s59_onb.contacts": "連絡先から招待",
        "s59_onb.link": "リンクを送る",
        "s59_onb.ntHeading": "9:00に、知らせる。",
        "s59_onb.lockSample": "9:00のロック画面の見本。{body}",
        "s60_unlock.count": "昨日・1/{n}",
        "s60_unlock.shake": "指で左右にふると、色が出る",
        "s60_unlock.keepShaking": "そのまま、ふって",
        "s60_unlock.post": "投稿する",
        "s60_unlock.keep": "自分だけ",
        "s60_unlock.keptToast": "自分だけにしました\n友達には見えません",
        "s60_join.invitation": "招待",
        "s63_camera.tabCamera": "カメラ",
        "s63_camera.tabAlbum": "アルバム",
        "s63_camera.tabAlbumA11y": "アルバム。新しく{n}件",
        "s63_camera.label": "{code} {name}・{day}日目",
        "s63_camera.labelA11y": "{name}のアルバムを開く。{day}日目",
        "s63_camera.shutterA11y": "撮る。あと{n}枚",
        "s63_camera.stackA11y": "今日の写真。あと{n}枚。アルバムを開く",
        "s63_camera.flashAuto": "フラッシュ、オート",
        "s63_camera.flashOff": "フラッシュ、オフ",
        "s63_camera.timerOff": "セルフタイマー、なし",
        "s63_camera.timerOn": "セルフタイマー、{n}秒",
        "s63_camera.flip": "カメラを切り替える",
        "s63_camera.night": "9:00から撮れる",
        "s63_camera.full": "今日の{n}枚は、撮りきりました。明日の9:00から、また撮れる",
        "s63_camera.failed": "撮れませんでした。もう一度どうぞ",
        "s63_camera.timerCancel": "タイマーを止めました",
        "s73_suggest.title": "知り合いかも",
        "s73_suggest.header": "知り合いかも・共通の友達がいる人",
        "s73_suggest.more": "{names}ほか",
        "s73_suggest.dismissA11y": "{name}を知り合いかもから外す",
        "s73_suggest.homeA11y": "知り合いかも。{names}。Friendsで見る",
        "s110_suggest.heading": "友達の友達を見つけよう",
        "s110_suggest.mutualOne": "{a}と友達",
        "s110_suggest.mutualTwo": "{a}、{b}と友達",
        "s110_suggest.footnote": "共通の友達がいる人だけが表示されます。",
        "s110_suggest.seeAll": "Friendsでもっと見る",
        "s110_invite.heading": "友達を見つけよう",
        "s110_invite.sub": "友達ができると、ここに知り合いかもが出ます。",
        "s110_invite.search": "@IDで探す",
        "s74_friends.invite": "Lattagに友達を招待",
        "s74_friends.recommended": "おすすめ",
        "s74_friends.mutual": "共通の友達がいます",
        "s74_friends.more": "もっと見る",
        "s74_profile.friendsDot": "友達リクエストが届いています",
        "s78_friends.emptyGuide": "知り合いは、名前か@ID、QRで見つかります",
        "s78_friends.scanQR": "QRを読む",
        "s81_dm.entry": "メッセージ",
        "s81_dm.entry.a11y": "{name}にメッセージ",
        "s81_dm.unread.a11y": "新しいメッセージがあります",
        "s81_dm.gone": "友達ではないので、メッセージは送れません",
        "s81_dm.limited": "送りすぎました。少し待ってから送ってください",
        "s82_chat.photo": "写真",
        "s82_chat.photo.a11y": "写真を送る",
        "s82_chat.photo.open.a11y": "大きく見る",
        "s82_chat.photo.retry.a11y": "写真をもう一度送る",
        "s82_chat.photo.failed": "写真を送れませんでした",
        "s82_chat.photo.rejected": "この写真は送れません",
        "s82_inbox.messages": "メッセージ",
        "s82_inbox.profile.a11y": "{name}のプロフィール",
        "s82_inbox.chat.a11y": "{name}からのメッセージ",
        "s86_locked.badge": "{name}が撮ると開く",
        "s86_locked.toast": "{name}が今日撮って、投稿すると開く",
        "s86_locked.a11y": "{name}の投稿。まだ開いていない",
        "s97_locked.sub": "今日の1枚を撮ったら、ここに開く",
        "s87_chat.title": "チャット",
        "s87_chat.tap": "タップしてチャット",
        "s87_chat.unread": "未読あり",
        "s87_chat.row.a11y": "{name}とのチャット",
        "s87_chat.empty.title": "まだ友達がいません",
        "s87_chat.empty.body": "友達になると、ここでチャットできます",
        "s87_chat.empty.find": "友達を探す",
        "s87_chat.off": "チャットは今使えません",
        "s87_memories.open": "メモリーズ",
        "s87_memories.months.a11y": "{month}の写真",
        "s90_menu.a11y": "メニュー",
        "s90_menu.open": "開いています",
        "s90_menu.closed": "閉じています",
        "push.f.request": "友達リクエストが届きました",
        "push.f.accepted": "友達になりました",
        "push.f.inviteAccepted": "Lattagに来て、友達になりました",
        "push.f.dm": "メッセージが届きました",
        "push.f.follow": "あなたをフォローしました",
        "push.f.tripInvite": "Tripに招待しました",
        "push.f.post": "写真を投稿しました",
        "push.f.postVideo": "動画を投稿しました",
        "push.f.postFirstTake": "First Takeを投稿しました",
        "push.f.postFirstTakeVideo": "First Takeの動画を投稿しました",
        "push.f.comment": "コメントしました",
        "push.f.deco": "あなたの写真をデコりました",
        "s91_notif.friendPost": "友達の投稿",
        "s91_notif.friendPost.sub": "友達が投稿した時・コメント",
        "push.comment": "コメント「{text}」",
        "push.dmPost": "投稿を送りました",
        "s91_post.share": "チャットで送る",
        "s91_post.comments": "コメント",
        "s91_post.comments.a11y": "コメント{count}件",
        "s91_post.comments.empty": "まだコメントはありません",
        "s91_post.comment.placeholder": "{name}の投稿にコメント",
        "s91_post.comment.delete": "削除",
        "s91_post.comment.failed": "送れませんでした",
        "s91_post.comment.limited": "少し待ってから送ってください",
        "s91_post.share.owner": "投稿した人",
        "s91_post.share.sent": "送りました",
        "s91_post.share.send": "送る",
        "s91_post.share.send.a11y": "{name}に送る",
        "s91_post.share.notVisible": "{name}にはこの投稿が見えません",
        "s91_post.unavailable": "見られない投稿",
        "s91_post.chat.preview": "投稿",
        "s91_post.from": "{name}の投稿",
        "s91_post.music.play.a11y": "{song}を再生",
        "s91_post.music.stop.a11y": "{song}を止める",
        "s91_post.music.unavailable": "この曲は再生できません",
        "s91_post.zoom.a11y": "拡大",
        "s91_post.viewer.close": "閉じる",
        "s109_deco.action": "デコる",
        "s109_deco.done": "完了",
        "s109_deco.cancel": "やめる",
        "s109_deco.undo": "元に戻す",
        "s109_deco.stamps": "スタンプ",
        "s109_deco.text": "文字",
        "s109_deco.pen": "ペン",
        "s109_deco.pen.hint": "写真の上をなぞる",
        "s109_deco.text.placeholder": "一言",
        "s109_deco.text.add": "貼る",
        "s109_deco.text.style.pen": "ペン字",
        "s109_deco.text.style.sticker": "シール字",
        "s109_deco.left": "あと{count}つ",
        "s109_deco.mineFull": "1枚に3つまで貼れます",
        "s109_deco.full": "この写真はもういっぱいです",
        "s109_deco.trash": "ここに運ぶと消えます",
        "s109_deco.sent": "デコりました",
        "s109_deco.failed": "送れませんでした",
        "s109_deco.limited": "少し待ってから送ってください",
        "s109_deco.gone": "この投稿はもう見られません",
        "s109_deco.by": "{name}のデコ",
        "s109_deco.remove": "はがす",
        "s109_deco.removed": "はがしました",
        "s109_deco.discard.title": "デコをやめますか?",
        "s109_deco.discard.ok": "やめる",
        "s109_deco.discard.keep": "続ける",
        "s109_deco.pieces.a11y": "デコ{count}個",
        "s109_deco.hold.a11y": "長押しで写真とタグを見る",
        "s109_deco.piece.a11y": "{name}が貼った{what}",
        "s109_deco.color.a11y": "{color}にする",
        "s109_deco.color.lime": "ライム",
        "s109_deco.color.pink": "ピンク",
        "s109_deco.color.sky": "空色",
        "s109_deco.color.sun": "黄色",
        "s109_deco.color.white": "白",
        "s109_stamp.heart": "ハート",
        "s109_stamp.burst": "ばくはつ",
        "s109_stamp.saiko": "最高",
        "s109_stamp.emo": "エモ",
        "s109_stamp.wakaru": "分かる",
        "s109_stamp.matteta": "待ってた",
        "s109_stamp.tape": "テープ",
        "s109_stamp.date": "日付",
        "s109_stamp.sparkle": "きらり",
        "s109_stamp.arrow": "矢印",
        "s109_stamp.circle": "まる",
        "s109_stamp.star": "星",
        "s92_grid.title": "みんなの投稿",
        "s92_grid.pull": "引っぱってみんなの投稿",
        "s92_grid.release": "離すと開く",
        "s92_grid.search": "名前・@IDで探す",
        "s92_grid.empty": "まだ投稿がありません",
        "s92_grid.nomatch": "見つかりません",
        "s92_grid.open.a11y": "みんなの投稿を一覧で見る",
        "s92_grid.close": "閉じる",
        "s92_grid.shots.a11y": "{count}枚",
        "s92_today.title": "今日の写真",
        "s92_today.none": "今日はまだ撮っていない",
        "s92_today.open.a11y": "{name}の今日の写真を見る",
        "s92_today.shoot": "撮る",
        "s91_dm.unsend": "送信を取り消す",
        "s91_dm.copy": "コピー",
        "s91_dm.unsent.me": "送信を取り消しました",
        "s91_dm.unsent.them": "{name}が送信を取り消しました",
        "s91_dm.unsend.failed": "取り消せませんでした",
        "s95_teaser.post": "ストーリーに投稿",
        "s95_teaser.posted": "投稿しました",
        "s95_teaser.undo": "取り消す",
        "s95_teaser.note": "友達のHomeの丸に出て、9:00に消えます",
        "s95_teaser.failed": "投稿できませんでした。もう一度",
        "s95_teaser.notReady": "写真を送り終わったら、投稿できます",
        "s95_teaser.copyLink": "リンクをコピー",
        "s95_teaser.copied": "リンクをコピーしました",
        "s95_story.me": "自分",
        "s95_story.teaser.a11y": "{name}の予告。開くのは9:00",
        "s96_post.cta": "投稿する",
        "s96_post.private": "自分だけにする",
        "s96_post.stop": "投稿をやめる",
        "s96_post.hint": "投稿すると、{friend}のHomeに出ます",
        "s96_post.done": "{friend}のHomeに投稿しました",
        "s96_post.removed": "{friend}のHomeから外しました",
        "s96_teaser.stop": "予告をやめる",
        "s96_teaser.stopped": "予告をやめました",
        "s96_teaser.left": "あと{time}",
        "s96_edit.pick": "写真から選ぶ",
        "s96_edit.cover.failed": "カバーを送れませんでした。もう一度",
        "s96_edit.photo.a11y": "アイコンの写真を変える",
        "s98_caption.a11y": "キャプションを付ける",
        "s98_caption.on": "キャプション。{text}",
        "s98_caption.title": "キャプション",
        "s98_caption.placeholder": "キャプションを書く",
        "s98_caption.note": "友達には、開く前から見えます",
        "s98_caption.done": "決定",
        "s98_caption.clear": "キャプションを消す",
        "activity.title": "アクティビティ",
        "activity.requests.line": "{names}から友達リクエストが届きました。",
        "activity.requests.a11y": "友達リクエストを見る",
        "activity.friend": "{name}と友達になりました。",
        "activity.follow": "{name}があなたをフォローしました。",
        "activity.chat": "{name}からメッセージが届きました。",
        "activity.tripInvite": "{name}から『{trip}』への招待が届きました。",
        "activity.tripJoined": "『{name}』に参加しました。",
        "activity.section.today": "今日",
        "activity.section.week": "過去7日",
        "activity.section.older": "それ以前",
        "activity.ago.yesterday": "昨日",
        "activity.ago.dayBefore": "一昨日",
        "activity.namesSep": "、",
        "s104_memories.forever": "あなたの写真は、ずっとここに残ります",
        "s104_memories.today": "今日",
        "s104_memories.yesterday": "昨日",
        "s104_viewer.share": "共有",
        "s104_viewer.save": "保存",
        "s104_viewer.delete": "消す",
        "s104_viewer.saved": "保存しました",
        "s104_viewer.saveFailed": "保存できませんでした",
        "s104_viewer.deleteTitle": "この写真を消しますか?",
        "s104_viewer.deleteBody": "Memoriesから消えます。元に戻せません。",
        "s104_viewer.cancel": "やめる",
        "s104_viewer.photoA11y": "{time}の写真",
        "s104_viewer.zoomA11y": "大きく見る",
        "s116a_viewer.info": "情報",
        "s116a_viewer.opened": "撮った次の朝9:00に開いた",
        "s116a_viewer.onlyYou": "自分だけに見えます",
        "s116a_viewer.placeA11y": "場所",
        "s116a_viewer.musicA11y": "音楽",
        "s116a_viewer.tagsA11y": "タグ",
        "s116a_viewer.swipeA11y": "左右にスワイプで前後の写真",
        "s116a_memories.recent": "最近",
        "s114_about.kicker": "お知らせ",
        "s114_about.title": "Lattagについて",
        "s114_about.line": "Lattagのことを、1本の動画で。",
        "s114_about.watch": "動画を見る",
        "s116_zero.title": "Find your people",
        "s116_zero.sub": "毎朝9:00から、友達のFirst Takeが届く。",
        "s116_zero.inviteSub": "LINE・リンク・QRで送れます",
        "s116_zero.everyone": "Lattagにいる人",
        "s116_zero.empty": "まだ、ほかに誰もいません",
        "s116_zero.emptySub": "招待した友達は、ここに出ます。",
        "s116_zero.footnote": "「名前で見つかる」をオンにしている人だけが出ます。",
        "s116_zero.hide": "表示しない",
        "s117_take.introLine": "撮り直しなし。今を、そのまま。",
        "s117_faq.q": "First Takeって?",
        "s117_faq.a": "その日の最初の1枚がFirst Takeです。ファインダーは暗いまま、見ずに撮ります。撮り直しはできません。明日の9:00に、友達のFirst Takeと一緒に開きます。2枚目からは、いつものカメラです。",
        "s117_invite.ogDesc": "First Take. その日の最初の1枚は、見ずに撮る。明日の9:00、みんなと一緒に開く。",
        "s118_prompt.chip": "お題で撮る",
        "s118_prompt.chipOnA11y": "お題で撮る。オン。明日の9:00に、友達の答えと並びます",
        "s118_prompt.section": "昨日のお題",
        "s118_sync.label": "Sync",
        "s118_sync.line": "{name}と、同じ頃に撮っていた",
        "s118_sync.you": "あなた",
        "s118_morning.withPrompt": "9:00になりました。昨日のFirst Takeが開きました。今日のお題は「{prompt}」。",
        "s118_ft.label": "{time}のFirst Take",
        "s118_ft.finderLabel": "First Take",
        "s118_ft.finderLine": "今日の最初の1枚は、見ずに撮る。\n明日の9:00に、みんなと一緒に開く。",
        "s118_ft.finderA11y": "First Take。今日の最初の1枚は、ファインダーを見ずに撮ります。明日の9:00に、友達と一緒に開きます",
        "s118_ft.latentLine": "明日の9:00に開く",
        "s118_ft.latentA11y": "{time}に撮ったFirst Take。明日の9:00まで見られません",
        "s118_ft.revealTitle": "昨日のFirst Take",
        "s118_ft.revealNext": "次",
        "s118_ft.revealDone": "終わり",
        "s118_ft.revealA11y": "{name}、{label}",
        "s118_ft.notifTitle": "昨日のFirst Takeが開きました",
        "s118p_lock.ownName": "あなたの昨日",
        "s118p_lock.ownTitle": "撮って表示",
        "s118p_lock.ownBody": "今日1枚撮ると、昨日の写真が1枚開きます。",
        "s118p_lock.ownButton": "今日の1枚を撮る",
        "s118p_lock.nightTitle": "9:00から撮れます",
        "s118p_lock.nightBody": "撮ると、昨日の写真が開きます。",
        "s118p_lock.ownA11y": "あなたの昨日の写真。まだ開いていない",
        "s118p_post.comments": "コメントを見る",
    ]

    /// 英語の 表(copy.en.json ・ 同じ キー)。英語の 時は こちら、無い キーは 日本語
    static let tableEN: [String: String] = [
        "word.friend": "Friend",
        "action.request": "Add",
        "action.requested": "Requested",
        "action.approve": "Accept",
        "action.decline": "Decline",
        "friend.became": "You and {name} are now friends",
        "friend.requests": "Friend requests",
        "friend.requests.empty": "No friend requests right now",
        "friend.request.received": "You have a request",
        "friend.request.sub": "Request · {ago}",
        "friend.request.decline.a11y": "Decline {name}'s request",
        "friend.request.cancel.title": "Cancel this request?",
        "friend.request.cancel.button": "Cancel request",
        "friend.search.notFound": "No one has this ID. Send them an invite link",
        "friend.search.placeholder": "Search by name or @ID",
        "friend.search.note": "Not showing up by name? Type their full @ID",
        "friend.search.noMatch": "No one found. Send them an invite link",
        "friend.search.tooShort": "Type at least 2 letters",
        "search.findByName": "Findable by name",
        "search.findByNameSub": "When off, people can still find you by your full @ID",
        "friend.dm.started": "You're now friends · Messages disappear after 7 days",
        "friend.dm.started.short": "You're now friends · Gone in 7 days",
        "push.title": "Lattag",
        "push.request": "{name} sent you a friend request",
        "push.inviteAccepted": "{name} joined Lattag. You're now friends",
        "push.dm": "Message from {name}",
        "push.dmPhoto": "Photo",
        "push.follow": "{name} followed you",
        "push.tripInvite": "{name} invited you to a Trip",
        "s52_push.nightDigest": "You have notifications from overnight",
        "nav.home": "Go Home",
        "trip.room.opensAt": "Opens at 9:00",
        "trip.new.noFriends": "You can make one without friends. Invite people by QR or link after it's issued.",
        "trip.new.invitesFailed": "Couldn't send the invites to your friends. Add them with the link.",
        "trip.ended.title": "This Trip\nhas ended.",
        "trip.empty.title": "Shoot your trip, together",
        "trip.empty.line": "{n} shots a day, together. They open at 9:00 the next morning.",
        "trip.empty.create": "Create a Trip",
        "trip.empty.join": "Join by QR or link",
        "trip.empty.joinQR": "Scan QR",
        "trip.empty.joinQRA11y": "Scan a QR code to join a Trip",
        "trip.empty.joinLink": "Link / KEY",
        "trip.empty.joinLinkA11y": "Join a Trip with a link or KEY",
        "trip.empty.heading.lead": "Go",
        "trip.empty.heading.em": "somewhere.",
        "trip.empty.tap": "Tap to issue",
        "trip.empty.perDay": "Shots per day",
        "trip.empty.opens": "Opens",
        "trip.left.toast": "You left “{name}”",
        "trip.ended.toast": "You ended “{name}”",
        "trip.leave.failed": "Couldn't leave “{name}”. Please try again",
        "trip.end.failed": "Couldn't end “{name}”. Please try again",
        "trip.chat.notify.row": "Chat notifications for this Trip",
        "trip.boarding.title": "Bring your friends aboard",
        "trip.boarding.linkNote": "Even without the app, they can see the pass from the link and hop on",
        "s58_hub.upcoming": "Upcoming",
        "s58_hub.ended": "Past Trips",
        "s58_hub.recapReady": "Your Recap is ready",
        "s58_hub.opened": "Day {day}: {n} opened",
        "s58_hub.notYet": "No photos opened yet",
        "s58_pass.startsIn": "{n}d to go",
        "s58_pass.dayOf": "Day {day} / {total}",
        "s58_pass.day": "Day {day}",
        "s58_pass.from": "Depart",
        "s58_pass.to": "Return",
        "s58_pass.today": "Today",
        "s58_pass.qrA11y": "Open the QR for {name}",
        "s58_pass.until": "Until everyone's photos open",
        "s58_pass.tomorrow": "Tomorrow",
        "s58_pass.departIn": "Departs in",
        "s58_pass.startDay": "Start date",
        "s58_pass.film": "Trip film",
        "s58_pass.allOpened": "All opened",
        "s58_empty.chipA11y": "Create a new Trip to {place}",
        "s58_room.menu.settings": "Settings",
        "s58_room.menu.invite": "Add members",
        "s58_room.menu.recap": "Watch Recap",
        "s58_room.menu.leave": "Leave Trip",
        "s58_room.menu.a11y": "Menu",
        "s58_room.chat.title": "Chat",
        "s58_room.chat.empty": "Say the first word",
        "s58_room.chat.a11y": "Open chat",
        "s58_room.chat.unread": "{n} unread",
        "s58_room.pileEmpty": "None yet",
        "s58_settings.title": "Trip settings",
        "s58_settings.cover": "Cover",
        "s58_settings.name": "Name",
        "s58_settings.when": "Dates",
        "s58_settings.color": "Color",
        "s58_settings.members": "Members",
        "s58_settings.notice": "Notifications",
        "s58_settings.pickPhoto": "Choose a photo",
        "s58_settings.namePlaceholder": "Trip name",
        "s58_settings.addDates": "Add dates",
        "s58_settings.start": "Start",
        "s58_settings.end": "End",
        "s58_settings.invite": "Invite",
        "s58_settings.leave": "Leave Trip",
        "s58_settings.leaveSub": "Just you",
        "s58_settings.endTrip": "End Trip",
        "s58_settings.endSub": "Everyone",
        "s58_settings.saved": "Trip updated",
        "s58_settings.failed": "You're offline. Try again later",
        "s58_gate.skip": "Skip",
        "s58_gate.passenger": "Passenger",
        "s58_gate.seat": "Seat",
        "s58_gate.opens": "Opens",
        "s58_gate.front": "Front",
        "notif.lastCall.title": "Last call",
        "notif.lastCall.body": "10 minutes left. Take today's shot",
        "notif.lastCall.bodyYesterday": "10 minutes left. Shoot to open yesterday's photo",
        "notif.setting.morning.title": "9:00 AM",
        "notif.setting.morning.sub": "Only on days after you shot",
        "notif.setting.lastCall.sub": "23:50 · Only on days you haven't shot yet",
        "notif.ask.friend.line": "We'll let you know when they accept",
        "notif.ask.friend.sub": "Friend requests, accepts and Trip invites",
        "notif.ask.trip.line": "We'll let you know when everyone has shot",
        "notif.ask.trip.sub": "Trip chat · Opened at 9:00",
        "notif.ask.invite.line": "We'll let you know when they join",
        "notif.ask.invite.sub": "When they join, plus friend requests and accepts",
        "invite.sent.toast": "Sent. We'll let you know when they join",
        "notif.denied.hint": "You can turn this on anytime in Settings",
        "onboarding.finish.firstShot": "Today's shot opens from 9:00 tomorrow, when you shoot",
        "invite.page.storeHint": "Once it's installed, tap this link again. Pasting it works too",
        "invite.paste.title": "Did someone invite you?",
        "onboarding.notify.sub": "9:00 in the morning, last call at night, friends and Trips",
        "film.sub.night": "Shoot from 9:00",
        "film.sub.zero": "3 shots left until 24:00",
        "film.sub.waiting": "Shoot to open · until 24:00",
        "film.lead.zero": "Shots left today",
        "film.lead.shot": "Until 9:00",
        "film.lead.night": "Until 9:00",
        "film.empty.shoot": "Shoot",
        "tag.shoot": "Shoot",
        "tag.shoot.a11y": "Shoot",
        "tag.shoot.bare": "Shoot without tags",
        "tag.shoot.bare.a11y": "Shoot without adding tags",
        "tag.popular": "Popular now",
        "s64_tag.same": "Same as last",
        "s64_tag.music.a11y": "Add a song",
        "s64_tag.music.on": "Song: {title}",
        "s64_tag.place.a11y": "Add a place",
        "s64_tag.place.on": "Place: {place}",
        "s64_place.allow": "Use location",
        "s64_place.settings": "Turn on location in Settings",
        "s64_place.retry": "Search again",
        "film.empty.a11y": "Shot {n}. Not taken yet",
        "film.done.title": "Today's film is done",
        "film.done.after": "From 9:00 tomorrow, each shot you take opens one",
        "empty.pinned.line": "Up to 3 of your posted photos",
        "empty.pinned.friend": "No pinned photos yet",
        "empty.slot.a11y": "Shot {n}. Empty",
        "time.left": "{time} left",
        "film.sub.shot": "Shoot from 9:00 tomorrow to open",
        "film.sub.shot.short": "Shoot tomorrow to open",
        "s54_rule.open": "From 9:00 tomorrow, each shot you take opens one",
        "s54_rule.short": "Shoot to open",
        "s54_rule.friend": "Friends' photos are visible as soon as they post",
        "s54_time.hm": "{h}h {m}m",
        "s54_time.h": "{h}h",
        "s54_unit.h": "h",
        "s54_unit.m": "m",
        "s54_shotAt": "Shot at {time}",
        "s54_noPlace": "No place",
        "s54_sep": " · ",
        "film.pending.later.short": "Will send later",
        "night.lead.shot": "From 9:00,\neach shot opens one",
        "film.sub.waitingCount": "Yesterday's {count} waiting · Shoot to open",
        "notYet.shoot": "Take a shot to open",
        "notYet.develop": "Shoot from 9:00 to open",
        "reveal.noFriends.line": "Make friends today to see this shot",
        "reveal.noFriends.invite": "Invite someone to show",
        "reveal.random.first": "You won't know which shot opens until it does",
        "s54_reveal.rest": "{n} more open as you shoot today",
        "s54_reveal.allDone": "That's all of yesterday's photos",
        "s54_landing.photo.a11y": "Photo. Shoot from 9:00 tomorrow to open",
        "s54_landing.video.a11y": "Video. Shoot from 9:00 tomorrow to open",
        "s54_developing.empty": "Your shots will land here",
        "s54_developing.a11y": "Photo taken at {time}. Shoot from 9:00 tomorrow to open",
        "s54_developing.end": "Tomorrow 9:00",
        "s54_widget.today": "Today's photos open from 9:00 tomorrow, when you shoot",
        "s54_live.yesterday": "Yesterday opens from 9:00, when you shoot",
        "s54_widget.yesterdayLine": "Yesterday's photos",
        "s54_widget.yesterdayDesc": "Yesterday's photos your friends posted",
        "s54_share.friend": "{name}'s “yesterday” is here. Become friends to see what {name} posted.",
        "s54_share.story": "Take a shot, show each other the next day",
        "s54_live.yesterday.a11y": "Yesterday's photos open from 9:00, when you shoot",
        "s54_teaser.shotDay": "Shot on {day}",
        "s54_teaser.opens": "Opens",
        "s54_teaser.kind": "Type",
        "s54_teaser.sealed": "Hide",
        "s54_teaser.guess": "Guess",
        "s54_teaser.guess.answer": "Answer at 9:00 tomorrow",
        "s54_api.lightsOff": "You can't shoot now. Shooting starts at 9:00",
        "s54_api.tooEarly": "After 9:00, shoot to open",
        "s54_profile.since": "Since {month}/{year}",
        "s54_profile.edit": "Edit",
        "s54_profile.share": "Share",
        "s54_profile.scan": "Scan",
        "s54_action.share": "Share",
        "s54_action.save": "Save",
        "s54_action.copy": "Copy",
        "s54_action.copied": "Copied",
        "s54_action.copyKey": "Copy KEY",
        "s54_yesterday.posted": "Showing on {friend}'s Home",
        "s54_yesterday.private": "Just you. {friend} can't see it",
        "night.lead.zero": "From 9:00,\nshoot today's 3",
        "night.a11y": "{left} until 9:00. {lead}",
        "morning.lead": "Yesterday's {count} are waiting",
        "morning.sub": "Each shot today opens one from yesterday",
        "reveal.postRule": "After 24:00, photos you didn't post stay just yours, and photos you didn't open disappear",
        "faq.wait.a": "Your photos open from 9:00 the next day, one for each shot you take. Until then, no one can see them. Photos you haven't opened by 24:00 that day disappear, and photos you didn't post stay just yours. The time you waited without looking becomes part of the photo.",
        "camera.denied.used.title": "That's it for today",
        "camera.denied.used.detail": "You took 3 shots",
        "camera.denied.used.spoken": "That's it for today. From 9:00 tomorrow, you can take 3 more",
        "camera.denied.night.title": "Time to rest",
        "camera.denied.night.detail": "From 9:00, shoot today's 3",
        "camera.denied.night.spoken": "Time to rest. From 9:00, you can take today's 3 shots",
        "reveal.offline": "Opens when you're back online",
        "toast.sendFailed": "Couldn't send",
        "a11y.progress": "{n} of {total}",
        "a11y.step": "Step {n} of {total}",
        "a11y.scene": "Scene {n} of {total}",
        "a11y.page": "Page {n} of {total}",
        "a11y.loading": "Loading",
        "a11y.remaining": "{time} left",
        "a11y.film.hint.develop": "See the photos you took today",
        "a11y.film.hint.sheet": "Open time left and the shoot button",
        "a11y.film.hint.night": "Open time left",
        "a11y.photo.locked": "Not opened yet",
        "handle.hint": "Friends use this to find you · Change every 14 days",
        "handle.offline": "Check your connection and try again",
        "notif.undecided": "You haven't decided on notifications yet",
        "notif.permission.body": "Turn them on to get friend requests and Trip invites right away",
        "action.undo": "Undo",
        "action.start": "Start",
        "action.close": "Close",
        "action.retry": "Try again",
        "action.searchByID": "Search by @ID",
        "friend.request.decline.note": "They won't be notified",
        "friend.request.decline.undo.a11y": "Declined {name}'s request. They won't be notified",
        "invite.link.join": "Become friends",
        "invite.link.how.direct": "Send a request. You're friends once they accept",
        "invite.link.how.story": "Your request goes to {name}.\nOnce {name} accepts, you're friends",
        "invite.link.requested": "Request sent to {name}",
        "invite.link.requested.sub": "You'll be friends once they accept",
        "invite.link.unusable": "This link can't be used",
        "invite.link.own": "This is your own link",
        "invite.link.limited": "Try again in a little while",
        "invite.link.failed": "Couldn't connect",
        "joined.line": "{name}'s photos are visible as soon as they post",
        "friend.became.short": "You're now friends",
        "invite.page.direct": "{name} invited you. Send a request in the app. You're friends once {name} accepts",
        "invite.page.get": "Get it on the App Store",
        "invite.page.getSoon": "Get it on the App Store (coming soon)",
        "invite.page.open": "Open in the app",
        "invite.page.about": "Lattag is a photo app where the first shot of your day, the First Take, is taken without looking and opens at 9:00 the next morning together with your friends'",
        "invite.page.unusable.sub": "Ask them to send it again, or search their @ID in the app",
        "invite.page.searchInApp": "Search @ID in the app",
        "s50_report.title": "Report",
        "s50_report.leadShot": "Report {name}'s photo",
        "s50_report.leadUser": "Report {name}",
        "s50_report.leadPlain": "Let the Lattag team know",
        "s50_report.pickPhoto": "Which photo?",
        "s50_report.photoA11y": "Photo {n}",
        "s50_report.reasonHead": "Reason",
        "s50_report.reason.nudity": "Sexual content",
        "s50_report.reason.violence": "Violent content",
        "s50_report.reason.bullying": "Bullying or harassment",
        "s50_report.reason.spam": "Spam or impersonation",
        "s50_report.reason.selfHarm": "Self-harm or suicide",
        "s50_report.reason.minorSafety": "Child safety",
        "s50_report.reason.other": "Other",
        "s50_report.notePlaceholder": "Details (optional)",
        "s50_report.send": "Send report",
        "s50_report.muteNote": "Once sent, you won't see this person's posts",
        "s50_report.doneTitle": "Sent",
        "s50_report.doneBody": "Thank you. The Lattag team will review it",
        "s50_report.failed": "Couldn't send the report",
        "s50_menu.reportPhoto": "Report this photo",
        "s50_menu.reportUser": "Report {name}",
        "s50_menu.block": "Block",
        "s50_menu.a11y": "Menu for {name}",
        "s50_block.confirmTitle": "Block {name}?",
        "s50_block.confirmBody": "You won't see each other's posts. You can undo this in Settings",
        "s50_block.done": "Blocked {name}",
        "s50_block.failed": "Couldn't block",
        "s50_blocked.title": "Blocked people",
        "s50_blocked.rowSub": "Unblock them here",
        "s50_blocked.empty": "You haven't blocked anyone",
        "s50_blocked.loadFailed": "Couldn't load",
        "s50_blocked.unblock": "Unblock",
        "s50_blocked.unblockA11y": "Unblock {name}",
        "s50_blocked.confirmTitle": "Unblock {name}?",
        "s50_blocked.confirmBody": "They won't become your friend again automatically. Send a new request if you want",
        "s50_blocked.unblocked": "Unblocked {name}",
        "s50_blocked.failed": "Couldn't unblock",
        "s50_blocked.someone": "Someone",
        "s50_contact.row": "Contact us",
        "s50_contact.rowSub": "Send bugs or feedback",
        "s50_contact.title": "Contact us",
        "s50_contact.lead": "The Lattag team reads every message. We may not be able to reply to each one",
        "s50_contact.kindHead": "Type",
        "s50_contact.kind.bug": "Bug",
        "s50_contact.kind.account": "Account",
        "s50_contact.kind.safety": "Safety or report",
        "s50_contact.kind.other": "Other",
        "s50_contact.placeholder": "Please describe it in as much detail as you can",
        "s50_contact.send": "Send",
        "s50_contact.sent": "Sent. Thank you",
        "s50_contact.failed": "Couldn't send",
        "s50_contact.helpButton": "Contact us",
        "s50_age.title": "Birth year",
        "s50_age.lead": "You must be 18 or older to go public. You can't change this year later",
        "s50_age.yearLabel": "{year}",
        "s50_age.pick": "Please choose",
        "s50_age.next": "Go public",
        "s50_age.under": "You can't go public until we can confirm you're 18 or older. If you entered the wrong year, let us know via Contact us in Settings",
        "s50_delete.appleNote": "Finally, we'll confirm with Apple once more",
        "s50_delete.failed": "Couldn't delete. Check your connection and try again",
        "s50_delete.appleCancelled": "Couldn't confirm with Apple. Please try again",
        "s50_delete.revokeFailed": "Couldn't disconnect from Apple. Long-press again to delete while keeping the Apple link. You can remove it in iPhone Settings under “Sign in with Apple”",
        "s50_delete.failedRetry": "Deletion stopped partway. Long-press again to delete the rest",
        "invite.story.sheetNote": "Viewers can see your name and icon and send a request. They can't see your photos until you accept",
        "onboarding.invite.from": "Invite from {name}",
        "onboarding.invite.line": "Send via LINE",
        "onboarding.name.iconPick": "Choose an icon photo",
        "reconnect.title": "Reconnect with Apple",
        "reconnect.lead": "Friends and notifications are off until you reconnect",
        "reconnect.keep": "Your photos and friends stay as they are",
        "reconnect.later": "Later",
        "reconnect.error.mismatch": "That's a different Apple ID. Please choose the one you usually use",
        "reconnect.error.failed": "Couldn't connect. Please try again later",
        "video.play.a11y": "Play video",
        "video.sound.on.a11y": "Sound on",
        "video.sound.off.a11y": "Mute",
        "video.badge.a11y": "Video · {time}",
        "video.badge.plain.a11y": "Video",
        "capture.mode.photo": "Photo",
        "capture.mode.video": "Video",
        "capture.mode.photo.a11y": "Photo",
        "capture.mode.video.a11y": "Video",
        "capture.mode.a11y.hint": "You can also swipe left or right to switch",
        "capture.hint.photo": "Hold to shoot · No retakes",
        "capture.hint.video": "Hold to record · up to 10s",
        "capture.hint.recording": "Release to stop",
        "capture.hint.late": "Almost 10s",
        "capture.hint.done": "That's it for today",
        "capture.shutter.video.a11y": "Hold to record. Up to 10 seconds",
        "capture.shutter.recording.a11y": "Stop recording",
        "zero.heading.lead": "Open it",
        "zero.heading.em": "together.",
        "zero.sub": "Today's shot opens from 9:00 tomorrow, when you shoot.",
        "zero.sub.shot": "Your shots open from 9:00 tomorrow, when you shoot.",
        "zero.sub.yesterday": "Take a shot to open one from yesterday.",
        "zero.cta": "Invite friends",
        "zero.cta.inbox": "See notifications",
        "zero.hint": "LINE or QR is the easy way to connect",
        "zero.hint.inbox": "Accept to become friends",
        "invite.sheet.heading": "Bring someone.",
        "zero.envelope.from": "FROM",
        "zero.envelope.to": "TO",
        "zero.envelope.to.empty": "Who's it for?",
        "zero.envelope.to.inbox": "Someone's here",
        "zero.envelope.tap": "Tap to send",
        "zero.envelope.tap.inbox": "Tap to see notifications",
        "invite.sheet.title": "Invite friends",
        "invite.sheet.sub": "From LINE, QR, a link or your story, they send you a request.\nYou're friends once you accept.",
        "invite.sheet.line": "Send via LINE",
        "invite.sheet.qr": "Show QR",
        "invite.sheet.link": "Copy link",
        "invite.sheet.story": "Add to story",
        "invite.sheet.direct": "They send a request",
        "invite.sheet.approve": "After you accept",
        "invite.sheet.copied": "Copied",
        "invite.sheet.later": "Later",
        "public.settings.title": "Account privacy",
        "public.settings.subPrivate": "Private · Photos for friends only",
        "public.settings.subPublic": "Public · Anyone can see photos",
        "public.followers": "Followers",
        "public.followers.sub": "People who follow you",
        "public.following": "Following",
        "public.following.sub": "People you follow",
        "public.option.private": "Private",
        "public.option.privateSub": "Photos for friends only",
        "public.option.public": "Public",
        "public.option.publicSub": "Anyone can see photos",
        "public.confirm.toPublic.title": "Make your account public?",
        "public.confirm.toPublic.anyone": "Anyone who knows your @ID can see your photos",
        "public.confirm.toPublic.follow": "People can follow you without approval",
        "public.confirm.toPublic.place": "Places are not shown",
        "public.confirm.toPublic.back": "If you go private again, all followers are removed",
        "public.confirm.toPublic.button": "Make public",
        "public.confirm.toPrivate.title": "Go private again?",
        "public.confirm.toPrivate.followers": "All followers will be removed. They won't be notified",
        "public.confirm.toPrivate.friends": "Your friends stay as they are",
        "public.confirm.toPrivate.photos": "Photos that were public will be visible to friends only",
        "public.confirm.toPrivate.button": "Make private",
        "public.limited": "You can't switch again today",
        "public.follow": "Follow",
        "public.requestFriend": "Add friend",
        "public.unfollow.title": "Unfollow?",
        "public.unfollow.button": "Unfollow",
        "public.unfollow.note": "They won't be notified",
        "public.privateAccount": "Photos are shown to friends only",
        "public.privateAccount.toast": "This account is private. Send a friend request",
        "public.recent.note": "Public photos · Gone in 7 days",
        "public.recent.locked": "Visible from 9:00",
        "public.recent.empty": "No public photos yet",
        "public.feed.sub": "Public photos from people you follow",
        "public.chip.friendsOnly": "Friends only",
        "public.chip.hint": "Turn on to show this shot to friends only",
        "public.list.remove": "Remove",
        "public.list.removeTitle": "Remove {name} from followers?",
        "public.list.removeNote": "They won't be notified and may follow you again. To stop that, block them",
        "public.list.unfollow": "Unfollow",
        "public.list.emptyFollowers": "No followers yet",
        "public.list.emptyFollowing": "You're not following anyone yet",
        "public.pref.newFollower": "New followers",
        "public.pref.newFollowerSub": "When someone follows you",
        "public.rateLimited": "Try again in a little while",
        "s51_friends_took": "{names} took one",
        "s51_dm_report": "Report",
        "s51_dm_block": "Block",
        "s51_dm_block_title": "Block {name}?",
        "s51_dm_block_failed": "Couldn't block",
        "s51_dm_send_failed": "Couldn't send. Your message is still here",
        "s51_dm_menu_a11y": "More",
        "s51_dm_send_a11y": "Send",
        "s51_dm_cancel": "Cancel",
        "s51_settings_notif_sub": "9:00 and requests",
        "s51_yesterday_sub": "Yesterday",
        "s61_chat.placeholder": "Message",
        "s61_chat.empty": "Say the first word",
        "s61_chat.offline": "You're offline. Send once you're connected",
        "s61_chat.sending": "Sending",
        "s61_chat.failed": "Couldn't send. Tap to retry",
        "s61_chat.read": "Read",
        "s61_chat.read.a11y": "Read by {names}",
        "s61_chat.plus.a11y": "Choose a photo",
        "s61_chat.sticker.a11y": "Stickers",
        "s61_chat.reactions.a11y": "Reactions {n}",
        "s61_chat.unsend": "Unsend",
        "s61_chat.photo": "Photo",
        "s61_chat.photo.loading.a11y": "Loading photo",
        "s61_chat.day.a11y": "Day {n}",
        "s61_chat.reply": "Reply to this photo",
        "s61_chat.reply.cancel": "Cancel reply",
        "s61_chat.reply.button": "Reply",
        "s61_chat.menu.a11y": "Menu",
        "s61_sticker.heart": "Heart",
        "s61_sticker.star": "Star",
        "s61_sticker.spark": "Sparkle",
        "s61_sticker.flower": "Flower",
        "s61_sticker.hash": "#",
        "s61_dm.sub": "Just you two · Gone in 7 days",
        "dm.hello.title": "Say hi to {name}!",
        "dm.hello.chip": "Hey!",
        "dm.hello.send.a11y": "Send “{message}”",
        "s61_chat.unsend.failed": "Couldn't unsend. Try again with a better connection",
        "s61_chat.reaction.failed": "Couldn't send the reaction. Try again with a better connection",
        "s61_chat.reaction.unavailable": "Reactions aren't available right now. Try again shortly",
        "s61_chat.photo.gone": "This photo isn't available",
        "s55_film.bar.zero": "3 shots left",
        "s55_pending.title": "Not opened yet",
        "s55_pending.a11y": "{name}. Not opened yet",
        "s55_feedCaption.more": "and more",
        "s55_card.shootShort": "Shoot to open one",
        "s57_ago.now": "Just now",
        "s57_ago.m": "{n}m ago",
        "s57_ago.h": "{n}h ago",
        "s57_ago.d": "{n}d ago",
        "s57_friends.myID": "Your ID",
        "s57_friends.setID": "Choose an ID",
        "s57_friends.copyID": "Copy ID",
        "s57_friends.editID": "Change ID",
        "s57_friends.myQR.a11y": "Show my QR",
        "s57_friends.sendLink": "Send link",
        "s57_friends.noneToday": "No one has shot yet",
        "s57_friends.took": "Shot today",
        "s57_friends.notYet": "Not yet",
        "s57_friends.menu.profile": "View profile",
        "s57_friends.menu.trip": "Invite to a Trip",
        "s57_friends.row.hint": "Tap for profile, hold for a quick look",
        "s57_card.today": "Today",
        "s57_card.count": "Today: {n}",
        "s57_inbox.band": "Requests and Trip invites arrive right away",
        "s57_inbox.bandOff": "Notifications are off. We won't alert you to requests or Trip invites",
        "s57_inbox.trips": "Trip invites",
        "s57_inbox.joined": "Joined",
        "s57_profile.sealed": "Become friends to see",
        "s57_profile.sealedTop": "Become friends",
        "s57_profile.sealedBottom": "to see",
        "s57_stat.shots": "Shots",
        "s57_stat.waited": "Waited",
        "s57_public.requestNote": "Share your daily photos with each other",
        "s57_public.followNote": "See public photos only",
        "s57_link.missing": "Not found",
        "s57_link.missingSub": "Ask them to send the link again",
        "s57_link.showMine": "See my QR",
        "s56_wait.line": "Getting yesterday's shot ready to open",
        "s56_wait.a11y": "Getting yesterday's shot ready to open. Please wait a moment",
        "s56_more": "More actions",
        "s56_reveal.delete": "Delete this photo",
        "s56_reveal.postRule": "After 24:00, photos you didn't post stay just yours.\nPhotos you didn't open disappear",
        "s56_teaser.sealedNote": "Even you can't see the photo yet",
        "s56_teaser.guessNote": "Let viewers guess what you shot",
        "s56_teaser.stickerNote": "Tap to copy the link. Paste it into a story “Link” sticker",
        "s59_settings.title": "Settings",
        "s59_settings.hapticsSub": "Off stops all haptics",
        "s59_settings.widget": "Widgets",
        "s59_settings.widgetSub": "Add to your Home Screen",
        "s59_settings.meHint": "Edit profile",
        "s59_settings.noHandle": "No ID yet",
        "s59_settings.logoutTitle": "Log out?",
        "s59_settings.logoutBody": "Sign in again to get back to the same account",
        "s59_notif.title": "Notifications",
        "s59_notif.offTitle": "Notifications are off",
        "s59_notif.offBody": "We'll let you know about 9:00 and friend requests",
        "s59_notif.onTitle": "Notifications are on",
        "s59_notif.onBody": "They arrive on this iPhone",
        "s59_notif.blockedBody": "Turned off in iPhone Settings",
        "s59_notif.turnOn": "Turn on",
        "s59_notif.test": "Send a test notification",
        "s59_notif.openSettings": "Open Settings",
        "s59_notif.footnote": "Not getting them? Check iPhone Settings › Notifications › Lattag, and Focus",
        "s59_notif.needPermission": "Turn on notifications first",
        "s59_notif.saveFailed": "Couldn't save. We'll send it once you're connected",
        "s59_widget.lens": "Lens",
        "s59_widget.lensDesc": "Tap to shoot right away",
        "s59_widget.until9": "Until 9:00",
        "s59_widget.until9Desc": "See the time until 9:00",
        "s59_widget.friend": "A friend's shot",
        "s59_widget.friendDesc": "Friends' photos from yesterday, one at a time",
        "s59_widget.friends": "Friends",
        "s59_widget.friendsDesc": "See which friends shot today",
        "s59_widget.tripDesc": "See how many shots everyone took on your Trip",
        "s59_widget.board": "Board",
        "s59_widget.boardDesc": "Yesterday's friends and today, at a glance",
        "s59_widget.count": "Shots left",
        "s59_widget.countDesc": "See how many shots you have left today",
        "s59_widget.rect": "Until 24:00",
        "s59_widget.rectDesc": "Time until 24:00, plus yesterday's photos",
        "s59_widget.inline": "One line above the clock",
        "s59_widget.inlineDesc": "Shots left and time until 24:00",
        "s59_widget.guideTitle": "Add a widget?",
        "s59_widget.guideSub": "Pick one to see it without opening the app",
        "s59_widget.place": "Add on Home Screen",
        "s59_widget.later": "Later · You can do it in Settings",
        "s59_widget.placed": "Widget added",
        "s59_widget.notYet": "You can do it later in Settings › Widgets",
        "s59_widget.tripEmpty": "Trips, camps, events. 23 shots a day, together.",
        "s59_widget.tripCount": "/ {total} · together",
        "s59_live.badgeFilm": "Shooting",
        "s59_live.badgeLastCall": "10 min left",
        "s59_live.badgeOpening": "Almost 9:00",
        "s59_live.badgeOpen": "Opened",
        "s59_live.opened": "Opened · View",
        "s59_share.title": "Post to story",
        "s59_share.waited": "Waited without looking",
        "s59_share.waitedOne": "A shot I waited for",
        "s59_share.saved": "Saved to Photos",
        "s59_share.saveFailed": "Couldn't save",
        "s59_share.saveDenied": "Saving to Photos is off",
        "s59_share.openSettings": "Open Settings",
        "s59_share.noPhoto": "This photo can't be made into a card",
        "s59_share.answer": "The answer",
        "s59_qr.saved": "Saved the print to Photos",
        "s59_qr.message": "Messages",
        "s59_qr.more": "More",
        "s59_icon.title": "Icon",
        "s59_icon.camera": "Take a photo",
        "s59_icon.library": "Library",
        "s59_icon.remove": "Remove photo",
        "s59_icon.recent": "Recent photos",
        "s59_icon.pinch": "Pinch to resize",
        "s59_icon.save": "Use this",
        "s59_iconCam.guide": "Fit your face in the circle",
        "s59_iconCam.hint": "Tap to shoot",
        "s59_iconCam.retake": "Retake",
        "s59_iconCam.use": "Use this photo",
        "s59_onb.progress": "Step {n} of {total}",
        "s59_onb.tagPick": "Pick 3",
        "s59_onb.tagCount": "{n} of {need} picked",
        "s59_onb.tagHeading": "You, in tags.",
        "s59_onb.frHeading": "Invite friends",
        "s59_onb.contacts": "Invite from Contacts",
        "s59_onb.link": "Send link",
        "s59_onb.ntHeading": "We'll ping you at 9:00.",
        "s59_onb.lockSample": "Sample 9:00 Lock Screen. {body}",
        "s60_unlock.count": "Yesterday · 1/{n}",
        "s60_unlock.shake": "Swipe left and right to bring out the color",
        "s60_unlock.keepShaking": "Keep going",
        "s60_unlock.post": "Post",
        "s60_unlock.keep": "Just me",
        "s60_unlock.keptToast": "Kept just for you\nFriends can't see it",
        "s60_join.invitation": "Invitation",
        "s63_camera.tabCamera": "Camera",
        "s63_camera.tabAlbum": "Album",
        "s63_camera.tabAlbumA11y": "Album. {n} new",
        "s63_camera.label": "{code} {name} · Day {day}",
        "s63_camera.labelA11y": "Open the album for {name}. Day {day}",
        "s63_camera.shutterA11y": "Shoot. {n} left",
        "s63_camera.stackA11y": "Today's photos. {n} left. Open the album",
        "s63_camera.flashAuto": "Flash, auto",
        "s63_camera.flashOff": "Flash, off",
        "s63_camera.timerOff": "Self-timer, off",
        "s63_camera.timerOn": "Self-timer, {n} seconds",
        "s63_camera.flip": "Switch camera",
        "s63_camera.night": "Shoot from 9:00",
        "s63_camera.full": "You've used all {n} of today's shots. Shoot again from 9:00 tomorrow",
        "s63_camera.failed": "Couldn't take the shot. Please try again",
        "s63_camera.timerCancel": "Timer stopped",
        "s73_suggest.title": "People you may know",
        "s73_suggest.header": "People you may know · Mutual friends",
        "s73_suggest.more": "{names} and others",
        "s73_suggest.dismissA11y": "Remove {name} from People you may know",
        "s73_suggest.homeA11y": "People you may know. {names}. See in Friends",
        "s110_suggest.heading": "Find friends of friends",
        "s110_suggest.mutualOne": "Friends with {a}",
        "s110_suggest.mutualTwo": "Friends with {a} and {b}",
        "s110_suggest.footnote": "Only people you share a friend with appear here.",
        "s110_suggest.seeAll": "See more in Friends",
        "s110_invite.heading": "Find your friends",
        "s110_invite.sub": "Once you have a friend, people you may know show up here.",
        "s110_invite.search": "Search by @ID",
        "s74_friends.invite": "Invite friends to Lattag",
        "s74_friends.recommended": "Recommended",
        "s74_friends.mutual": "You have mutual friends",
        "s74_friends.more": "Show more",
        "s74_profile.friendsDot": "You have friend requests",
        "s78_friends.emptyGuide": "Find people you know by name, @ID or QR",
        "s78_friends.scanQR": "Scan a QR",
        "s81_dm.entry": "Message",
        "s81_dm.entry.a11y": "Message {name}",
        "s81_dm.unread.a11y": "You have a new message",
        "s81_dm.gone": "You can only message friends",
        "s81_dm.limited": "Too many messages. Wait a moment and try again",
        "s82_chat.photo": "Photo",
        "s82_chat.photo.a11y": "Send a photo",
        "s82_chat.photo.open.a11y": "View full screen",
        "s82_chat.photo.retry.a11y": "Send the photo again",
        "s82_chat.photo.failed": "Couldn't send the photo",
        "s82_chat.photo.rejected": "This photo can't be sent",
        "s82_inbox.messages": "Messages",
        "s82_inbox.profile.a11y": "{name}'s profile",
        "s82_inbox.chat.a11y": "Message from {name}",
        "s86_locked.badge": "Opens when {name} shoots",
        "s86_locked.toast": "Opens when {name} shoots today and posts",
        "s86_locked.a11y": "{name}'s post. Not opened yet",
        "s97_locked.sub": "Shows up here once they shoot today",
        "s87_chat.title": "Chats",
        "s87_chat.tap": "Tap to chat",
        "s87_chat.unread": "Unread",
        "s87_chat.row.a11y": "Chat with {name}",
        "s87_chat.empty.title": "No friends yet",
        "s87_chat.empty.body": "Once you're friends, you can chat here",
        "s87_chat.empty.find": "Find friends",
        "s87_chat.off": "Chat isn't available right now",
        "s87_memories.open": "Memories",
        "s87_memories.months.a11y": "Photos from {month}",
        "s90_menu.a11y": "Menu",
        "s90_menu.open": "Expanded",
        "s90_menu.closed": "Collapsed",
        "push.f.request": "Sent you a friend request",
        "push.f.accepted": "You're now friends",
        "push.f.inviteAccepted": "Joined Lattag. You're now friends",
        "push.f.dm": "Sent you a message",
        "push.f.follow": "Started following you",
        "push.f.tripInvite": "Invited you to a Trip",
        "push.f.post": "Posted a photo",
        "push.f.postVideo": "Posted a video",
        "push.f.postFirstTake": "Posted a First Take",
        "push.f.postFirstTakeVideo": "Posted a First Take video",
        "push.f.comment": "Commented",
        "push.f.deco": "Decorated your photo",
        "s91_notif.friendPost": "Friends' posts",
        "s91_notif.friendPost.sub": "When friends post, and comments",
        "push.comment": "Comment: “{text}”",
        "push.dmPost": "Sent a post",
        "s91_post.share": "Send in chat",
        "s91_post.comments": "Comments",
        "s91_post.comments.a11y": "{count} comments",
        "s91_post.comments.empty": "No comments yet",
        "s91_post.comment.placeholder": "Comment on {name}'s post",
        "s91_post.comment.delete": "Delete",
        "s91_post.comment.failed": "Couldn't send",
        "s91_post.comment.limited": "Please wait a moment",
        "s91_post.share.owner": "Posted this",
        "s91_post.share.sent": "Sent",
        "s91_post.share.send": "Send",
        "s91_post.share.send.a11y": "Send to {name}",
        "s91_post.share.notVisible": "{name} can't see this post",
        "s91_post.unavailable": "Post unavailable",
        "s91_post.chat.preview": "Post",
        "s91_post.from": "{name}'s post",
        "s91_post.music.play.a11y": "Play {song}",
        "s91_post.music.stop.a11y": "Stop {song}",
        "s91_post.music.unavailable": "Can't play this song",
        "s91_post.zoom.a11y": "Enlarge",
        "s91_post.viewer.close": "Close",
        "s109_deco.action": "Decorate",
        "s109_deco.done": "Done",
        "s109_deco.cancel": "Cancel",
        "s109_deco.undo": "Undo",
        "s109_deco.stamps": "Stamps",
        "s109_deco.text": "Text",
        "s109_deco.pen": "Pen",
        "s109_deco.pen.hint": "Draw on the photo",
        "s109_deco.text.placeholder": "Say something",
        "s109_deco.text.add": "Stick",
        "s109_deco.text.style.pen": "Pen",
        "s109_deco.text.style.sticker": "Sticker",
        "s109_deco.left": "{count} left",
        "s109_deco.mineFull": "Up to 3 per photo",
        "s109_deco.full": "This photo is full",
        "s109_deco.trash": "Drop here to remove",
        "s109_deco.sent": "Decorated",
        "s109_deco.failed": "Couldn't send",
        "s109_deco.limited": "Wait a moment and try again",
        "s109_deco.gone": "This post is no longer available",
        "s109_deco.by": "by {name}",
        "s109_deco.remove": "Remove",
        "s109_deco.removed": "Removed",
        "s109_deco.discard.title": "Discard your decorations?",
        "s109_deco.discard.ok": "Discard",
        "s109_deco.discard.keep": "Keep editing",
        "s109_deco.pieces.a11y": "{count} decorations",
        "s109_deco.hold.a11y": "Press and hold to see the photo and tags",
        "s109_deco.piece.a11y": "{what} by {name}",
        "s109_deco.color.a11y": "Use {color}",
        "s109_deco.color.lime": "Lime",
        "s109_deco.color.pink": "Pink",
        "s109_deco.color.sky": "Sky",
        "s109_deco.color.sun": "Yellow",
        "s109_deco.color.white": "White",
        "s109_stamp.heart": "Heart",
        "s109_stamp.burst": "Burst",
        "s109_stamp.saiko": "BEST",
        "s109_stamp.emo": "EMO",
        "s109_stamp.wakaru": "SAME",
        "s109_stamp.matteta": "FINALLY",
        "s109_stamp.tape": "Tape",
        "s109_stamp.date": "Date",
        "s109_stamp.sparkle": "Sparkle",
        "s109_stamp.arrow": "Arrow",
        "s109_stamp.circle": "Circle",
        "s109_stamp.star": "Star",
        "s92_grid.title": "Everyone's posts",
        "s92_grid.pull": "Pull for everyone's posts",
        "s92_grid.release": "Release to open",
        "s92_grid.search": "Search name or @ID",
        "s92_grid.empty": "No posts yet",
        "s92_grid.nomatch": "No matches",
        "s92_grid.open.a11y": "See everyone's posts",
        "s92_grid.close": "Close",
        "s92_grid.shots.a11y": "{count} shots",
        "s92_today.title": "Today's photo",
        "s92_today.none": "No photo yet today",
        "s92_today.open.a11y": "See {name}'s photo today",
        "s92_today.shoot": "Shoot",
        "s91_dm.unsend": "Unsend",
        "s91_dm.copy": "Copy",
        "s91_dm.unsent.me": "You unsent a message",
        "s91_dm.unsent.them": "{name} unsent a message",
        "s91_dm.unsend.failed": "Couldn't unsend",
        "s95_teaser.post": "Post to story",
        "s95_teaser.posted": "Posted",
        "s95_teaser.undo": "Remove",
        "s95_teaser.note": "Shows in your friends' row. Gone at 9:00",
        "s95_teaser.failed": "Couldn't post. Try again",
        "s95_teaser.notReady": "You can post once the photo is sent",
        "s95_teaser.copyLink": "Copy link",
        "s95_teaser.copied": "Link copied",
        "s95_story.me": "You",
        "s95_story.teaser.a11y": "{name}'s teaser. Opens at 9:00",
        "s96_post.cta": "Post",
        "s96_post.private": "Keep it private",
        "s96_post.stop": "Unpost",
        "s96_post.hint": "Posting shows it on {friend}'s Home",
        "s96_post.done": "Posted to {friend}'s Home",
        "s96_post.removed": "Removed from {friend}'s Home",
        "s96_teaser.stop": "Remove teaser",
        "s96_teaser.stopped": "Teaser removed",
        "s96_teaser.left": "{time} left",
        "s96_edit.pick": "Choose photo",
        "s96_edit.cover.failed": "Couldn't upload the cover. Try again",
        "s96_edit.photo.a11y": "Change profile photo",
        "s98_caption.a11y": "Add a caption",
        "s98_caption.on": "Caption: {text}",
        "s98_caption.title": "Caption",
        "s98_caption.placeholder": "How's it going?",
        "s98_caption.note": "Friends see it before it opens",
        "s98_caption.done": "Done",
        "s98_caption.clear": "Remove caption",
        "activity.title": "Activity",
        "activity.requests.line": "{names} sent you a friend request.",
        "activity.requests.a11y": "See friend requests",
        "activity.friend": "You and {name} are now friends.",
        "activity.follow": "{name} followed you.",
        "activity.chat": "{name} sent you a message.",
        "activity.tripInvite": "{name} invited you to \"{trip}\".",
        "activity.tripJoined": "You joined \"{name}\".",
        "activity.section.today": "Today",
        "activity.section.week": "Last 7 days",
        "activity.section.older": "Earlier",
        "activity.ago.yesterday": "Yesterday",
        "activity.ago.dayBefore": "2 days ago",
        "activity.namesSep": ", ",
        "s104_memories.forever": "Your photos stay here, always",
        "s104_memories.today": "Today",
        "s104_memories.yesterday": "Yesterday",
        "s104_viewer.share": "Share",
        "s104_viewer.save": "Save",
        "s104_viewer.delete": "Delete",
        "s104_viewer.saved": "Saved",
        "s104_viewer.saveFailed": "Couldn't save",
        "s104_viewer.deleteTitle": "Delete this photo?",
        "s104_viewer.deleteBody": "It will be removed from Memories. This can't be undone.",
        "s104_viewer.cancel": "Cancel",
        "s104_viewer.photoA11y": "Photo from {time}",
        "s104_viewer.zoomA11y": "Zoom in",
        "s116a_viewer.info": "Info",
        "s116a_viewer.opened": "Opened at 9:00 the morning after",
        "s116a_viewer.onlyYou": "Only you can see this",
        "s116a_viewer.placeA11y": "Place",
        "s116a_viewer.musicA11y": "Music",
        "s116a_viewer.tagsA11y": "Tags",
        "s116a_viewer.swipeA11y": "Swipe left or right for other photos",
        "s116a_memories.recent": "Recent",
        "s114_about.kicker": "Notice",
        "s114_about.title": "About Lattag",
        "s114_about.line": "Lattag, in one video.",
        "s114_about.watch": "Watch the video",
        "s116_zero.title": "Find your people",
        "s116_zero.sub": "Your friends' First Takes, every morning from 9:00.",
        "s116_zero.inviteSub": "Send with LINE, a link, or QR",
        "s116_zero.everyone": "People on Lattag",
        "s116_zero.empty": "No one else is here yet",
        "s116_zero.emptySub": "Friends you invite will show up here.",
        "s116_zero.footnote": "Only people with “Findable by name” turned on appear here.",
        "s116_zero.hide": "Hide",
        "s117_take.introLine": "No retakes. The moment, as it is.",
        "s117_faq.q": "What's a First Take?",
        "s117_faq.a": "Your first shot of the day is the First Take. The viewfinder stays dark, so you shoot without looking, and there are no retakes. It opens at 9:00 tomorrow, together with your friends' First Takes. From the second shot on, it's the usual camera.",
        "s117_invite.ogDesc": "First Take. Shoot the first photo of your day without looking. It opens at 9:00 tomorrow, together.",
        "s118_prompt.chip": "Shoot the prompt",
        "s118_prompt.chipOnA11y": "Shoot the prompt. On. It shows next to your friends' answers tomorrow",
        "s118_prompt.section": "Yesterday's prompt",
        "s118_sync.label": "Sync",
        "s118_sync.line": "You and {name} shot at almost the same time",
        "s118_sync.you": "You",
        "s118_morning.withPrompt": "It's 9:00. Yesterday's First Take is open. Today's prompt: “{prompt}”.",
        "s118_ft.label": "First Take · {time}",
        "s118_ft.finderLabel": "First Take",
        "s118_ft.finderLine": "Shoot your first photo of the day without looking.\nIt opens at 9:00 tomorrow, with everyone's.",
        "s118_ft.finderA11y": "First Take. Your first photo of the day is taken without looking through the viewfinder. It opens at 9:00 tomorrow, together with your friends'",
        "s118_ft.latentLine": "Opens at 9:00 tomorrow",
        "s118_ft.latentA11y": "First Take taken at {time}. Hidden until 9:00 tomorrow",
        "s118_ft.revealTitle": "Yesterday's First Takes",
        "s118_ft.revealNext": "Next",
        "s118_ft.revealDone": "Done",
        "s118_ft.revealA11y": "{name}, {label}",
        "s118_ft.notifTitle": "Yesterday's First Take is open",
        "s118p_lock.ownName": "Your yesterday",
        "s118p_lock.ownTitle": "Shoot to view",
        "s118p_lock.ownBody": "Take one photo today to open one from yesterday.",
        "s118p_lock.ownButton": "Take today's photo",
        "s118p_lock.nightTitle": "You can shoot from 9:00",
        "s118p_lock.nightBody": "Shoot to open yesterday's photos.",
        "s118p_lock.ownA11y": "Your photo from yesterday. Not open yet",
        "s118p_post.comments": "View comments",
    ]

    /// いまの 言語の 文(英語なら tableEN、無ければ 日本語、それも 無ければ キー)
    static func raw(_ key: String, english: Bool = LTLang.isEnglish) -> String {
        (english ? tableEN[key] : nil) ?? table[key] ?? key
    }

    /// 表の 文に 値を 1回で 差しこむ(値の 中の {…} は そのまま)
    static func text(_ key: String, _ values: [String: String] = [:], english: Bool = LTLang.isEnglish) -> String {
        let s = raw(key, english: english)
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

    /// 友達
    static var wordFriend: String { text("word.friend") }
    /// 追加
    static var actionRequest: String { text("action.request") }
    /// リクエスト済み
    static var actionRequested: String { text("action.requested") }
    /// 追加
    static var actionApprove: String { text("action.approve") }
    /// 断る
    static var actionDecline: String { text("action.decline") }
    /// {name}と友達になりました
    static func friendBecame(name: String) -> String { text("friend.became", ["name": name]) }
    /// 友達リクエスト
    static var friendRequests: String { text("friend.requests") }
    /// 今、友達リクエストはありません
    static var friendRequestsEmpty: String { text("friend.requests.empty") }
    /// 友達リクエストが届いています
    static var friendRequestReceived: String { text("friend.request.received") }
    /// リクエスト・{ago}
    static func friendRequestSub(ago: String) -> String { text("friend.request.sub", ["ago": ago]) }
    /// {name}のリクエストを断る
    static func friendRequestDeclineA11y(name: String) -> String { text("friend.request.decline.a11y", ["name": name]) }
    /// リクエストを取り消しますか
    static var friendRequestCancelTitle: String { text("friend.request.cancel.title") }
    /// 取り消す
    static var friendRequestCancelButton: String { text("friend.request.cancel.button") }
    /// このIDの人はいません。招待リンクを送りましょう
    static var friendSearchNotFound: String { text("friend.search.notFound") }
    /// 名前か@IDで探す
    static var friendSearchPlaceholder: String { text("friend.search.placeholder") }
    /// 名前で出ない人も、@IDを全部入れると出ます
    static var friendSearchNote: String { text("friend.search.note") }
    /// 見つかりませんでした。招待リンクを送りましょう
    static var friendSearchNoMatch: String { text("friend.search.noMatch") }
    /// 英数字は2字から探せます
    static var friendSearchTooShort: String { text("friend.search.tooShort") }
    /// 名前で見つかる
    static var searchFindByName: String { text("search.findByName") }
    /// オフでも、@IDを全部入れると見つかります
    static var searchFindByNameSub: String { text("search.findByNameSub") }
    /// 友達になりました・メッセージは7日で消えます
    static var friendDmStarted: String { text("friend.dm.started") }
    /// 友達になりました・7日で消えます
    static var friendDmStartedShort: String { text("friend.dm.started.short") }
    /// Lattag
    static var pushTitle: String { text("push.title") }
    /// {name}から友達リクエストが届きました
    static func pushRequest(name: String) -> String { text("push.request", ["name": name]) }
    /// {name}がLattagに来ました。友達になりました
    static func pushInviteAccepted(name: String) -> String { text("push.inviteAccepted", ["name": name]) }
    /// {name}からメッセージ
    static func pushDm(name: String) -> String { text("push.dm", ["name": name]) }
    /// 写真
    static var pushDmPhoto: String { text("push.dmPhoto") }
    /// {name}にフォローされました
    static func pushFollow(name: String) -> String { text("push.follow", ["name": name]) }
    /// {name}からTripに招待されました
    static func pushTripInvite(name: String) -> String { text("push.tripInvite", ["name": name]) }
    /// 夜の間に届いたお知らせがあります
    static var s52PushNightDigest: String { text("s52_push.nightDigest") }
    /// ホームへ
    static var navHome: String { text("nav.home") }
    /// 9:00に開く
    static var tripRoomOpensAt: String { text("trip.room.opensAt") }
    /// 友達がいなくても、作れます。QRやリンクで招待するのは、発券の後です。
    static var tripNewNoFriends: String { text("trip.new.noFriends") }
    /// 友達に招待を送れませんでした。リンクで追加してください
    static var tripNewInvitesFailed: String { text("trip.new.invitesFailed") }
    /// このTripは、⏎終わりました。
    static var tripEndedTitle: String { text("trip.ended.title") }
    /// 旅行の写真を、みんなで撮る
    static var tripEmptyTitle: String { text("trip.empty.title") }
    /// 1日{n}枚、みんなで撮って朝9:00に開く。
    static func tripEmptyLine(n: String) -> String { text("trip.empty.line", ["n": n]) }
    /// Tripを作る
    static var tripEmptyCreate: String { text("trip.empty.create") }
    /// QRかリンクで参加
    static var tripEmptyJoin: String { text("trip.empty.join") }
    /// QRを読む
    static var tripEmptyJoinQR: String { text("trip.empty.joinQR") }
    /// QRを読んでTripに参加
    static var tripEmptyJoinQRA11y: String { text("trip.empty.joinQRA11y") }
    /// リンク・KEY
    static var tripEmptyJoinLink: String { text("trip.empty.joinLink") }
    /// リンクかKEYでTripに参加
    static var tripEmptyJoinLinkA11y: String { text("trip.empty.joinLinkA11y") }
    /// Go
    static var tripEmptyHeadingLead: String { text("trip.empty.heading.lead") }
    /// somewhere.
    static var tripEmptyHeadingEm: String { text("trip.empty.heading.em") }
    /// タップして発券
    static var tripEmptyTap: String { text("trip.empty.tap") }
    /// 1日の枚数
    static var tripEmptyPerDay: String { text("trip.empty.perDay") }
    /// 開く
    static var tripEmptyOpens: String { text("trip.empty.opens") }
    /// 『{name}』から抜けました
    static func tripLeftToast(name: String) -> String { text("trip.left.toast", ["name": name]) }
    /// 『{name}』を終わりました
    static func tripEndedToast(name: String) -> String { text("trip.ended.toast", ["name": name]) }
    /// 『{name}』から抜けられませんでした。もう一度試してください
    static func tripLeaveFailed(name: String) -> String { text("trip.leave.failed", ["name": name]) }
    /// 『{name}』を終われませんでした。もう一度試してください
    static func tripEndFailed(name: String) -> String { text("trip.end.failed", ["name": name]) }
    /// このTripのチャットの通知
    static var tripChatNotifyRow: String { text("trip.chat.notify.row") }
    /// 友達を載せよう
    static var tripBoardingTitle: String { text("trip.boarding.title") }
    /// アプリがない人も、リンクでパスが見えてそのまま入れます
    static var tripBoardingLinkNote: String { text("trip.boarding.linkNote") }
    /// これから
    static var s58HubUpcoming: String { text("s58_hub.upcoming") }
    /// 終わったTrip
    static var s58HubEnded: String { text("s58_hub.ended") }
    /// Recapができています
    static var s58HubRecapReady: String { text("s58_hub.recapReady") }
    /// {day}日目に開いた{n}枚
    static func s58HubOpened(day: String, n: String) -> String { text("s58_hub.opened", ["day": day, "n": n]) }
    /// まだ開いた写真はありません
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
    /// 今日
    static var s58PassToday: String { text("s58_pass.today") }
    /// {name}のQRを開く
    static func s58PassQrA11y(name: String) -> String { text("s58_pass.qrA11y", ["name": name]) }
    /// みんなの写真が開くまで
    static var s58PassUntil: String { text("s58_pass.until") }
    /// 明日の
    static var s58PassTomorrow: String { text("s58_pass.tomorrow") }
    /// 出発まで
    static var s58PassDepartIn: String { text("s58_pass.departIn") }
    /// 始まる日
    static var s58PassStartDay: String { text("s58_pass.startDay") }
    /// 旅のフィルム
    static var s58PassFilm: String { text("s58_pass.film") }
    /// 全部開いた
    static var s58PassAllOpened: String { text("s58_pass.allOpened") }
    /// {place}で新しいTripを作る
    static func s58EmptyChipA11y(place: String) -> String { text("s58_empty.chipA11y", ["place": place]) }
    /// 設定
    static var s58RoomMenuSettings: String { text("s58_room.menu.settings") }
    /// メンバーを追加
    static var s58RoomMenuInvite: String { text("s58_room.menu.invite") }
    /// Recapを見る
    static var s58RoomMenuRecap: String { text("s58_room.menu.recap") }
    /// Tripを抜ける
    static var s58RoomMenuLeave: String { text("s58_room.menu.leave") }
    /// メニュー
    static var s58RoomMenuA11y: String { text("s58_room.menu.a11y") }
    /// トーク
    static var s58RoomChatTitle: String { text("s58_room.chat.title") }
    /// 最初の一言を送る
    static var s58RoomChatEmpty: String { text("s58_room.chat.empty") }
    /// トークを開く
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
    /// 写真を選ぶ
    static var s58SettingsPickPhoto: String { text("s58_settings.pickPhoto") }
    /// Tripの名前
    static var s58SettingsNamePlaceholder: String { text("s58_settings.namePlaceholder") }
    /// 日にちを入れる
    static var s58SettingsAddDates: String { text("s58_settings.addDates") }
    /// 始まり
    static var s58SettingsStart: String { text("s58_settings.start") }
    /// 終わり
    static var s58SettingsEnd: String { text("s58_settings.end") }
    /// 招待
    static var s58SettingsInvite: String { text("s58_settings.invite") }
    /// Tripを抜ける
    static var s58SettingsLeave: String { text("s58_settings.leave") }
    /// あなただけ
    static var s58SettingsLeaveSub: String { text("s58_settings.leaveSub") }
    /// Tripを終わる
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
    /// 開く
    static var s58GateOpens: String { text("s58_gate.opens") }
    /// 前
    static var s58GateFront: String { text("s58_gate.front") }
    /// ラストコール
    static var notifLastCallTitle: String { text("notif.lastCall.title") }
    /// あと10分。今日の1枚を撮ろう
    static var notifLastCallBody: String { text("notif.lastCall.body") }
    /// あと10分。撮ると、昨日の1枚が開く
    static var notifLastCallBodyYesterday: String { text("notif.lastCall.bodyYesterday") }
    /// 朝9:00
    static var notifSettingMorningTitle: String { text("notif.setting.morning.title") }
    /// 昨日撮った日だけ
    static var notifSettingMorningSub: String { text("notif.setting.morning.sub") }
    /// 23:50・今日まだ撮っていない日だけ
    static var notifSettingLastCallSub: String { text("notif.setting.lastCall.sub") }
    /// 相手も追加したら知らせます
    static var notifAskFriendLine: String { text("notif.ask.friend.line") }
    /// 友達リクエスト・Tripの招待
    static var notifAskFriendSub: String { text("notif.ask.friend.sub") }
    /// みんなが撮ったら知らせます
    static var notifAskTripLine: String { text("notif.ask.trip.line") }
    /// Tripのチャット・9:00に開いた
    static var notifAskTripSub: String { text("notif.ask.trip.sub") }
    /// 招待した人が来たら知らせます
    static var notifAskInviteLine: String { text("notif.ask.invite.line") }
    /// 来た時と、友達リクエスト
    static var notifAskInviteSub: String { text("notif.ask.invite.sub") }
    /// 送りました。来たら知らせます
    static var inviteSentToast: String { text("invite.sent.toast") }
    /// 設定からいつでもオンにできます
    static var notifDeniedHint: String { text("notif.denied.hint") }
    /// 今日の1枚は、明日の9:00から、撮ると開く
    static var onboardingFinishFirstShot: String { text("onboarding.finish.firstShot") }
    /// 入れたら、このリンクをもう一度押してね。貼り付けでも開きます
    static var invitePageStoreHint: String { text("invite.page.storeHint") }
    /// 招待されて、来ましたか?
    static var invitePasteTitle: String { text("invite.paste.title") }
    /// 朝の9:00と夜のラストコール、友達とTripのこと
    static var onboardingNotifySub: String { text("onboarding.notify.sub") }
    /// 9:00から撮れる
    static var filmSubNight: String { text("film.sub.night") }
    /// 24:00まで、あと3枚撮れる
    static var filmSubZero: String { text("film.sub.zero") }
    /// 撮ると開く・24:00まで
    static var filmSubWaiting: String { text("film.sub.waiting") }
    /// 今日撮れるのは、あと
    static var filmLeadZero: String { text("film.lead.zero") }
    /// 9:00まで
    static var filmLeadShot: String { text("film.lead.shot") }
    /// 9:00まで
    static var filmLeadNight: String { text("film.lead.night") }
    /// 撮る
    static var filmEmptyShoot: String { text("film.empty.shoot") }
    /// 撮る
    static var tagShoot: String { text("tag.shoot") }
    /// 撮る
    static var tagShootA11y: String { text("tag.shoot.a11y") }
    /// 付けずに撮る
    static var tagShootBare: String { text("tag.shoot.bare") }
    /// タグを付けずに撮る
    static var tagShootBareA11y: String { text("tag.shoot.bare.a11y") }
    /// 今人気
    static var tagPopular: String { text("tag.popular") }
    /// さっきと同じ
    static var s64TagSame: String { text("s64_tag.same") }
    /// 曲を付ける
    static var s64TagMusicA11y: String { text("s64_tag.music.a11y") }
    /// 曲。{title}
    static func s64TagMusicOn(title: String) -> String { text("s64_tag.music.on", ["title": title]) }
    /// 場所を付ける
    static var s64TagPlaceA11y: String { text("s64_tag.place.a11y") }
    /// 場所。{place}
    static func s64TagPlaceOn(place: String) -> String { text("s64_tag.place.on", ["place": place]) }
    /// 位置情報を使う
    static var s64PlaceAllow: String { text("s64_place.allow") }
    /// 設定で位置情報をオンにする
    static var s64PlaceSettings: String { text("s64_place.settings") }
    /// もう一度探す
    static var s64PlaceRetry: String { text("s64_place.retry") }
    /// {n}枚目。まだ撮っていない
    static func filmEmptyA11y(n: String) -> String { text("film.empty.a11y", ["n": n]) }
    /// 今日のフィルム、全部撮った
    static var filmDoneTitle: String { text("film.done.title") }
    /// 明日の9:00から、1枚撮るたびに1枚開く
    static var filmDoneAfter: String { text("film.done.after") }
    /// 投稿した写真から、3枚まで
    static var emptyPinnedLine: String { text("empty.pinned.line") }
    /// まだ、ピンした写真はありません
    static var emptyPinnedFriend: String { text("empty.pinned.friend") }
    /// {n}枚目。空いています
    static func emptySlotA11y(n: String) -> String { text("empty.slot.a11y", ["n": n]) }
    /// あと{time}
    static func timeLeft(time: String) -> String { text("time.left", ["time": time]) }
    /// 明日の9:00から、撮ると開く
    static var filmSubShot: String { text("film.sub.shot") }
    /// 明日撮ると開く
    static var filmSubShotShort: String { text("film.sub.shot.short") }
    /// 明日の9:00から、1枚撮るたびに1枚開く
    static var s54RuleOpen: String { text("s54_rule.open") }
    /// 撮ると開く
    static var s54RuleShort: String { text("s54_rule.short") }
    /// 友達の写真は、投稿した時から見られる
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
    /// 9:00から、⏎1枚撮るたびに1枚開く
    static var nightLeadShot: String { text("night.lead.shot") }
    /// 昨日の{count}枚が待ってる・撮ると開く
    static func filmSubWaitingCount(count: String) -> String { text("film.sub.waitingCount", ["count": count]) }
    /// 1枚撮ると開く
    static var notYetShoot: String { text("notYet.shoot") }
    /// 9:00から、撮ると開く
    static var notYetDevelop: String { text("notYet.develop") }
    /// 今日のうちに友達になると、この1枚が見られる
    static var revealNoFriendsLine: String { text("reveal.noFriends.line") }
    /// 見せたい人を招待する
    static var revealNoFriendsInvite: String { text("reveal.noFriends.invite") }
    /// どの1枚が開くかは、開くまで分からない
    static var revealRandomFirst: String { text("reveal.random.first") }
    /// あと{n}枚は、今日撮るたびに開く
    static func s54RevealRest(n: String) -> String { text("s54_reveal.rest", ["n": n]) }
    /// 昨日の写真は、これで全部
    static var s54RevealAllDone: String { text("s54_reveal.allDone") }
    /// 写真。明日の9:00から、撮ると開く
    static var s54LandingPhotoA11y: String { text("s54_landing.photo.a11y") }
    /// 動画。明日の9:00から、撮ると開く
    static var s54LandingVideoA11y: String { text("s54_landing.video.a11y") }
    /// 撮った写真は、ここに入ります
    static var s54DevelopingEmpty: String { text("s54_developing.empty") }
    /// {time}に撮った写真。明日の9:00から、撮ると開く
    static func s54DevelopingA11y(time: String) -> String { text("s54_developing.a11y", ["time": time]) }
    /// 明日の9:00
    static var s54DevelopingEnd: String { text("s54_developing.end") }
    /// 今日の写真は、明日の9:00から撮ると開く
    static var s54WidgetToday: String { text("s54_widget.today") }
    /// 昨日は9:00から、撮ると開く
    static var s54LiveYesterday: String { text("s54_live.yesterday") }
    /// 昨日の写真
    static var s54WidgetYesterdayLine: String { text("s54_widget.yesterdayLine") }
    /// 友達が投稿した、昨日の写真
    static var s54WidgetYesterdayDesc: String { text("s54_widget.yesterdayDesc") }
    /// {name}の「昨日」が届いています。友達になると、{name}が投稿した写真が見られます。
    static func s54ShareFriend(name: String) -> String { text("s54_share.friend", ["name": name]) }
    /// 撮った1枚を、次の日に見せ合おう
    static var s54ShareStory: String { text("s54_share.story") }
    /// 昨日の写真は、9:00から撮ると開く
    static var s54LiveYesterdayA11y: String { text("s54_live.yesterday.a11y") }
    /// {day}に撮った
    static func s54TeaserShotDay(day: String) -> String { text("s54_teaser.shotDay", ["day": day]) }
    /// 開くのは
    static var s54TeaserOpens: String { text("s54_teaser.opens") }
    /// 形
    static var s54TeaserKind: String { text("s54_teaser.kind") }
    /// Hide
    static var s54TeaserSealed: String { text("s54_teaser.sealed") }
    /// Guess
    static var s54TeaserGuess: String { text("s54_teaser.guess") }
    /// 明日の9:00から、答え合わせ
    static var s54TeaserGuessAnswer: String { text("s54_teaser.guess.answer") }
    /// 今は撮れません。9:00から撮れます
    static var s54ApiLightsOff: String { text("s54_api.lightsOff") }
    /// 9:00を過ぎてから、撮ると開きます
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
    /// 昨日の{count}枚が待ってる
    static func morningLead(count: String) -> String { text("morning.lead", ["count": count]) }
    /// 今日1枚撮るたびに、昨日の1枚が開く
    static var morningSub: String { text("morning.sub") }
    /// 24:00を過ぎると、投稿しなかった写真は自分だけに、開かなかった写真は消えます
    static var revealPostRule: String { text("reveal.postRule") }
    /// 撮った写真は、明日の9:00から、1枚撮るたびに1枚開きます。それまで、誰も見られません。明日の24:00までに開かなかった写真は消え、投稿しなかった写真は自分だけになります。見ないで待った時間も、その写真の一部になります。
    static var faqWaitA: String { text("faq.wait.a") }
    /// 今日は、ここまで
    static var cameraDeniedUsedTitle: String { text("camera.denied.used.title") }
    /// 3枚、撮りました
    static var cameraDeniedUsedDetail: String { text("camera.denied.used.detail") }
    /// 今日は、ここまで。明日の9:00から、また3枚撮れる
    static var cameraDeniedUsedSpoken: String { text("camera.denied.used.spoken") }
    /// おやすみの時間
    static var cameraDeniedNightTitle: String { text("camera.denied.night.title") }
    /// 9:00から、今日の3枚が撮れる
    static var cameraDeniedNightDetail: String { text("camera.denied.night.detail") }
    /// おやすみの時間。9:00から、今日の3枚が撮れる
    static var cameraDeniedNightSpoken: String { text("camera.denied.night.spoken") }
    /// 電波が戻ったら開きます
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
    /// 読み込み中
    static var a11yLoading: String { text("a11y.loading") }
    /// あと{time}
    static func a11yRemaining(time: String) -> String { text("a11y.remaining", ["time": time]) }
    /// 今日撮った写真を見る
    static var a11yFilmHintDevelop: String { text("a11y.film.hint.develop") }
    /// 残り時間と、撮るボタンを開く
    static var a11yFilmHintSheet: String { text("a11y.film.hint.sheet") }
    /// 残り時間を開く
    static var a11yFilmHintNight: String { text("a11y.film.hint.night") }
    /// まだ開いていません
    static var a11yPhotoLocked: String { text("a11y.photo.locked") }
    /// 友達が探す時に使う・14日ごとに変えられる
    static var handleHint: String { text("handle.hint") }
    /// 電波を確かめて、もう一度
    static var handleOffline: String { text("handle.offline") }
    /// 通知はまだ決めていません
    static var notifUndecided: String { text("notif.undecided") }
    /// オンにすると、友達リクエストやTripの招待をすぐ受け取れます
    static var notifPermissionBody: String { text("notif.permission.body") }
    /// 元に戻す
    static var actionUndo: String { text("action.undo") }
    /// 始める
    static var actionStart: String { text("action.start") }
    /// 閉じる
    static var actionClose: String { text("action.close") }
    /// もう一度
    static var actionRetry: String { text("action.retry") }
    /// @IDで探す
    static var actionSearchByID: String { text("action.searchByID") }
    /// 相手には知らされません
    static var friendRequestDeclineNote: String { text("friend.request.decline.note") }
    /// {name}のリクエストを断りました。相手には知らされません
    static func friendRequestDeclineUndoA11y(name: String) -> String { text("friend.request.decline.undo.a11y", ["name": name]) }
    /// 友達になる
    static var inviteLinkJoin: String { text("invite.link.join") }
    /// 追加すると相手にリクエストが届きます。相手も追加したら友達です
    static var inviteLinkHowDirect: String { text("invite.link.how.direct") }
    /// 追加すると、{name}にリクエストが届きます。⏎{name}も追加したら友達です
    static func inviteLinkHowStory(name: String) -> String { text("invite.link.how.story", ["name": name]) }
    /// {name}にリクエストを送りました
    static func inviteLinkRequested(name: String) -> String { text("invite.link.requested", ["name": name]) }
    /// 相手も追加すると友達になります
    static var inviteLinkRequestedSub: String { text("invite.link.requested.sub") }
    /// このリンクは使えません
    static var inviteLinkUnusable: String { text("invite.link.unusable") }
    /// これはあなたのリンクです
    static var inviteLinkOwn: String { text("invite.link.own") }
    /// しばらくしてから、もう一度
    static var inviteLinkLimited: String { text("invite.link.limited") }
    /// つながりませんでした
    static var inviteLinkFailed: String { text("invite.link.failed") }
    /// {name}の写真は、投稿した時から見られる
    static func joinedLine(name: String) -> String { text("joined.line", ["name": name]) }
    /// 友達になりました
    static var friendBecameShort: String { text("friend.became.short") }
    /// {name}からの招待です。アプリで追加して、{name}も追加したら友達です
    static func invitePageDirect(name: String) -> String { text("invite.page.direct", ["name": name]) }
    /// App Storeで入手
    static var invitePageGet: String { text("invite.page.get") }
    /// App Storeで入手(準備中)
    static var invitePageGetSoon: String { text("invite.page.getSoon") }
    /// アプリで開く
    static var invitePageOpen: String { text("invite.page.open") }
    /// Lattagは、その日の最初の1枚「First Take」を見ずに撮って、次の日の9:00に友達と一緒に開く写真のSNSです
    static var invitePageAbout: String { text("invite.page.about") }
    /// もう一度送ってもらうか、アプリで相手の@IDを探してください
    static var invitePageUnusableSub: String { text("invite.page.unusable.sub") }
    /// アプリで@IDを探す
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
    /// 詳しく(書かなくてもよい)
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
    /// お互いに、投稿が見えなくなります。設定から元に戻せます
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
    /// 読み込めませんでした
    static var s50BlockedLoadFailed: String { text("s50_blocked.loadFailed") }
    /// 解除
    static var s50BlockedUnblock: String { text("s50_blocked.unblock") }
    /// {name}のブロックを解除
    static func s50BlockedUnblockA11y(name: String) -> String { text("s50_blocked.unblockA11y", ["name": name]) }
    /// {name}のブロックを解除しますか
    static func s50BlockedConfirmTitle(name: String) -> String { text("s50_blocked.confirmTitle", ["name": name]) }
    /// 友達には自動で戻りません。戻る時は、もう一度追加します
    static var s50BlockedConfirmBody: String { text("s50_blocked.confirmBody") }
    /// {name}のブロックを解除しました
    static func s50BlockedUnblocked(name: String) -> String { text("s50_blocked.unblocked", ["name": name]) }
    /// 解除できませんでした
    static var s50BlockedFailed: String { text("s50_blocked.failed") }
    /// 誰か
    static var s50BlockedSomeone: String { text("s50_blocked.someone") }
    /// 問い合わせ
    static var s50ContactRow: String { text("s50_contact.row") }
    /// 不具合や気づいたことを送る
    static var s50ContactRowSub: String { text("s50_contact.rowSub") }
    /// 問い合わせ
    static var s50ContactTitle: String { text("s50_contact.title") }
    /// 運営が読みます。一人ずつの返事はできないことがあります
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
    /// できるだけ詳しく書いてください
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
    /// 18歳以上と確かめられるまで、公開にできません。生まれた年を間違えた時は、設定の問い合わせから知らせてください
    static var s50AgeUnder: String { text("s50_age.under") }
    /// 最後に、Appleでもう一度たしかめます
    static var s50DeleteAppleNote: String { text("s50_delete.appleNote") }
    /// 削除できませんでした。通信を確かめて、もう一度お試しください
    static var s50DeleteFailed: String { text("s50_delete.failed") }
    /// Appleで確かめられませんでした。もう一度お試しください
    static var s50DeleteAppleCancelled: String { text("s50_delete.appleCancelled") }
    /// Appleとの連携を外せませんでした。もう一度長押しすると、連携だけ残して削除します。連携は、iPhoneの設定の「Appleでサインイン」から外せます
    static var s50DeleteRevokeFailed: String { text("s50_delete.revokeFailed") }
    /// 削除が途中で止まりました。もう一度長押しすると、残りを消します
    static var s50DeleteFailedRetry: String { text("s50_delete.failedRetry") }
    /// 見た人は名前とアイコンを見て追加できます。あなたが追加するまで、写真は見えません
    static var inviteStorySheetNote: String { text("invite.story.sheetNote") }
    /// {name}からの招待
    static func onboardingInviteFrom(name: String) -> String { text("onboarding.invite.from", ["name": name]) }
    /// LINEで送る
    static var onboardingInviteLine: String { text("onboarding.invite.line") }
    /// アイコンの写真を選ぶ
    static var onboardingNameIconPick: String { text("onboarding.name.iconPick") }
    /// Appleでつなぎ直す
    static var reconnectTitle: String { text("reconnect.title") }
    /// つなぐまで、友達と通知が使えません
    static var reconnectLead: String { text("reconnect.lead") }
    /// これまでの写真と友達は、そのままです
    static var reconnectKeep: String { text("reconnect.keep") }
    /// あとで
    static var reconnectLater: String { text("reconnect.later") }
    /// 違うApple IDです。いつものApple IDで選んでください
    static var reconnectErrorMismatch: String { text("reconnect.error.mismatch") }
    /// つなげませんでした。あとでもう一度試してください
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
    /// 左右にスワイプしても切り替わります
    static var captureModeA11yHint: String { text("capture.mode.a11y.hint") }
    /// 長押しで撮る・撮り直しなし
    static var captureHintPhoto: String { text("capture.hint.photo") }
    /// 押している間、録画・10秒まで
    static var captureHintVideo: String { text("capture.hint.video") }
    /// 離すと止まる
    static var captureHintRecording: String { text("capture.hint.recording") }
    /// もうすぐ10秒
    static var captureHintLate: String { text("capture.hint.late") }
    /// 今日は、ここまで
    static var captureHintDone: String { text("capture.hint.done") }
    /// 押している間、録画。10秒まで
    static var captureShutterVideoA11y: String { text("capture.shutter.video.a11y") }
    /// 録画を止める
    static var captureShutterRecordingA11y: String { text("capture.shutter.recording.a11y") }
    /// Open it
    static var zeroHeadingLead: String { text("zero.heading.lead") }
    /// together.
    static var zeroHeadingEm: String { text("zero.heading.em") }
    /// 今日の1枚は、明日の9:00から、撮ると開く。
    static var zeroSub: String { text("zero.sub") }
    /// 撮った分は、明日の9:00から、撮ると開く。
    static var zeroSubShot: String { text("zero.sub.shot") }
    /// 1枚撮ると、昨日の1枚が開く。
    static var zeroSubYesterday: String { text("zero.sub.yesterday") }
    /// 友達を招待
    static var zeroCta: String { text("zero.cta") }
    /// お知らせを見る
    static var zeroCtaInbox: String { text("zero.cta.inbox") }
    /// LINEかQRで、簡単につながる
    static var zeroHint: String { text("zero.hint") }
    /// 追加すると、友達に
    static var zeroHintInbox: String { text("zero.hint.inbox") }
    /// Bring someone.
    static var inviteSheetHeading: String { text("invite.sheet.heading") }
    /// FROM
    static var zeroEnvelopeFrom: String { text("zero.envelope.from") }
    /// TO
    static var zeroEnvelopeTo: String { text("zero.envelope.to") }
    /// 誰に送る？
    static var zeroEnvelopeToEmpty: String { text("zero.envelope.to.empty") }
    /// 誰か来ています
    static var zeroEnvelopeToInbox: String { text("zero.envelope.to.inbox") }
    /// タップして送る
    static var zeroEnvelopeTap: String { text("zero.envelope.tap") }
    /// タップして、お知らせを見る
    static var zeroEnvelopeTapInbox: String { text("zero.envelope.tap.inbox") }
    /// 友達を招待
    static var inviteSheetTitle: String { text("invite.sheet.title") }
    /// LINE・QR・リンク・ストーリー、どれから来ても友達リクエストが届きます。⏎あなたが追加したら友達です。
    static var inviteSheetSub: String { text("invite.sheet.sub") }
    /// LINEで送る
    static var inviteSheetLine: String { text("invite.sheet.line") }
    /// QRを見せる
    static var inviteSheetQr: String { text("invite.sheet.qr") }
    /// リンクをコピー
    static var inviteSheetLink: String { text("invite.sheet.link") }
    /// ストーリーに貼る
    static var inviteSheetStory: String { text("invite.sheet.story") }
    /// リクエストが届く
    static var inviteSheetDirect: String { text("invite.sheet.direct") }
    /// 追加してから
    static var inviteSheetApprove: String { text("invite.sheet.approve") }
    /// コピーしました
    static var inviteSheetCopied: String { text("invite.sheet.copied") }
    /// あとで
    static var inviteSheetLater: String { text("invite.sheet.later") }
    /// アカウントの公開
    static var publicSettingsTitle: String { text("public.settings.title") }
    /// 鍵・写真は友達だけ
    static var publicSettingsSubPrivate: String { text("public.settings.subPrivate") }
    /// 公開・誰でも写真を見られる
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
    /// 写真は友達だけ
    static var publicOptionPrivateSub: String { text("public.option.privateSub") }
    /// 公開
    static var publicOptionPublic: String { text("public.option.public") }
    /// 誰でも写真を見られる
    static var publicOptionPublicSub: String { text("public.option.publicSub") }
    /// 公開にしますか
    static var publicConfirmToPublicTitle: String { text("public.confirm.toPublic.title") }
    /// @IDを知っている人なら、誰でも写真を見られます
    static var publicConfirmToPublicAnyone: String { text("public.confirm.toPublic.anyone") }
    /// 承認なしでフォローされます
    static var publicConfirmToPublicFollow: String { text("public.confirm.toPublic.follow") }
    /// 場所は出ません
    static var publicConfirmToPublicPlace: String { text("public.confirm.toPublic.place") }
    /// 鍵に戻すと、フォロワーは全員外れます
    static var publicConfirmToPublicBack: String { text("public.confirm.toPublic.back") }
    /// 公開にする
    static var publicConfirmToPublicButton: String { text("public.confirm.toPublic.button") }
    /// 鍵に戻しますか
    static var publicConfirmToPrivateTitle: String { text("public.confirm.toPrivate.title") }
    /// フォロワーは全員外れます。相手には知らされません
    static var publicConfirmToPrivateFollowers: String { text("public.confirm.toPrivate.followers") }
    /// 友達はそのままです
    static var publicConfirmToPrivateFriends: String { text("public.confirm.toPrivate.friends") }
    /// 公開だった写真も、友達だけに見えます
    static var publicConfirmToPrivatePhotos: String { text("public.confirm.toPrivate.photos") }
    /// 鍵にする
    static var publicConfirmToPrivateButton: String { text("public.confirm.toPrivate.button") }
    /// 今日はもう切り替えられません
    static var publicLimited: String { text("public.limited") }
    /// フォロー
    static var publicFollow: String { text("public.follow") }
    /// 友達に追加
    static var publicRequestFriend: String { text("public.requestFriend") }
    /// フォローをやめますか
    static var publicUnfollowTitle: String { text("public.unfollow.title") }
    /// フォローをやめる
    static var publicUnfollowButton: String { text("public.unfollow.button") }
    /// 相手には知らされません
    static var publicUnfollowNote: String { text("public.unfollow.note") }
    /// 友達だけに写真を見せています
    static var publicPrivateAccount: String { text("public.privateAccount") }
    /// 鍵アカウントです。友達に追加してください
    static var publicPrivateAccountToast: String { text("public.privateAccount.toast") }
    /// 公開の写真・7日で消えます
    static var publicRecentNote: String { text("public.recent.note") }
    /// 9:00から見られる
    static var publicRecentLocked: String { text("public.recent.locked") }
    /// 公開の写真はまだありません
    static var publicRecentEmpty: String { text("public.recent.empty") }
    /// フォロー中の人の公開の写真
    static var publicFeedSub: String { text("public.feed.sub") }
    /// 友達だけ
    static var publicChipFriendsOnly: String { text("public.chip.friendsOnly") }
    /// オンにすると、この1枚は友達だけに見えます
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
    /// まだ誰もフォローしていません
    static var publicListEmptyFollowing: String { text("public.list.emptyFollowing") }
    /// 新しいフォロワー
    static var publicPrefNewFollower: String { text("public.pref.newFollower") }
    /// 誰かにフォローされた時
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
    /// 送れませんでした。書いた文は残っています
    static var s51DmSendFailed: String { text("s51_dm_send_failed") }
    /// そのほか
    static var s51DmMenuA11y: String { text("s51_dm_menu_a11y") }
    /// 送る
    static var s51DmSendA11y: String { text("s51_dm_send_a11y") }
    /// やめる
    static var s51DmCancel: String { text("s51_dm_cancel") }
    /// 9:00と、友達リクエスト
    static var s51SettingsNotifSub: String { text("s51_settings_notif_sub") }
    /// 昨日
    static var s51YesterdaySub: String { text("s51_yesterday_sub") }
    /// メッセージ
    static var s61ChatPlaceholder: String { text("s61_chat.placeholder") }
    /// 最初の一言を送ろう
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
    /// 写真を選ぶ
    static var s61ChatPlusA11y: String { text("s61_chat.plus.a11y") }
    /// ステッカー
    static var s61ChatStickerA11y: String { text("s61_chat.sticker.a11y") }
    /// リアクション{n}
    static func s61ChatReactionsA11y(n: String) -> String { text("s61_chat.reactions.a11y", ["n": n]) }
    /// 送信を取り消す
    static var s61ChatUnsend: String { text("s61_chat.unsend") }
    /// 写真
    static var s61ChatPhoto: String { text("s61_chat.photo") }
    /// 写真を読み込んでいます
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
    /// {name}に挨拶しよう
    static func dmHelloTitle(name: String) -> String { text("dm.hello.title", ["name": name]) }
    /// やっほー
    static var dmHelloChip: String { text("dm.hello.chip") }
    /// 「{message}」を送る
    static func dmHelloSendA11y(message: String) -> String { text("dm.hello.send.a11y", ["message": message]) }
    /// 取り消せませんでした。電波の良い所でもう一度
    static var s61ChatUnsendFailed: String { text("s61_chat.unsend.failed") }
    /// リアクションを送れませんでした。電波の良い所でもう一度
    static var s61ChatReactionFailed: String { text("s61_chat.reaction.failed") }
    /// 今はリアクションできません。少しあとでもう一度
    static var s61ChatReactionUnavailable: String { text("s61_chat.reaction.unavailable") }
    /// この写真は見られません
    static var s61ChatPhotoGone: String { text("s61_chat.photo.gone") }
    /// あと3枚撮れる
    static var s55FilmBarZero: String { text("s55_film.bar.zero") }
    /// まだ開いていない
    static var s55PendingTitle: String { text("s55_pending.title") }
    /// {name}。まだ開いていない
    static func s55PendingA11y(name: String) -> String { text("s55_pending.a11y", ["name": name]) }
    /// など
    static var s55FeedCaptionMore: String { text("s55_feedCaption.more") }
    /// 撮ると1枚開く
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
    /// まだ誰も撮っていません
    static var s57FriendsNoneToday: String { text("s57_friends.noneToday") }
    /// 今日撮った
    static var s57FriendsTook: String { text("s57_friends.took") }
    /// まだ撮っていない
    static var s57FriendsNotYet: String { text("s57_friends.notYet") }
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
    /// 友達リクエストとTripの招待がすぐ届きます
    static var s57InboxBand: String { text("s57_inbox.band") }
    /// 通知がオフです。友達リクエストとTripの招待は知らせません
    static var s57InboxBandOff: String { text("s57_inbox.bandOff") }
    /// Tripの招待
    static var s57InboxTrips: String { text("s57_inbox.trips") }
    /// 参加しました
    static var s57InboxJoined: String { text("s57_inbox.joined") }
    /// 友達になると見られる
    static var s57ProfileSealed: String { text("s57_profile.sealed") }
    /// 友達になると
    static var s57ProfileSealedTop: String { text("s57_profile.sealedTop") }
    /// 見られる
    static var s57ProfileSealedBottom: String { text("s57_profile.sealedBottom") }
    /// 撮った
    static var s57StatShots: String { text("s57_stat.shots") }
    /// 待った
    static var s57StatWaited: String { text("s57_stat.waited") }
    /// 毎日の写真を、お互いに見せ合える
    static var s57PublicRequestNote: String { text("s57_public.requestNote") }
    /// 公開の写真だけ見られる
    static var s57PublicFollowNote: String { text("s57_public.followNote") }
    /// 見つかりませんでした
    static var s57LinkMissing: String { text("s57_link.missing") }
    /// リンクをもう一度送ってもらってください
    static var s57LinkMissingSub: String { text("s57_link.missingSub") }
    /// 自分のQRを見る
    static var s57LinkShowMine: String { text("s57_link.showMine") }
    /// 昨日の1枚を、開く準備をしています
    static var s56WaitLine: String { text("s56_wait.line") }
    /// 昨日の1枚を、開く準備をしています。少し待ってください
    static var s56WaitA11y: String { text("s56_wait.a11y") }
    /// 他の操作
    static var s56More: String { text("s56_more") }
    /// この写真を消す
    static var s56RevealDelete: String { text("s56_reveal.delete") }
    /// 24:00を過ぎると、投稿しなかった写真は自分だけに。⏎開かなかった写真は消えます
    static var s56RevealPostRule: String { text("s56_reveal.postRule") }
    /// 写真は、あなたにもまだ見えない
    static var s56TeaserSealedNote: String { text("s56_teaser.sealedNote") }
    /// 見た人に、何を撮ったか当ててもらう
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
    /// またサインインすれば、同じアカウントに戻れます
    static var s59SettingsLogoutBody: String { text("s59_settings.logoutBody") }
    /// 通知
    static var s59NotifTitle: String { text("s59_notif.title") }
    /// 通知がオフです
    static var s59NotifOffTitle: String { text("s59_notif.offTitle") }
    /// 9:00と、友達リクエストを知らせます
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
    /// 設定アプリを開く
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
    /// 友達の1枚
    static var s59WidgetFriend: String { text("s59_widget.friend") }
    /// 昨日の友達の写真が1枚ずつ見られる
    static var s59WidgetFriendDesc: String { text("s59_widget.friendDesc") }
    /// 友達
    static var s59WidgetFriends: String { text("s59_widget.friends") }
    /// 今日撮った友達が見られる
    static var s59WidgetFriendsDesc: String { text("s59_widget.friendsDesc") }
    /// Tripでみんなが撮った枚数が見られる
    static var s59WidgetTripDesc: String { text("s59_widget.tripDesc") }
    /// ボード
    static var s59WidgetBoard: String { text("s59_widget.board") }
    /// 昨日の友達と今日が見られる
    static var s59WidgetBoardDesc: String { text("s59_widget.boardDesc") }
    /// 残りの枚数
    static var s59WidgetCount: String { text("s59_widget.count") }
    /// 今日あと何枚撮れるかが見られる
    static var s59WidgetCountDesc: String { text("s59_widget.countDesc") }
    /// 24:00まで
    static var s59WidgetRect: String { text("s59_widget.rect") }
    /// 24:00までの時間と、昨日の写真が見られる
    static var s59WidgetRectDesc: String { text("s59_widget.rectDesc") }
    /// 時計の上の1行
    static var s59WidgetInline: String { text("s59_widget.inline") }
    /// 残りの枚数と24:00までの時間が見られる
    static var s59WidgetInlineDesc: String { text("s59_widget.inlineDesc") }
    /// ウィジェット、置きますか?
    static var s59WidgetGuideTitle: String { text("s59_widget.guideTitle") }
    /// 1つ選ぶと、アプリを開かずに見られます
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
    /// 残り10分
    static var s59LiveBadgeLastCall: String { text("s59_live.badgeLastCall") }
    /// もうすぐ9:00
    static var s59LiveBadgeOpening: String { text("s59_live.badgeOpening") }
    /// 開いた
    static var s59LiveBadgeOpen: String { text("s59_live.badgeOpen") }
    /// 開いた・見る
    static var s59LiveOpened: String { text("s59_live.opened") }
    /// ストーリーに投稿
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
    /// 設定を開く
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
    /// 丸の中に顔を合わせて
    static var s59IconCamGuide: String { text("s59_iconCam.guide") }
    /// タップで撮る
    static var s59IconCamHint: String { text("s59_iconCam.hint") }
    /// 撮り直す
    static var s59IconCamRetake: String { text("s59_iconCam.retake") }
    /// この写真にする
    static var s59IconCamUse: String { text("s59_iconCam.use") }
    /// {total}段のうち{n}段目
    static func s59OnbProgress(total: String, n: String) -> String { text("s59_onb.progress", ["total": total, "n": n]) }
    /// 3つ選ぶ
    static var s59OnbTagPick: String { text("s59_onb.tagPick") }
    /// {need}つのうち{n}つ選んだ
    static func s59OnbTagCount(need: String, n: String) -> String { text("s59_onb.tagCount", ["need": need, "n": n]) }
    /// 自分を、タグで。
    static var s59OnbTagHeading: String { text("s59_onb.tagHeading") }
    /// 友達を招待
    static var s59OnbFrHeading: String { text("s59_onb.frHeading") }
    /// 連絡先から招待
    static var s59OnbContacts: String { text("s59_onb.contacts") }
    /// リンクを送る
    static var s59OnbLink: String { text("s59_onb.link") }
    /// 9:00に、知らせる。
    static var s59OnbNtHeading: String { text("s59_onb.ntHeading") }
    /// 9:00のロック画面の見本。{body}
    static func s59OnbLockSample(body: String) -> String { text("s59_onb.lockSample", ["body": body]) }
    /// 昨日・1/{n}
    static func s60UnlockCount(n: String) -> String { text("s60_unlock.count", ["n": n]) }
    /// 指で左右にふると、色が出る
    static var s60UnlockShake: String { text("s60_unlock.shake") }
    /// そのまま、ふって
    static var s60UnlockKeepShaking: String { text("s60_unlock.keepShaking") }
    /// 投稿する
    static var s60UnlockPost: String { text("s60_unlock.post") }
    /// 自分だけ
    static var s60UnlockKeep: String { text("s60_unlock.keep") }
    /// 自分だけにしました⏎友達には見えません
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
    /// {name}のアルバムを開く。{day}日目
    static func s63CameraLabelA11y(name: String, day: String) -> String { text("s63_camera.labelA11y", ["name": name, "day": day]) }
    /// 撮る。あと{n}枚
    static func s63CameraShutterA11y(n: String) -> String { text("s63_camera.shutterA11y", ["n": n]) }
    /// 今日の写真。あと{n}枚。アルバムを開く
    static func s63CameraStackA11y(n: String) -> String { text("s63_camera.stackA11y", ["n": n]) }
    /// フラッシュ、オート
    static var s63CameraFlashAuto: String { text("s63_camera.flashAuto") }
    /// フラッシュ、オフ
    static var s63CameraFlashOff: String { text("s63_camera.flashOff") }
    /// セルフタイマー、なし
    static var s63CameraTimerOff: String { text("s63_camera.timerOff") }
    /// セルフタイマー、{n}秒
    static func s63CameraTimerOn(n: String) -> String { text("s63_camera.timerOn", ["n": n]) }
    /// カメラを切り替える
    static var s63CameraFlip: String { text("s63_camera.flip") }
    /// 9:00から撮れる
    static var s63CameraNight: String { text("s63_camera.night") }
    /// 今日の{n}枚は、撮りきりました。明日の9:00から、また撮れる
    static func s63CameraFull(n: String) -> String { text("s63_camera.full", ["n": n]) }
    /// 撮れませんでした。もう一度どうぞ
    static var s63CameraFailed: String { text("s63_camera.failed") }
    /// タイマーを止めました
    static var s63CameraTimerCancel: String { text("s63_camera.timerCancel") }
    /// 知り合いかも
    static var s73SuggestTitle: String { text("s73_suggest.title") }
    /// 知り合いかも・共通の友達がいる人
    static var s73SuggestHeader: String { text("s73_suggest.header") }
    /// {names}ほか
    static func s73SuggestMore(names: String) -> String { text("s73_suggest.more", ["names": names]) }
    /// {name}を知り合いかもから外す
    static func s73SuggestDismissA11y(name: String) -> String { text("s73_suggest.dismissA11y", ["name": name]) }
    /// 知り合いかも。{names}。Friendsで見る
    static func s73SuggestHomeA11y(names: String) -> String { text("s73_suggest.homeA11y", ["names": names]) }
    /// 友達の友達を見つけよう
    static var s110SuggestHeading: String { text("s110_suggest.heading") }
    /// {a}と友達
    static func s110SuggestMutualOne(a: String) -> String { text("s110_suggest.mutualOne", ["a": a]) }
    /// {a}、{b}と友達
    static func s110SuggestMutualTwo(a: String, b: String) -> String { text("s110_suggest.mutualTwo", ["a": a, "b": b]) }
    /// 共通の友達がいる人だけが表示されます。
    static var s110SuggestFootnote: String { text("s110_suggest.footnote") }
    /// Friendsでもっと見る
    static var s110SuggestSeeAll: String { text("s110_suggest.seeAll") }
    /// 友達を見つけよう
    static var s110InviteHeading: String { text("s110_invite.heading") }
    /// 友達ができると、ここに知り合いかもが出ます。
    static var s110InviteSub: String { text("s110_invite.sub") }
    /// @IDで探す
    static var s110InviteSearch: String { text("s110_invite.search") }
    /// Lattagに友達を招待
    static var s74FriendsInvite: String { text("s74_friends.invite") }
    /// おすすめ
    static var s74FriendsRecommended: String { text("s74_friends.recommended") }
    /// 共通の友達がいます
    static var s74FriendsMutual: String { text("s74_friends.mutual") }
    /// もっと見る
    static var s74FriendsMore: String { text("s74_friends.more") }
    /// 友達リクエストが届いています
    static var s74ProfileFriendsDot: String { text("s74_profile.friendsDot") }
    /// 知り合いは、名前か@ID、QRで見つかります
    static var s78FriendsEmptyGuide: String { text("s78_friends.emptyGuide") }
    /// QRを読む
    static var s78FriendsScanQR: String { text("s78_friends.scanQR") }
    /// メッセージ
    static var s81DmEntry: String { text("s81_dm.entry") }
    /// {name}にメッセージ
    static func s81DmEntryA11y(name: String) -> String { text("s81_dm.entry.a11y", ["name": name]) }
    /// 新しいメッセージがあります
    static var s81DmUnreadA11y: String { text("s81_dm.unread.a11y") }
    /// 友達ではないので、メッセージは送れません
    static var s81DmGone: String { text("s81_dm.gone") }
    /// 送りすぎました。少し待ってから送ってください
    static var s81DmLimited: String { text("s81_dm.limited") }
    /// 写真
    static var s82ChatPhoto: String { text("s82_chat.photo") }
    /// 写真を送る
    static var s82ChatPhotoA11y: String { text("s82_chat.photo.a11y") }
    /// 大きく見る
    static var s82ChatPhotoOpenA11y: String { text("s82_chat.photo.open.a11y") }
    /// 写真をもう一度送る
    static var s82ChatPhotoRetryA11y: String { text("s82_chat.photo.retry.a11y") }
    /// 写真を送れませんでした
    static var s82ChatPhotoFailed: String { text("s82_chat.photo.failed") }
    /// この写真は送れません
    static var s82ChatPhotoRejected: String { text("s82_chat.photo.rejected") }
    /// メッセージ
    static var s82InboxMessages: String { text("s82_inbox.messages") }
    /// {name}のプロフィール
    static func s82InboxProfileA11y(name: String) -> String { text("s82_inbox.profile.a11y", ["name": name]) }
    /// {name}からのメッセージ
    static func s82InboxChatA11y(name: String) -> String { text("s82_inbox.chat.a11y", ["name": name]) }
    /// {name}が撮ると開く
    static func s86LockedBadge(name: String) -> String { text("s86_locked.badge", ["name": name]) }
    /// {name}が今日撮って、投稿すると開く
    static func s86LockedToast(name: String) -> String { text("s86_locked.toast", ["name": name]) }
    /// {name}の投稿。まだ開いていない
    static func s86LockedA11y(name: String) -> String { text("s86_locked.a11y", ["name": name]) }
    /// 今日の1枚を撮ったら、ここに開く
    static var s97LockedSub: String { text("s97_locked.sub") }
    /// チャット
    static var s87ChatTitle: String { text("s87_chat.title") }
    /// タップしてチャット
    static var s87ChatTap: String { text("s87_chat.tap") }
    /// 未読あり
    static var s87ChatUnread: String { text("s87_chat.unread") }
    /// {name}とのチャット
    static func s87ChatRowA11y(name: String) -> String { text("s87_chat.row.a11y", ["name": name]) }
    /// まだ友達がいません
    static var s87ChatEmptyTitle: String { text("s87_chat.empty.title") }
    /// 友達になると、ここでチャットできます
    static var s87ChatEmptyBody: String { text("s87_chat.empty.body") }
    /// 友達を探す
    static var s87ChatEmptyFind: String { text("s87_chat.empty.find") }
    /// チャットは今使えません
    static var s87ChatOff: String { text("s87_chat.off") }
    /// メモリーズ
    static var s87MemoriesOpen: String { text("s87_memories.open") }
    /// {month}の写真
    static func s87MemoriesMonthsA11y(month: String) -> String { text("s87_memories.months.a11y", ["month": month]) }
    /// メニュー
    static var s90MenuA11y: String { text("s90_menu.a11y") }
    /// 開いています
    static var s90MenuOpen: String { text("s90_menu.open") }
    /// 閉じています
    static var s90MenuClosed: String { text("s90_menu.closed") }
    /// 友達リクエストが届きました
    static var pushFRequest: String { text("push.f.request") }
    /// 友達になりました
    static var pushFAccepted: String { text("push.f.accepted") }
    /// Lattagに来て、友達になりました
    static var pushFInviteAccepted: String { text("push.f.inviteAccepted") }
    /// メッセージが届きました
    static var pushFDm: String { text("push.f.dm") }
    /// あなたをフォローしました
    static var pushFFollow: String { text("push.f.follow") }
    /// Tripに招待しました
    static var pushFTripInvite: String { text("push.f.tripInvite") }
    /// 写真を投稿しました
    static var pushFPost: String { text("push.f.post") }
    /// 動画を投稿しました
    static var pushFPostVideo: String { text("push.f.postVideo") }
    /// First Takeを投稿しました
    static var pushFPostFirstTake: String { text("push.f.postFirstTake") }
    /// First Takeの動画を投稿しました
    static var pushFPostFirstTakeVideo: String { text("push.f.postFirstTakeVideo") }
    /// コメントしました
    static var pushFComment: String { text("push.f.comment") }
    /// あなたの写真をデコりました
    static var pushFDeco: String { text("push.f.deco") }
    /// 友達の投稿
    static var s91NotifFriendPost: String { text("s91_notif.friendPost") }
    /// 友達が投稿した時・コメント
    static var s91NotifFriendPostSub: String { text("s91_notif.friendPost.sub") }
    /// コメント「{text}」
    static func pushComment(text: String) -> String { Self.text("push.comment", ["text": text]) }
    /// 投稿を送りました
    static var pushDmPost: String { text("push.dmPost") }
    /// チャットで送る
    static var s91PostShare: String { text("s91_post.share") }
    /// コメント
    static var s91PostComments: String { text("s91_post.comments") }
    /// コメント{count}件
    static func s91PostCommentsA11y(count: String) -> String { text("s91_post.comments.a11y", ["count": count]) }
    /// まだコメントはありません
    static var s91PostCommentsEmpty: String { text("s91_post.comments.empty") }
    /// {name}の投稿にコメント
    static func s91PostCommentPlaceholder(name: String) -> String { text("s91_post.comment.placeholder", ["name": name]) }
    /// 削除
    static var s91PostCommentDelete: String { text("s91_post.comment.delete") }
    /// 送れませんでした
    static var s91PostCommentFailed: String { text("s91_post.comment.failed") }
    /// 少し待ってから送ってください
    static var s91PostCommentLimited: String { text("s91_post.comment.limited") }
    /// 投稿した人
    static var s91PostShareOwner: String { text("s91_post.share.owner") }
    /// 送りました
    static var s91PostShareSent: String { text("s91_post.share.sent") }
    /// 送る
    static var s91PostShareSend: String { text("s91_post.share.send") }
    /// {name}に送る
    static func s91PostShareSendA11y(name: String) -> String { text("s91_post.share.send.a11y", ["name": name]) }
    /// {name}にはこの投稿が見えません
    static func s91PostShareNotVisible(name: String) -> String { text("s91_post.share.notVisible", ["name": name]) }
    /// 見られない投稿
    static var s91PostUnavailable: String { text("s91_post.unavailable") }
    /// 投稿
    static var s91PostChatPreview: String { text("s91_post.chat.preview") }
    /// {name}の投稿
    static func s91PostFrom(name: String) -> String { text("s91_post.from", ["name": name]) }
    /// {song}を再生
    static func s91PostMusicPlayA11y(song: String) -> String { text("s91_post.music.play.a11y", ["song": song]) }
    /// {song}を止める
    static func s91PostMusicStopA11y(song: String) -> String { text("s91_post.music.stop.a11y", ["song": song]) }
    /// この曲は再生できません
    static var s91PostMusicUnavailable: String { text("s91_post.music.unavailable") }
    /// 拡大
    static var s91PostZoomA11y: String { text("s91_post.zoom.a11y") }
    /// 閉じる
    static var s91PostViewerClose: String { text("s91_post.viewer.close") }
    /// デコる
    static var s109DecoAction: String { text("s109_deco.action") }
    /// 完了
    static var s109DecoDone: String { text("s109_deco.done") }
    /// やめる
    static var s109DecoCancel: String { text("s109_deco.cancel") }
    /// 元に戻す
    static var s109DecoUndo: String { text("s109_deco.undo") }
    /// スタンプ
    static var s109DecoStamps: String { text("s109_deco.stamps") }
    /// 文字
    static var s109DecoText: String { text("s109_deco.text") }
    /// ペン
    static var s109DecoPen: String { text("s109_deco.pen") }
    /// 写真の上をなぞる
    static var s109DecoPenHint: String { text("s109_deco.pen.hint") }
    /// 一言
    static var s109DecoTextPlaceholder: String { text("s109_deco.text.placeholder") }
    /// 貼る
    static var s109DecoTextAdd: String { text("s109_deco.text.add") }
    /// ペン字
    static var s109DecoTextStylePen: String { text("s109_deco.text.style.pen") }
    /// シール字
    static var s109DecoTextStyleSticker: String { text("s109_deco.text.style.sticker") }
    /// あと{count}つ
    static func s109DecoLeft(count: String) -> String { text("s109_deco.left", ["count": count]) }
    /// 1枚に3つまで貼れます
    static var s109DecoMineFull: String { text("s109_deco.mineFull") }
    /// この写真はもういっぱいです
    static var s109DecoFull: String { text("s109_deco.full") }
    /// ここに運ぶと消えます
    static var s109DecoTrash: String { text("s109_deco.trash") }
    /// デコりました
    static var s109DecoSent: String { text("s109_deco.sent") }
    /// 送れませんでした
    static var s109DecoFailed: String { text("s109_deco.failed") }
    /// 少し待ってから送ってください
    static var s109DecoLimited: String { text("s109_deco.limited") }
    /// この投稿はもう見られません
    static var s109DecoGone: String { text("s109_deco.gone") }
    /// {name}のデコ
    static func s109DecoBy(name: String) -> String { text("s109_deco.by", ["name": name]) }
    /// はがす
    static var s109DecoRemove: String { text("s109_deco.remove") }
    /// はがしました
    static var s109DecoRemoved: String { text("s109_deco.removed") }
    /// デコをやめますか?
    static var s109DecoDiscardTitle: String { text("s109_deco.discard.title") }
    /// やめる
    static var s109DecoDiscardOk: String { text("s109_deco.discard.ok") }
    /// 続ける
    static var s109DecoDiscardKeep: String { text("s109_deco.discard.keep") }
    /// デコ{count}個
    static func s109DecoPiecesA11y(count: String) -> String { text("s109_deco.pieces.a11y", ["count": count]) }
    /// 長押しで写真とタグを見る
    static var s109DecoHoldA11y: String { text("s109_deco.hold.a11y") }
    /// {name}が貼った{what}
    static func s109DecoPieceA11y(name: String, what: String) -> String { text("s109_deco.piece.a11y", ["name": name, "what": what]) }
    /// {color}にする
    static func s109DecoColorA11y(color: String) -> String { text("s109_deco.color.a11y", ["color": color]) }
    /// ライム
    static var s109DecoColorLime: String { text("s109_deco.color.lime") }
    /// ピンク
    static var s109DecoColorPink: String { text("s109_deco.color.pink") }
    /// 空色
    static var s109DecoColorSky: String { text("s109_deco.color.sky") }
    /// 黄色
    static var s109DecoColorSun: String { text("s109_deco.color.sun") }
    /// 白
    static var s109DecoColorWhite: String { text("s109_deco.color.white") }
    /// ハート
    static var s109StampHeart: String { text("s109_stamp.heart") }
    /// ばくはつ
    static var s109StampBurst: String { text("s109_stamp.burst") }
    /// 最高
    static var s109StampSaiko: String { text("s109_stamp.saiko") }
    /// エモ
    static var s109StampEmo: String { text("s109_stamp.emo") }
    /// 分かる
    static var s109StampWakaru: String { text("s109_stamp.wakaru") }
    /// 待ってた
    static var s109StampMatteta: String { text("s109_stamp.matteta") }
    /// テープ
    static var s109StampTape: String { text("s109_stamp.tape") }
    /// 日付
    static var s109StampDate: String { text("s109_stamp.date") }
    /// きらり
    static var s109StampSparkle: String { text("s109_stamp.sparkle") }
    /// 矢印
    static var s109StampArrow: String { text("s109_stamp.arrow") }
    /// まる
    static var s109StampCircle: String { text("s109_stamp.circle") }
    /// 星
    static var s109StampStar: String { text("s109_stamp.star") }
    /// みんなの投稿
    static var s92GridTitle: String { text("s92_grid.title") }
    /// 引っぱってみんなの投稿
    static var s92GridPull: String { text("s92_grid.pull") }
    /// 離すと開く
    static var s92GridRelease: String { text("s92_grid.release") }
    /// 名前・@IDで探す
    static var s92GridSearch: String { text("s92_grid.search") }
    /// まだ投稿がありません
    static var s92GridEmpty: String { text("s92_grid.empty") }
    /// 見つかりません
    static var s92GridNomatch: String { text("s92_grid.nomatch") }
    /// みんなの投稿を一覧で見る
    static var s92GridOpenA11y: String { text("s92_grid.open.a11y") }
    /// 閉じる
    static var s92GridClose: String { text("s92_grid.close") }
    /// {count}枚
    static func s92GridShotsA11y(count: String) -> String { text("s92_grid.shots.a11y", ["count": count]) }
    /// 今日の写真
    static var s92TodayTitle: String { text("s92_today.title") }
    /// 今日はまだ撮っていない
    static var s92TodayNone: String { text("s92_today.none") }
    /// {name}の今日の写真を見る
    static func s92TodayOpenA11y(name: String) -> String { text("s92_today.open.a11y", ["name": name]) }
    /// 撮る
    static var s92TodayShoot: String { text("s92_today.shoot") }
    /// 送信を取り消す
    static var s91DmUnsend: String { text("s91_dm.unsend") }
    /// コピー
    static var s91DmCopy: String { text("s91_dm.copy") }
    /// 送信を取り消しました
    static var s91DmUnsentMe: String { text("s91_dm.unsent.me") }
    /// {name}が送信を取り消しました
    static func s91DmUnsentThem(name: String) -> String { text("s91_dm.unsent.them", ["name": name]) }
    /// 取り消せませんでした
    static var s91DmUnsendFailed: String { text("s91_dm.unsend.failed") }
    /// ストーリーに投稿
    static var s95TeaserPost: String { text("s95_teaser.post") }
    /// 投稿しました
    static var s95TeaserPosted: String { text("s95_teaser.posted") }
    /// 取り消す
    static var s95TeaserUndo: String { text("s95_teaser.undo") }
    /// 友達のHomeの丸に出て、9:00に消えます
    static var s95TeaserNote: String { text("s95_teaser.note") }
    /// 投稿できませんでした。もう一度
    static var s95TeaserFailed: String { text("s95_teaser.failed") }
    /// 写真を送り終わったら、投稿できます
    static var s95TeaserNotReady: String { text("s95_teaser.notReady") }
    /// リンクをコピー
    static var s95TeaserCopyLink: String { text("s95_teaser.copyLink") }
    /// リンクをコピーしました
    static var s95TeaserCopied: String { text("s95_teaser.copied") }
    /// 自分
    static var s95StoryMe: String { text("s95_story.me") }
    /// {name}の予告。開くのは9:00
    static func s95StoryTeaserA11y(name: String) -> String { text("s95_story.teaser.a11y", ["name": name]) }
    /// 投稿する
    static var s96PostCta: String { text("s96_post.cta") }
    /// 自分だけにする
    static var s96PostPrivate: String { text("s96_post.private") }
    /// 投稿をやめる
    static var s96PostStop: String { text("s96_post.stop") }
    /// 投稿すると、{friend}のHomeに出ます
    static func s96PostHint(friend: String) -> String { text("s96_post.hint", ["friend": friend]) }
    /// {friend}のHomeに投稿しました
    static func s96PostDone(friend: String) -> String { text("s96_post.done", ["friend": friend]) }
    /// {friend}のHomeから外しました
    static func s96PostRemoved(friend: String) -> String { text("s96_post.removed", ["friend": friend]) }
    /// 予告をやめる
    static var s96TeaserStop: String { text("s96_teaser.stop") }
    /// 予告をやめました
    static var s96TeaserStopped: String { text("s96_teaser.stopped") }
    /// あと{time}
    static func s96TeaserLeft(time: String) -> String { text("s96_teaser.left", ["time": time]) }
    /// 写真から選ぶ
    static var s96EditPick: String { text("s96_edit.pick") }
    /// カバーを送れませんでした。もう一度
    static var s96EditCoverFailed: String { text("s96_edit.cover.failed") }
    /// アイコンの写真を変える
    static var s96EditPhotoA11y: String { text("s96_edit.photo.a11y") }
    /// キャプションを付ける
    static var s98CaptionA11y: String { text("s98_caption.a11y") }
    /// キャプション。{text}
    static func s98CaptionOn(text: String) -> String { Self.text("s98_caption.on", ["text": text]) }
    /// キャプション
    static var s98CaptionTitle: String { text("s98_caption.title") }
    /// キャプションを書く
    static var s98CaptionPlaceholder: String { text("s98_caption.placeholder") }
    /// 友達には、開く前から見えます
    static var s98CaptionNote: String { text("s98_caption.note") }
    /// 決定
    static var s98CaptionDone: String { text("s98_caption.done") }
    /// キャプションを消す
    static var s98CaptionClear: String { text("s98_caption.clear") }
    /// アクティビティ
    static var activityTitle: String { text("activity.title") }
    /// {names}から友達リクエストが届きました。
    static func activityRequestsLine(names: String) -> String { text("activity.requests.line", ["names": names]) }
    /// 友達リクエストを見る
    static var activityRequestsA11y: String { text("activity.requests.a11y") }
    /// {name}と友達になりました。
    static func activityFriend(name: String) -> String { text("activity.friend", ["name": name]) }
    /// {name}があなたをフォローしました。
    static func activityFollow(name: String) -> String { text("activity.follow", ["name": name]) }
    /// {name}からメッセージが届きました。
    static func activityChat(name: String) -> String { text("activity.chat", ["name": name]) }
    /// {name}から『{trip}』への招待が届きました。
    static func activityTripInvite(name: String, trip: String) -> String { text("activity.tripInvite", ["name": name, "trip": trip]) }
    /// 『{name}』に参加しました。
    static func activityTripJoined(name: String) -> String { text("activity.tripJoined", ["name": name]) }
    /// 今日
    static var activitySectionToday: String { text("activity.section.today") }
    /// 過去7日
    static var activitySectionWeek: String { text("activity.section.week") }
    /// それ以前
    static var activitySectionOlder: String { text("activity.section.older") }
    /// 昨日
    static var activityAgoYesterday: String { text("activity.ago.yesterday") }
    /// 一昨日
    static var activityAgoDayBefore: String { text("activity.ago.dayBefore") }
    /// 、
    static var activityNamesSep: String { text("activity.namesSep") }
    /// あなたの写真は、ずっとここに残ります
    static var s104MemoriesForever: String { text("s104_memories.forever") }
    /// 今日
    static var s104MemoriesToday: String { text("s104_memories.today") }
    /// 昨日
    static var s104MemoriesYesterday: String { text("s104_memories.yesterday") }
    /// 共有
    static var s104ViewerShare: String { text("s104_viewer.share") }
    /// 保存
    static var s104ViewerSave: String { text("s104_viewer.save") }
    /// 消す
    static var s104ViewerDelete: String { text("s104_viewer.delete") }
    /// 保存しました
    static var s104ViewerSaved: String { text("s104_viewer.saved") }
    /// 保存できませんでした
    static var s104ViewerSaveFailed: String { text("s104_viewer.saveFailed") }
    /// この写真を消しますか?
    static var s104ViewerDeleteTitle: String { text("s104_viewer.deleteTitle") }
    /// Memoriesから消えます。元に戻せません。
    static var s104ViewerDeleteBody: String { text("s104_viewer.deleteBody") }
    /// やめる
    static var s104ViewerCancel: String { text("s104_viewer.cancel") }
    /// {time}の写真
    static func s104ViewerPhotoA11y(time: String) -> String { text("s104_viewer.photoA11y", ["time": time]) }
    /// 大きく見る
    static var s104ViewerZoomA11y: String { text("s104_viewer.zoomA11y") }
    /// 情報
    static var s116aViewerInfo: String { text("s116a_viewer.info") }
    /// 撮った次の朝9:00に開いた
    static var s116aViewerOpened: String { text("s116a_viewer.opened") }
    /// 自分だけに見えます
    static var s116aViewerOnlyYou: String { text("s116a_viewer.onlyYou") }
    /// 場所
    static var s116aViewerPlaceA11y: String { text("s116a_viewer.placeA11y") }
    /// 音楽
    static var s116aViewerMusicA11y: String { text("s116a_viewer.musicA11y") }
    /// タグ
    static var s116aViewerTagsA11y: String { text("s116a_viewer.tagsA11y") }
    /// 左右にスワイプで前後の写真
    static var s116aViewerSwipeA11y: String { text("s116a_viewer.swipeA11y") }
    /// 最近
    static var s116aMemoriesRecent: String { text("s116a_memories.recent") }
    /// お知らせ
    static var s114AboutKicker: String { text("s114_about.kicker") }
    /// Lattagについて
    static var s114AboutTitle: String { text("s114_about.title") }
    /// Lattagのことを、1本の動画で。
    static var s114AboutLine: String { text("s114_about.line") }
    /// 動画を見る
    static var s114AboutWatch: String { text("s114_about.watch") }
    /// Find your people
    static var s116ZeroTitle: String { text("s116_zero.title") }
    /// 毎朝9:00から、友達のFirst Takeが届く。
    static var s116ZeroSub: String { text("s116_zero.sub") }
    /// LINE・リンク・QRで送れます
    static var s116ZeroInviteSub: String { text("s116_zero.inviteSub") }
    /// Lattagにいる人
    static var s116ZeroEveryone: String { text("s116_zero.everyone") }
    /// まだ、ほかに誰もいません
    static var s116ZeroEmpty: String { text("s116_zero.empty") }
    /// 招待した友達は、ここに出ます。
    static var s116ZeroEmptySub: String { text("s116_zero.emptySub") }
    /// 「名前で見つかる」をオンにしている人だけが出ます。
    static var s116ZeroFootnote: String { text("s116_zero.footnote") }
    /// 表示しない
    static var s116ZeroHide: String { text("s116_zero.hide") }
    /// 撮り直しなし。今を、そのまま。
    static var s117TakeIntroLine: String { text("s117_take.introLine") }
    /// First Takeって?
    static var s117FaqQ: String { text("s117_faq.q") }
    /// その日の最初の1枚がFirst Takeです。ファインダーは暗いまま、見ずに撮ります。撮り直しはできません。明日の9:00に、友達のFirst Takeと一緒に開きます。2枚目からは、いつものカメラです。
    static var s117FaqA: String { text("s117_faq.a") }
    /// First Take. その日の最初の1枚は、見ずに撮る。明日の9:00、みんなと一緒に開く。
    static var s117InviteOgDesc: String { text("s117_invite.ogDesc") }
    /// お題で撮る
    static var s118PromptChip: String { text("s118_prompt.chip") }
    /// お題で撮る。オン。明日の9:00に、友達の答えと並びます
    static var s118PromptChipOnA11y: String { text("s118_prompt.chipOnA11y") }
    /// 昨日のお題
    static var s118PromptSection: String { text("s118_prompt.section") }
    /// Sync
    static var s118SyncLabel: String { text("s118_sync.label") }
    /// {name}と、同じ頃に撮っていた
    static func s118SyncLine(name: String) -> String { text("s118_sync.line", ["name": name]) }
    /// あなた
    static var s118SyncYou: String { text("s118_sync.you") }
    /// 9:00になりました。昨日のFirst Takeが開きました。今日のお題は「{prompt}」。
    static func s118MorningWithPrompt(prompt: String) -> String { text("s118_morning.withPrompt", ["prompt": prompt]) }
    /// {time}のFirst Take
    static func s118FtLabel(time: String) -> String { text("s118_ft.label", ["time": time]) }
    /// First Take
    static var s118FtFinderLabel: String { text("s118_ft.finderLabel") }
    /// 今日の最初の1枚は、見ずに撮る。⏎明日の9:00に、みんなと一緒に開く。
    static var s118FtFinderLine: String { text("s118_ft.finderLine") }
    /// First Take。今日の最初の1枚は、ファインダーを見ずに撮ります。明日の9:00に、友達と一緒に開きます
    static var s118FtFinderA11y: String { text("s118_ft.finderA11y") }
    /// 明日の9:00に開く
    static var s118FtLatentLine: String { text("s118_ft.latentLine") }
    /// {time}に撮ったFirst Take。明日の9:00まで見られません
    static func s118FtLatentA11y(time: String) -> String { text("s118_ft.latentA11y", ["time": time]) }
    /// 昨日のFirst Take
    static var s118FtRevealTitle: String { text("s118_ft.revealTitle") }
    /// 次
    static var s118FtRevealNext: String { text("s118_ft.revealNext") }
    /// 終わり
    static var s118FtRevealDone: String { text("s118_ft.revealDone") }
    /// {name}、{label}
    static func s118FtRevealA11y(name: String, label: String) -> String { text("s118_ft.revealA11y", ["name": name, "label": label]) }
    /// 昨日のFirst Takeが開きました
    static var s118FtNotifTitle: String { text("s118_ft.notifTitle") }
    /// あなたの昨日
    static var s118pLockOwnName: String { text("s118p_lock.ownName") }
    /// 撮って表示
    static var s118pLockOwnTitle: String { text("s118p_lock.ownTitle") }
    /// 今日1枚撮ると、昨日の写真が1枚開きます。
    static var s118pLockOwnBody: String { text("s118p_lock.ownBody") }
    /// 今日の1枚を撮る
    static var s118pLockOwnButton: String { text("s118p_lock.ownButton") }
    /// 9:00から撮れます
    static var s118pLockNightTitle: String { text("s118p_lock.nightTitle") }
    /// 撮ると、昨日の写真が開きます。
    static var s118pLockNightBody: String { text("s118p_lock.nightBody") }
    /// あなたの昨日の写真。まだ開いていない
    static var s118pLockOwnA11y: String { text("s118p_lock.ownA11y") }
    /// コメントを見る
    static var s118pPostComments: String { text("s118p_post.comments") }
}

/// アプリの 言語(日本語 / English)。iOS が この アプリに えらんだ 言語(設定 > Lattag > 言語 ・ 端末の 言語の 順)と 同じ。
/// Localizable.xcstrings(Text の 文)と LTCopy の 表が いつも 同じ 言語に なる。ウィジェットでも 同じ 決め方。
/// 言語を 変えると iOS が アプリを 開きなおすので、1回 決めたら 変わらない(テストは `override` で 切りかえる)
nonisolated enum LTLang {
    /// テスト用(nil = 端末の 言語)
    nonisolated(unsafe) static var override: Bool?
    private static let resolved: Bool = isEnglish(preferred: Locale.preferredLanguages)
    static var isEnglish: Bool { override ?? resolved }
    /// 日付の 書き方に 使う ロケール(曜日 ・ 月の 名前)
    static var locale: Locale { Locale(identifier: isEnglish ? "en_US" : "ja_JP") }

    /// 日本語 か 英語 の うち、iOS の 言語の 順で 先に 来る 方(どちらも 無い = 英語 ・ 開発言語)
    static func isEnglish(preferred: [String]) -> Bool {
        let pick = Bundle.preferredLocalizations(from: ["en", "ja"], forPreferences: preferred).first ?? "en"
        return !pick.lowercased().hasPrefix("ja")
    }
}
