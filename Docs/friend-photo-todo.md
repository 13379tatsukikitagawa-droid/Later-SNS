# 友だち写真(lattag-server)あとでやることのメモ(2026-12-02)

## 段階 C のあとに残っていること
- **Friend のプロフィールが空になる**:Home のきのう画面で、サーバーの Friend の投稿カード(`friendID` = サーバーの uid)を押すと、プロフィール(`FriendProfileV147`)が CloudKit の ID で人を探すため空になる。サーバーの `GET /v1/users/{uid}` と `/pins` で埋める(`HomeV64Host.swift` の人の登録部分。別会話の未コミットがあるファイル)
- **「まだ」の行にぼかし写真**:部品 `PendingBlurRowV153`(`Today/V64/`)は作ってあるが、`FriendsTabV110.swift` の「まだ」の行に差しこむのは B2(同じく別会話の未コミットがあるファイル)
- **撮った直後に、サーバーが選んだ1枚がひらく流れ**:`TodayView.swift` の `waitForReveal` / `revealTarget(ordinal:)` を `LattagReveal.open()` につなぐ(B2)。それまで DEBUG の API モードでは、きのうの写真は LattagLab の「ひらく」でだけひらく
- **消灯(0:00〜9:00)の画面**:今は投稿が出ないだけ。専用の画面は未作成
- **`#` で返す(`/v1/shots/:id/replies`)・ピン・1年のこす**:API はあるがアプリ側は未接続
- **Friend・申請の画面**(`FriendRequests` / `FriendCloud` など)は、まだ CloudKit と古い Worker のまま。サーバーへの切りかえと、公開DB からの移行(ck-link / ck-friends)は ①のフェーズ 3
- **DM** はサーバー側は完成。アプリ側は応急処置で隠したまま
- **本番(production)の lattag-server**:未作成。`wrangler.toml` の production は placeholder。作るまで Release の `LATTAG_API_BASE_URL` は空 = 今までの動き
- **Trip の招待カード(`GroupInviteCard`)**:友だちの移行のあとでサーバー経由にする
- **iPhone 実機での確認(あとに回したもの)**:段階 B(ひらく → のせる)、機内モードでの送信待ちの列

## Mac だけで確認する方法(段階 C)
1. `~/lattag-admin-token.txt` に dev の ADMIN_TOKEN がある前提
2. テスト用ユーザーと友だちを作る(curl。値は画面に出さない)
3. シミュレーターを起動:
   `SIMCTL_CHILD_LATTAG_DEV_ADMIN_TOKEN="$(cat ~/lattag-admin-token.txt)" xcrun simctl launch booted com.tatsukikitagawa.laternew2 -devUID sim_user -debugRoute friendfeed`
   (`-devSimulateOffline YES` を足すと、電波がない状態の確認)
