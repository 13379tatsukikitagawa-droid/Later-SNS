# 友だち写真(lattag-server)あとでやることのメモ(2026-12-02)

## 段階 C のあとに残っていること
- **消灯(0:00〜9:00)の画面**:今は投稿が出ないだけ。専用の画面は未作成
- **`#` で返す(`/v1/shots/:id/replies`)・ピン・1年のこす**:API はあるがアプリ側は未接続
- **今の CloudKit の Friend の移行**(ck-link / ck-friends):このフェーズでは移していない。dev は空から。本番の切りかえの前に別の作業で
- **DM** はサーバー側は完成。アプリ側は応急処置で隠したまま
- **本番(production)の lattag-server**:未作成。`wrangler.toml` の production は placeholder。作るまで Release の `LATTAG_API_BASE_URL` は空 = 今までの動き
- **Trip の招待カード(`GroupInviteCard`)**:友だちの移行のあとでサーバー経由にする
- **iPhone 実機での確認(あとに回したもの)**:下の「iPhone でやる手順(段階 B2)」

## Mac だけで確認する方法(段階 C)
1. `~/lattag-admin-token.txt` に dev の ADMIN_TOKEN がある前提
2. テスト用ユーザーと友だちを作る(curl。値は画面に出さない)
3. シミュレーターを起動:
   `SIMCTL_CHILD_LATTAG_DEV_ADMIN_TOKEN="$(cat ~/lattag-admin-token.txt)" xcrun simctl launch booted com.tatsukikitagawa.laternew2 -devUID sim_user -debugRoute friendfeed`
   (`-devSimulateOffline YES` を足すと、電波がない状態の確認)

## 段階 B2 で済んだこと(2026-12-02・コミット ab562ea)
- 撮った直後のひらくを、サーバーが選んだ1枚につないだ(`TodayView.swift`・DEBUG の API モードだけ。Release は今のまま)
  - 保存した1枚がサーバーに届くのを最大8秒待つ。待つ間は「ひらいています…」が出る
  - つながらない・間に合わない時は、ローカルで選ばず「電波が もどったら ひらきます」→ あとから出す
  - 「あとからひらく」は **Today か Home にいる時だけ**出す(シート・別タブ・撮影の動きの最中・アプリが前面にない時は待つ)
- 「まだ」の行に、ぼかし写真(`PendingBlurRowV153`)を差しこんだ(`FriendsTabV110.swift`。チャットボタンの `DirectMessages.isEnabled` は残してある)

## Mac だけで確認する方法(段階 B2:サーバーが選んだ1枚のひらく画面)
前提:`~/lattag-admin-token.txt` に dev の ADMIN_TOKEN がある。値は画面に出さない。シミュレーターは起動ずみ(`xcrun simctl boot <ID>`)

1. テスト用ユーザー `sim_user` を作る(`201` か `409` が出ればよい)
   ```sh
   T=$(cat ~/lattag-admin-token.txt | tr -d '\n'); B=https://lattag-api-dev.aihack-tatsuki.workers.dev
   curl -s -X POST $B/v1/me -H "x-admin-token: $T" -H "x-dev-uid: sim_user" -H 'content-type: application/json' -d '{"handle":"sim_user","display_name":"シミュレーター","tags":[],"terms_version":"2026-12-01"}' -o /dev/null -w '%{http_code}\n'
   ```
2. サーバー上に「きのうの1枚」と「今日の1枚」を作る(`X-Debug-Now` で日付を戻す。9:00〜24:00 の時刻にする)。画像は EXIF なしの小さな JPEG(`/tmp/y_full.jpg`・`/tmp/y_blur.jpg`)
   ```sh
   dev=(-H "x-admin-token: $T" -H "x-dev-uid: sim_user")
   N="2026-12-01T12:00:00+09:00"   # きのうの昼(日付は「今日 - 1日」に合わせる)
   Y=$(curl -s -X POST $B/v1/shots "${dev[@]}" -H "x-debug-now: $N" -H 'content-type: application/json' -d '{"client_shot_id":"ls-sim-yesterday-1","tags":["昨日"],"place_label":"目黒区"}' | python3 -c "import sys,json; print(json.load(sys.stdin)['shot_id'])")
   curl -s -X PUT $B/v1/shots/$Y/full "${dev[@]}" -H "x-debug-now: $N" -H 'content-type: image/jpeg' --data-binary @/tmp/y_full.jpg
   curl -s -X PUT $B/v1/shots/$Y/blur "${dev[@]}" -H "x-debug-now: $N" -H 'content-type: image/jpeg' --data-binary @/tmp/y_blur.jpg
   curl -s -X POST $B/v1/shots "${dev[@]}" -H 'content-type: application/json' -d '{"client_shot_id":"ls-sim-today-1","tags":["今日"]}'
   ```
   (同じ ID で作り直す時は `client_shot_id` を変える。1日3枚まで)
3. シミュレーターで本物の Home を起動する(Apple サインインの代わりに `sim_user` で入り、プロフィールを自動で用意する)
   ```sh
   D=<シミュレーターの ID>
   SIMCTL_CHILD_LATTAG_DEV_ADMIN_TOKEN="$(cat ~/lattag-admin-token.txt)" xcrun simctl launch --console-pty $D com.tatsukikitagawa.laternew2 \
     -devUID sim_user -debugNoHandle -debugServerReveal YES -debugSeedProfile YES \
     -isSetupCompleted YES -onboardingCompleted YES -hasCompletedSurvey YES -hasSeenWelcomeOnboarding YES \
     -hasSeenAboutLaterIntro YES -isProfileSetupCompleted YES -appleUserID simapple -userName シム -userID sim_user
   ```
   - 数秒〜十数秒で、サーバーが選んだ1枚のひらく画面が出る(「YESTERDAY・12.01・12:00」「のせる」「自分だけ」「この写真を消す」)
   - コンソールの `[ServerReveal]` に、出さない理由(まだ前面でない・シートが出ている など)と `open()` の結果が出る
   - サーバー上の状態:`curl -s "$B/v1/shots/mine?day=<きのうの日付>" "${dev[@]}"` が `opened` になる
4. 「まだ」のぼかしの行は、別に確認する:`-debugRoute friendfeed`(段階 C の手順)
5. 電波がない状態:起動引数に `-devSimulateOffline YES` を足す(「電波が もどったら ひらきます」の確認)

つまずきやすい所
- `simctl openurl lattag://debug/...` は、システムの「"Lattag"で開きますか?」が出て、シミュレーターを操作できない間は消えない。出てしまったら `xcrun simctl shutdown $D && xcrun simctl boot $D` で消える。URL ではなく起動引数を使う
- ID を決める画面(「ID」)が出る時は `-debugNoHandle` が足りない
- シミュレーターでは、ボタンのタップをコマンドからできない。のせる・自分だけ・消すの操作は、iPhone で確認する

## iPhone でやる手順(段階 B2)
1. Debug で Run し、Lattag の Home を開く。時刻は本物のまま(LattagLab で「もどす」を押す)
2. 今日1枚、本物のシャッターで撮る。「ひらいています…」が少し出て、きのうの写真のひらく画面が出る(きのうの写真がない日は何も出ない)
3. 「のせる」を押す。LattagLab の「サーバーの状態を見る」で、きのうの分が `posted` になっていれば OK(「自分だけ」は `private`、「この写真を消す」は `deleted`)
4. 機内モードをオンにして撮る。8秒後に「電波が もどったら ひらきます」が出て、そのままホームに戻る。機内モードをオフにして、Today か Home にいるまま少し待つと、ひらく画面が出る
5. 手順4の途中で、DM やプロフィールを開いておく。閉じて Home に戻るまではひらく画面が出ず、戻ると出ることを確認する

結果と、Xcode のコンソール(`[ServerReveal]`・`[LattagSync]`・`[LattagReveal]`)のログを共有する。撮影は1日3枚までなので、手順2と4で2〜3枚使う

## iPhone でやる手順(招待リンク・dev)
前提:Debug で Run、Lattag にサインインずみ。コミット 9429bae 以降
1. Home で「リンクを送る」を押し、出た文を **メモ** に貼り付ける(リンクは `https://lattag-api-dev.aihack-tatsuki.workers.dev/i/<12文字>` の形)
2. メモの中のリンクをタップする。Lattag が開いて、招待のカード(名前・@ID・「Friend に なる」)が出る。自分のリンクなので「見つかりません」と出る場合は、リンクが開く仕組みは動いている
3. 招待を受ける確認は、別のアカウントが要る。それまでは、カードの表示とリンクが開くことまで確認する(テスト用ユーザーで受ける確認は Mac で済んでいる:`POST /v1/invites/<コード>/accept` を `x-dev-uid: sim_user` で呼ぶと Friend になる)
4. リンクが開かない時は、アドレスバーに直接入力せず、メモ・メッセージのリンクをタップする。LINE・Instagram のアプリ内ブラウザでは開かないことがある(招待ページの「アプリで 開く」を使う)。アプリを入れ直した直後は、iOS が `apple-app-site-association` を取るまで数分かかる
5. 結果と、Xcode のコンソールのログを共有する。招待ページの見た目は、iPhone の Safari で `https://lattag-api-dev.aihack-tatsuki.workers.dev/i/<コード>` を開いて確認できる

詳しい仕組み・本番(lattag.app を買ってから)の手順は `lattag-server/docs/invites.md`

## フェーズ 3(Friend の画面・一覧・申請・解除をサーバーにつなぐ)で済んだこと
DEBUG の API モードだけ。Release は今のまま。人の ID は **サーバーの uid**(CloudKit の記録名ではない)
- 申請を送る・来た申請・承認・断る・Friend 一覧・解除 → `FriendRequests` / `FriendCloud`(`CloudKit/LattagFriends.swift` を呼ぶ)
- 探す:**@ID の完全一致だけ**(名前では探せない。名前を打つと「@ID で さがして ください」)・QR・リンク(招待リンク `/i/<コード>`)
- Friend のプロフィール(空になる件):サーバーの `GET /v1/users/{uid}`(名前・@ID・アバター・タグ・SINCE・関係)とピン(`/pins` の画像)で埋める(`Today/V153/ProfileLoaderV153.swift`)
- 「…」メニュー:Friend をやめる・報告する・ブロック・ミュート → サーバーの API
- 通知(申請が来た・Friend になった・招待から Friend):受けたら Friend と申請を取りなおす
- Home の Friend の丸の列・申請の行:`FriendFeedStore` が Friend 一覧(アバター・共通の Friend)を持ち、オフラインでは前の分を出す
- 自分の名前・タグ・アイコンを、サーバーにそろえる(`syncMe`)

## Mac だけで確認する方法(フェーズ 3)
前提:段階 B2 の手順 1(`sim_user` を作る)が済んでいる。`T`・`B` は B2 の手順と同じ
1. テスト用の友だちを作る:`curl -s -X POST $B/admin/dev/bot/befriend -H "x-admin-token: $T" -H 'content-type: application/json' -d '{"to_uid":"sim_user","bot":"testbot"}'`
2. 申請を受ける側の確認:`curl -s -X POST $B/admin/dev/bot/request … -d '{"to_uid":"sim_user","bot":"mio4"}'`(先に `POST $B/admin/dev/bot -d '{"bot":"mio4"}'`)
3. Friend の画面(リクエスト | Friends | さがす)を開く:B2 手順 3 の起動に `-debugSheet friends` を足す(`inbox` なら申請の画面)
4. Friend のプロフィールを開く:同じ起動に `-debugProfileID bot_testbot`(その人の uid)
5. ピンを付ける:`curl -s -X POST $B/v1/shots/<shot_id>/pin -H "x-admin-token: $T" -H "x-dev-uid: bot_testbot" -H 'content-type: application/json' -d '{}'`(`bot_testbot` ののせた写真の ID は `GET /v1/feed`(`x-dev-uid: sim_user`)で分かる)
6. 申請の承認・解除などは、シミュレーターではタップできないので、`curl` で API を直接呼んで、サーバー側の結果を見る(`POST /v1/friend-requests/<id>/accept`、`DELETE /v1/friends/<uid>`)

## iPhone でやる手順(フェーズ 3)
1. Debug で Run し、サインインしておく。LattagLab で「つなぎなおす」を押して、自分の @ID が出ることを確認する
2. LattagLab の「テスト用の友だちを作る」で testbot と Friend になる。Home の Friend の丸の列に出ることを確認する
3. 「testbot から申請させる」(testbot とは別に、`mio4` などの bot を作ってから)→ Friend の画面の「リクエスト」に出る。「承認」を押す → Friends に移る
4. testbot のプロフィールを開く(丸を押す):名前・@ID・SINCE・Friend の印が出る。「…」から「Friend をやめる」「報告する」「ブロック」「ミュート」を試す(試したあとは、`bot/befriend` でまた Friend にできる)
5. Friend の画面の「さがす」で、`testbot` を入れる → 出る(日本語の名前を入れると「@ID で さがして ください」)
6. 招待リンクを別のアカウントで受ける確認(あれば):前の「iPhone でやる手順(招待リンク)」と同じ
7. 機内モードをオンにして Home を開く:前に取れた Friend の丸・申請が残っていること
8. 結果と、Xcode のコンソールのログ(`[FriendFeed]`)を共有する
