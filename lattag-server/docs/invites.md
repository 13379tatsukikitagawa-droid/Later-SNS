# 招待リンク(Friend の招待)

友だちに `https://<サーバー>/i/<コード>` を送る。Lattag が入っていればアプリが開いて「Friend になる」、入っていなければ招待ページが出る。

## しくみ
| 何 | どこ | 中身 |
|---|---|---|
| リンクを作る | `POST /v1/invites` | 使えるリンクがあればそれを返す。`{ "regenerate": true }` で前のリンクをぜんぶ止めて作りなおす。1人 5つまで |
| 止める | `DELETE /v1/invites/:code` | 作った人だけ |
| 中身を見る | `GET /v1/invites/:code`(ログインなし) | 名前・@ID・アバター・タグだけ。`noindex` |
| 受ける | `POST /v1/invites/:code/accept` | **その場で Friend**。招待した本人に通知(APNs・`invite_accepted`) |
| 招待ページ | `GET /i/:code`(ログインなし) | 名前・@ID・[アプリで 開く](`lattag://i/<code>`)・[App Store で 入手](`APP_STORE_URL` が空の間は「準備中」) |
| Universal Links | `GET /.well-known/apple-app-site-association` | `/i/*` だけをこのアプリ(`G79GN2S2U5.com.tatsukikitagawa.laternew2`)に結びつける。`application/json`・リダイレクトなし |

## 悪用されにくくする点
- コード:12文字(54種類の文字)= 約 10²¹ 通り。推測できない
- 期限 7日・使える回数 10回・同じ人は1つのコードを1回だけ(Friend を外されても同じリンクでは戻れない)
- 受ける側:まちがい(無効・期限切れ・止めた・回数いっぱい・自分・ブロック・外されたあと)はすべて同じ `404`。まちがいは 1時間に 10回(ユーザー)/ 30回(IP)で `429`
- 招待ページ:IP ごとに 1分 60回。名前は HTML エスケープ。`noindex`・`no-store`・`referrer: no-referrer`
- 外すとき:招待した人は、ふつうの Friend 解除(`DELETE /v1/friends/:uid`)で外せる。外された人は同じリンクでは戻れない

## dev(今)
- ドメインは持たない。`INVITE_ORIGIN` は dev の workers.dev(`wrangler.toml` の `[env.dev.vars]`)
- アプリは Debug ビルドだけ、Associated Domains に `applinks:lattag-api-dev.aihack-tatsuki.workers.dev` を足している(`Later 再度.Debug.entitlements`。Release の `Later 再度.entitlements` は変えていない)
- Release は `LATTAG_API_BASE_URL` が空なので、招待リンクを作らない・受けない(今のまま)

### Universal Links を iPhone で確かめるときの注意
- 届いたリンクを **メッセージ・メモ・Safari のアドレスバーから** タップすると、アプリが開く。**同じドメインのページの中のリンクをタップ**したり、アドレスバーに直接入力して開くと、Safari のままのことがある(iOS の仕様)
- LINE・Instagram などのアプリ内ブラウザは、Universal Links が開かないことがある。招待ページの [アプリで 開く](`lattag://i/<code>`)で開く
- アプリを入れ直した直後は、iOS が `apple-app-site-association` を取るまで数分かかることがある。開発用に、端末の 設定 → デベロッパ → Associated Domains Development をオンにして、entitlements のドメインに `?mode=developer` を付ける方法もある(Debug ビルドだけ)

## 本番(`lattag.app`・2026-12-03 につないだ)
- 招待リンクは `https://lattag.app/i/<コード>`。AASA は `https://lattag.app/.well-known/apple-app-site-association`(チーム ID `G79GN2S2U5`)
- API は `https://api.lattag.app`。Release のアプリは `LATTAG_API_BASE_URL = https://api.lattag.app`・`LATTAG_INVITE_HOST = lattag.app`・`Later 再度.entitlements` に `applinks:lattag.app`
- のこり:`APP_STORE_URL`(App Store の URL が決まったら)。Release の端末で Universal Links が開くことの確認(TestFlight のビルドが要る)

## 2026-12-04:プレビューカードの 絵(og:image)
- `/i/<コード>`(ないコードの 404 ページも)に `og:image`(`<INVITE_ORIGIN>/og/invite.jpg`・1200×630)・`og:url`・`og:site_name`・`twitter:card=summary_large_image` を 足した。LINE などの カードに 絵が 出る
- 絵は Worker が 返す(`GET /og/invite.jpg`・ログインなし・`/og/` は 予約パス)。dev でも 同じ。作りなおす 時は `python3 scripts/make-og-invite.py`(Pillow・macOS の ヒラギノ角ゴシック)→ `src/og_invite.ts`
- アプリの 共有文のリンクは `https://<INVITE_ORIGIN のホスト>/i/<コード>?openExternalBrowser=1`(LINE の アプリ内ブラウザでは Universal Links が ひらかない ため。QR・保存する リンクには つけない)。古い `/u/<handle>`(firebaseapp.com)の リンクは 新しく 作らない(受けるのは のこす)

## 2026-12-04(v164):送る文 と リンクカード
- 送る文:`{名前}が Lattag で待ってる` + 改行1つ + `https://<ホスト>/i/<コード>`(空行・説明・日付・時刻・`?openExternalBrowser=1` なし)。Trip は `「{Trip名}」の写真、みんなで撮ろう` + 改行1つ + 今の `/t/<KEY>`(リンクの 移行は まだ)
- カード:アプリが SwiftUI で 1200×630 の JPEG を 描いて、共有の 前に `PUT /v1/invites/:code/card`(本人だけ・`image/jpeg`・1200×630 ちょうど・400KB 以下。ちがえば 400、他人・ない・止めた・期限切れは 404、30回/時)で 上げる。R2 の `og/i/<コード>.jpg`。`GET /og/i/<コード>.jpg`(ログインなし・なければ 404)
- `/i/<コード>` の og:image:カードが あれば `/og/i/<コード>.jpg`、なければ 固定の `/og/invite.jpg`。og:title `{名前}から Lattag の招待`・og:description `撮った写真は、あしたの9:00 にいっしょにひらく。`
- カードが 消える とき:リンクを 止めた・作りなおした・7日で 期限切れ(cron)・退会・BAN。管理画面:`DELETE /admin/invites/:code/card`(`x-admin-token`)→ 固定の 絵に もどる
- LINE の 中(userAgent に ` Line/`)では、ページの JavaScript が `?openExternalBrowser=1` を つけて `location.replace`(サーバーの 302 では しない)
- 固定の 絵 `og/invite.jpg`:アプリの Debug「シェアカード」(`-debugExportShareCards YES`)で 書き出した `friend_fixed.jpg`(名前なし・日付なし)を `python3 scripts/embed-og-invite.py <jpg>` で `src/og_invite.ts` に 入れる(前の `make-og-invite.py` は 使わない)
- dev に deploy ずみ。**本番は まだ**(TestFlight の 前に まとめて)

## 2026-12-04(v165b):リンクの 種類(direct / story)
- `invites.kind`(migration `0006_invite_kind.sql`・`TEXT NOT NULL DEFAULT 'direct'`)。今までの リンクは ぜんぶ direct
- `POST /v1/invites` に `{ "kind": "story" }`(省略・知らない 値は direct)。同じ 種類の 使える リンクを 使いまわす・`regenerate` も 種類ごと(story を 作りなおしても direct は 止まらない)。返事に `kind`
- `GET /v1/invites/:code` に `kind`
- accept:**direct** = 今までどおり その場で Friend(`invite_accepted` を 招待した 人へ)/ **story** = Friend には ならず 申請(`friend_requests` に pending・`request` の 通知「〇〇さんから申請が来ました」)→ 招待した 人が 承認で Friend(申請した 人へ `accepted`)。返事は `{status:"requested"}`。同じ 人の 2回目は `requested`(通知は 1回)。相手(リンクの 持ち主)が すでに こちらへ 申請して いたら すぐ Friend
- アプリ:LINE など で 送る リンク・QR = direct(`LattagInvite.myLink`)/「ストーリーに 貼る」= story(`LattagInvite.storyLink`)
- dev だけ(migration も dev のみ)。本番は あなたの OK の あと:`wrangler d1 migrations apply DB --env production --remote` → `check:prod` → `deploy`(migration を 先に)
