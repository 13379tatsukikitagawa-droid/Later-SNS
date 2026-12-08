# Trip の 招待(2026-12-02・dev だけ)

## いま できて いる こと
- `PUT /v1/trip-invites/:tripId` 持ち主が 合言葉 + 共有リンクを 登録 / 作りなおし(前の 合言葉は 使えなく なる)
- `POST /v1/trip-invites/:tripId/rotate` 持ち主が KEY を 作りなおす(前の KEY と /t/<前の KEY> は すぐ 404・同じ KEY は 409 same_code・消す と 入れる は 1つの batch)。アプリの 設定「招待コードを作り直す」と QR の「…」
- `DELETE /v1/trip-invites/:tripId` 止める
- `POST /v1/trip-invites/resolve` 合言葉 → リンク。ログイン ずみ・まちがい 10回/時(ユーザー)・30回/時(IP)で 429。ない / 期限切れ / 止めた は 同じ 404
- 期限:Trip の 終わり + 1日(なければ 60日・いちばん 長くて 120日)。持ち主が 招待画面を ひらく たびに 更新
- アプリ:DEBUG ビルドだけ dev に つなぐ(`TripInviteAPI`)。Release は 今までの 公開DB の まま

## 案(まだ 実行しない)
### A. 公開DB の 古い 記録を 消す
1. アプリ側:新しい 合言葉の 登録は サーバーだけ(済)。前に 配った 合言葉は、持ち主が 招待画面を ひらいた 時に サーバーへ 自動で 移る(`serverPassphrase`)
2. しばらく(2〜4週間)ようすを 見て、`GroupInvite` の 記録を CloudKit Dashboard の Production で 一覧 → 件数を たしかめる
3. 持ち主の 端末が まだ 移して いない 分を 残さない ため、消す 前に アプリの 更新を 配って 移行の 割合を 見る(サーバーの `trip_invites` の 件数と 比べる)
4. `TripInviteAPI.legacyPublicFallback = false` を 配ってから、Dashboard で `GroupInvite` / `GroupInviteCard` を 全部 消す(1回の 手作業。起動時の 自動削除は 入れない)
5. 最後に Production スキーマから 型を 消すのは 急がない(消すと 古い アプリが エラーを 出す)

### B. publicPermission を `.none` に する
- 新しい Trip だけ:作る 時に `.none` で 作り、参加は「サーバーが 合言葉を 確かめる → 持ち主の 端末が サイレントプッシュで 参加者を 追加(userRecordID)」(`Debug/CKShareLabV152` で 2台の 確認が 先)
- すでに ある Trip:持ち主の 端末が 起動した 時に `.readWrite` → `.none` に 変える(いる メンバーは のこる・古い リンクは 使えなく なる ことを 実験で 確認ずみ)。変える 前に 持ち主へ お知らせ
