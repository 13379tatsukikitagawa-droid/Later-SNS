# 通報・運営(24時間以内に 対応)
すべて `x-admin-token: <ADMIN_TOKEN>` を つけて 呼ぶ。メールでは 知らせない(2026-12-08 の 決定 8:メールは 新しく 作らない)。毎日 1回 下を 見る。

1. 新しい 通報は `reports`(status=open)に 入る。ログには uid と 種類・理由だけ(本文・URL は 出さない)。
2. 確認:`GET /admin/reports?status=open`(1件ずつ)・ `GET /admin/shots/flagged`(写真ごとに まとめた 物。人数 ・ 理由 ・ 10分 見られる url。公開から 外した 物が 先)
3. 対応:
   - 写真 → `POST /admin/shots/{id}/takedown`(R2 から 消す)か、問題が なければ `POST /admin/shots/{id}/restore`(公開に もどし、その 写真の 通報は dismissed)
   - 人 → `POST /admin/users/{uid}/ban`(写真も 消す)か、名前 ・ アイコン だけ 初期に もどす `POST /admin/users/{uid}/reset-profile`(本文 `{ "name": true, "avatar": true }` ・ 省略は 両方 ・ 名前は @ID に もどる)
4. 通報した 人からは すぐ 見えなくなる(ミュートと 同じ)。相手には 知らせない
5. 公開の 写真は、持ち主 以外の ちがう 3人が 通報すると 自動で 公開(友だち 以外)から 外れる(`shots.public_hidden_at`)。数えるのは `reports.hide_vote = 1` の 通報 だけ:通報した 時に その 写真を 見られた(友だち か 公開の 道 ・ 持ち主との ブロック なし)・ アカウントが 3日 以上 前から ある 人。今 BAN / 退会 ・ 持ち主と ブロックの 間の 人は 数えなおしで 外れる(作り捨ての アカウントで 外せない ように)。数えない 通報も 一覧には 出る(`/admin/shots/flagged` の `reporters` は 全員 ・ `votes` は 数える 人)。友だちには 見える まま。本人には `/v1/shots/mine` の `publicHidden: true` で わかる。`restore` の あとは 新しい 3人で また 外れる
6. 公開の 写真の 自動の 画像チェック(Workers AI ・ CSAM Scanning Tool)は 入れて いない(ダッシュボードの 設定が 要る ・ 決定 7)

## 問い合わせ(アプリの 設定 > サポート ・ `POST /v1/support`)
- `GET /admin/support?status=open`(初期)| `handled` | `all`。古い 順 ・ 200件まで。uid ・ @ID ・ 種類(bug / account / safety / other)・ 本文 ・ アプリの 版
- 返事は アプリの 外。終わったら `POST /admin/support/{id}/handled`
- 退会すると その 人の 問い合わせは 消える

## 年齢(公開アカウント)
- 公開に する 時に 生まれ年を 1回 聞く(`PATCH /v1/me` の `birth_year` か `PUT /v1/me/visibility` の 本文)。18歳未満(今年 − 生まれ年 − 1 < 18 ・ 日本時間の 年)は `403 { error: "age", code: "age" }`(まだ 無い 時は `needsBirthYear: true` も)
- 生まれ年は 書きかえ できない(409 `birth_year_locked`)。まちがえた 人は 問い合わせ → 運営が D1 で `UPDATE users SET birth_year = NULL WHERE uid = ?` して もう一度 入れて もらう
- 前から 公開の 人が 18歳未満の 年を 入れると、その場で 鍵に もどる(フォロワーは 外れ、写真は 友だちだけ に)

## 夜の 通知
- 受ける 人の 0:00〜9:00 に 来た 申請 ・ 友だちに なった ・ フォローの 通知は `push_queue` に ためて、9:00 すぎの cron(毎時 5分)で 1人 1通(1件 = ふつうの 文 ・ 2件 以上 = `s52_push.nightDigest` の まとめ ・ kind `night_digest`)。朝までに 取り消し ・ ブロック ・ 退会 ・ 通知オフ に なった 物は 送らない
