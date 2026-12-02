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

## 本番(`lattag.app` を買ってから)
`lattag.app` は 2026-12-02 時点で**未登録**(.app のレジストリに存在しない)。
1. Cloudflare(使うアカウントは Apple の非公開メールのもの)の Domain Registration で `lattag.app` を買う(支払い方法の登録が要る)
2. 本番の Worker(`wrangler.toml` の `[env.production]`)に、カスタムドメイン `lattag.app` と `api.lattag.app` を割り当てる
3. `INVITE_ORIGIN = "https://lattag.app"`・`API_ORIGIN = "https://api.lattag.app"`
4. `Later 再度.entitlements` に `applinks:lattag.app` を足す(Release に入る)
5. アプリの招待リンクのドメインは、API とは別に Info.plist の `LattagInviteHost`(ビルド設定 `LATTAG_INVITE_HOST`)で持つ。本番の Release は `LATTAG_API_BASE_URL = https://api.lattag.app`・`LATTAG_INVITE_HOST = lattag.app` にする(いまの Release は両方とも空)
6. `APP_STORE_URL` に App Store の URL を入れる
