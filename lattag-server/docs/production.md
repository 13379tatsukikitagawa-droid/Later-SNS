# 本番(production)の lattag-server

**2026-12-03 から `lattag.app` につないだ**(API = `https://api.lattag.app`・招待ページ/AASA = `https://lattag.app`。workers.dev のアドレスもしばらく残す)。アカウントは Apple の非公開メール(b8f2…)のもの。**学校のアカウント(c07b…)と、今の `later-social` / 本番の古い D1 には触らない。**

## 作ったもの(2026-12-02・無料枠)
| 何 | 名前 |
|---|---|
| Worker | `lattag-api`(`https://lattag-api.aihack-tatsuki.workers.dev`) |
| D1 | `lattag-prod`(`c5222362-f67f-46c9-9bbf-2a52cf866bf5`・migration 0001〜0004 を適用ずみ) |
| R2 | `lattag-media-prod`(非公開) |
| cron | `5 * * * *`(`wrangler.toml` の production に書いてある。deploy すると登録される) |

dev(`lattag-api-dev` / `lattag-dev` / `lattag-media-dev`)とは別物。dev のデータはコピーしない(本番は空から始まる)。

## dev の道具が本番に入らないようにしている所
| 道具 | 止め方 | テスト |
|---|---|---|
| `X-Debug-Now`(時計を進める) | `ENV` が dev / test のときだけ効く | `test/production.test.ts` |
| `X-Dev-Uid`(dev ログイン) | `ENV` が dev / test のときだけ効く。それ以外は無視 → ふつうの認証(401) | 同上 |
| `/admin/dev/*`(testbot) | `ENV` が dev / test 以外は 404 | 同上 |
| `/admin/push-test`・`/v1/dev/push-test` | `ENV` が dev 以外は 404 | 同上 |
- `ENV` が未設定・まちがった値でも、上の道具は効かない(安全側)。テストで `production` と未設定の両方を確かめている
- アプリ側の DEBUG 専用の画面(LattagLab・testbot の画面・ADMIN_TOKEN の Keychain)は、Release のアプリに入らない

## APNs のキー(dev と本番で別)
| 環境 | Key ID | 種類 | 使う場所 |
|---|---|---|---|
| dev | `UYHN3T9ZLD` | Sandbox のみ | `lattag-api-dev` の secret(`--env dev`)。`APNS_ENVIRONMENT = "development"` |
| 本番 | `5AN2SXUZ9N` | Sandbox & Production | `lattag-api` の secret(`--env production`)。`APNS_ENVIRONMENT = "production"` |
- Worker の secret は **環境ごとに別**(`--env dev` と `--env production`)。コードは Key ID を選ばず、その Worker に入っている 1つのキーを使う。だから、dev に 本番のキーを、本番に dev のキーを入れない限り、まざらない
- dev のキー(Sandbox のみ)は、本番のプッシュ(App Store / TestFlight のビルドの端末)には送れない。本番のキー(両方)は、開発ビルドの端末(Sandbox)にも送れる。ただし、開発ビルドの端末は dev の Worker につなぐ(`LATTAG_API_BASE_URL` が dev)ので、通常は dev のキーで足りる
- 端末のトークンの種類(`development` / `production`)は、アプリが `POST /v1/devices` で一緒に送る(Debug = development・Release = production)。Worker は、その種類のサーバー(APNs の sandbox / 本番)に送る
- キー(`.p8`)のファイルは、どこにも commit しない。なくしたら、Apple Developer で新しく作って、`wrangler secret put` し直す(古いキーは取り消す)

## デプロイ前の点検
```sh
cd ~/"Later 再度"/lattag-server
npm run check:prod        # wrangler.toml の production に dev の値が混ざっていないか + 型 + 本番のテスト
```

## デプロイずみ(2026-12-03)
- `https://lattag-api.aihack-tatsuki.workers.dev`(バージョン `a6930d6a`・`preview_urls = false` でバージョンごとの別アドレスは作らない)
- 秘密の値(5つ)は入れてある(`wrangler secret list --env production` で名前だけ見える)
- 確認ずみ:`/health` 200・ログインなし 401・dev ログイン(`X-Dev-Uid`)401・`/admin/dev/*` と push-test 404・`X-Debug-Now` 無視・`/admin/reports` は本番の ADMIN_TOKEN だけ 200(token なし・dev の token は 403)・招待ページ(ないコード)404・AASA 200・本番 DB は空のまま
- まだ確かめていないこと:本物の Firebase のトークンでのログイン(Release のアプリを本番に向けてから)・本番のプッシュ(TestFlight / App Store のビルドが要る)

## 手順
1. ✔ D1・R2 の作成と migration(済み)
2. **秘密の値を入れる**(あなたがターミナルでやる。値は画面に出さない)
   ```sh
   cd ~/"Later 再度"/lattag-server
   umask 077
   # 運営用の合言葉(dev とは別の値)。ファイルに保存して、そのまま Worker に入れる
   openssl rand -hex 32 | tr -d '\n' > ~/lattag-admin-token-prod.txt
   npx wrangler secret put ADMIN_TOKEN --env production < ~/lattag-admin-token-prod.txt
   # 写真の署名用(どこにも保存しない。作ってそのまま入れる)
   openssl rand -hex 32 | tr -d '\n' | npx wrangler secret put MEDIA_SIGNING_SECRET --env production
   # APNs(キーのファイルの場所を KEY に入れる。Key ID はファイル名 AuthKey_XXXXXXXXXX.p8 から取る)
   KEY=~/Downloads/AuthKey_XXXXXXXXXX.p8
   basename "$KEY" .p8 | sed 's/^AuthKey_//' | tr -d '\n' | npx wrangler secret put APNS_KEY_ID --env production
   printf '%s' 'G79GN2S2U5' | npx wrangler secret put APNS_TEAM_ID --env production
   npx wrangler secret put APNS_PRIVATE_KEY --env production < "$KEY"
   ```
   - APNs のキーは、Apple Developer の Keys で「Sandbox と Production の両方」に使えるものか確認する(開発用だけなら、本番用に新しく作る)
3. デプロイと確認(私がやる):`npm run check:prod` → `npx wrangler deploy --env production` → `/health`・401・dev の道具が効かないこと・招待ページ・AASA
4. ドメインを買ったあと:`routes = [{ pattern = "api.lattag.app", custom_domain = true }]` を足し、`API_ORIGIN` / `INVITE_ORIGIN` を本番のドメインに変える。アプリの Release の `LATTAG_API_BASE_URL` / `LATTAG_INVITE_HOST` と、`Later 再度.entitlements` の `applinks:` も合わせる(`docs/invites.md`)

## 2026-12-03 の更新
- migration `0004_handle_changed.sql`(@ID を変えた日時)を dev・本番の両方に適用。`PATCH /v1/me` が `handle` を受ける(14日に1回・かぶると 409 `handle_taken`・早すぎると 409 `too_soon`)。`DELETE /v1/devices`(ログアウトで通知を止める)を追加。`DELETE /v1/me` で招待・合言葉・使った記録も消える
- Release のアプリを本番(このアドレス)に向けた(`Docs/release-checklist.md`)

## 本番に切りかえる前に残っていること
- Release のアプリの接続先は空のまま(今までの CloudKit と古い Worker)。向けるのはあなたが決めてから
- 通報メールの受け口(Email Workers・`docs/moderation.md`)
- 本番のプッシュは TestFlight / App Store のビルドでしか確かめられない(本番の APNs のトークンは開発ビルドでは取れない)
- 今の CloudKit の Friend の移行(`/v1/migrate/*`)

## 2026-12-03:lattag.app につないだ
- Cloudflare(アカウント b8f2…)で `lattag.app` を購入 → `wrangler.toml` の `[env.production]` に Custom Domain を2つ(`api.lattag.app`・`lattag.app`)。`workers_dev = true` のままなので `lattag-api.aihack-tatsuki.workers.dev` も動く
- `API_ORIGIN = https://api.lattag.app`・`INVITE_ORIGIN = https://lattag.app`(新しく出す署名つき写真 URL と招待リンクがこの形になる。古い workers.dev の URL も同じ Worker なので動く)
- アプリの Release:`LATTAG_API_BASE_URL = https://api.lattag.app`・`LATTAG_INVITE_HOST = lattag.app`・`Later 再度.entitlements` に `applinks:lattag.app`(workers.dev の `applinks:` は古い招待リンク用に残す)。Debug は dev のまま
- 確認ずみ:`https://api.lattag.app/health` 200・`https://lattag.app/.well-known/apple-app-site-association` 200(`G79GN2S2U5.com.tatsukikitagawa.laternew2`・`/i/*`)・`https://lattag.app/i/<ないコード>` 404・`X-Dev-Uid` は 401・`/admin/dev` は 403
- Apple 側の確認は、App ID `com.tatsukikitagawa.laternew2` の Associated Domains が有効なことだけ(下の「やること」)

## 2026-12-04:v161 カバー・名前の絵文字(dev だけ・本番は まだ)
- migration `0005_cover.sql`(`users.cover_shot_id`・`users.name_emoji`)を **dev にだけ** 適用し、`lattag-api-dev` にだけ deploy した。**本番の D1 にも Worker にも まだ 入れていない**
- `PATCH /v1/me`:`coverPhotoId`(自分が のせた 写真 = shots の id か client_shot_id・のせて いない/ほかの 人の 写真は 400 `bad_cover`・`null` で はずす)と `nameEmoji`(🌙🫧🍋📷🎧🌷 か 空・ほかは 400 `bad_emoji`)
- `GET /v1/me`・`GET /v1/users/:uid`:`nameEmoji`・`coverUrl`・`coverTakenAt`(署名つき URL)。`/v1/users/:uid` は `avatarDate` と、Friend の 時だけ `stats {shots, kept}`
- cron:カバーに して いる 写真は 7日たっても 消さない
- 本番に 出す 手順(あなたの OK の あとに 私が やる):`npx wrangler d1 migrations apply DB --env production --remote` → `npm run check:prod` → `npx wrangler deploy --env production`。**migration を 先に**(先に deploy すると 新しい 列が なくて プロフィールが 500 に なる)
- Release の アプリは 本番を 向く ので、本番に 出す 前の 間は `PATCH /v1/me` の `coverPhotoId`/`nameEmoji` を 古い サーバーが 無視する(エラーには ならない・端末の 表示だけ のこる)

## 2026-12-04:lattag.app の トップに LP を出した
- LP(`APP-Later2` リポジトリの **ルート**の `index.html`・`faq.html`・`privacy.html`・`terms.html`・`404.html`・`assets/`。`lp/` は 移転用の スタブ 3つ だけ)を `lattag-server/site/` に 入れた(66ファイル・約 4.9MB)。更新する 時は `site/` を 差しかえて `npm run check:prod` → `npx wrangler deploy --env production`
- しくみ:`wrangler.toml` の `[env.production.assets]`(`run_worker_first = true`)で Worker が 先に 全部を 受け、`src/site.ts` が **lattag.app の GET / HEAD で 予約パス いがい**だけ 静的ファイルに 回す。予約パス:`/i/ /t/ /v1/ /v2/ /m/ /admin /health /.well-known/ /apple-app-site-association`。`api.lattag.app`・workers.dev・POST は 今までどおり Worker
- `/privacy` `/terms` `/faq` は `privacy.html` などを 返す(`/privacy.html` は `/privacy` に 307 で 転送される)。LP に ない パスは LP の `404.html`(404)。招待の ないコード(`/i/<コード>`)は 今までどおり 404 の 招待ページ
- dev には 入れない(`check:prod` が 点検)。GitHub Pages の Custom domain は 使わない(使うと 招待と AASA が こわれる)
- アプリの 利用規約・プライバシーの リンク(`LegalLink`)は まだ `…github.io/APP-Later2/terms.html`・`privacy.html`。`https://lattag.app/terms`・`/privacy` に かえる か どうかは 別に 決める

## 2026-12-08:段階52(年齢 ・ 通報で 公開から 外す ・ 問い合わせ)を 出す 順番(dev も 本番も 同じ)
**この 順番を 守る:① migration 0010 → ② Worker → ③ iOS(段階50 の 版)**
1. `npx wrangler d1 migrations apply <DB> --env <dev|production> --remote`(`0010_safety_support.sql`)。**Worker より 先**:Worker は `shots.public_hidden_at` ・ `users.birth_year` ・ `reports.hide_vote` ・ `support_messages` ・ `push_queue` を 読む。先に deploy すると フィード ・ 自分の 写真 ・ プロフィールが `no such column` で 500 に なる
2. `npm run check:prod` → `npx wrangler deploy --env <dev|production>`
3. 段階50 の アプリを 出す。**②〜③ の 間**、今 配って いる アプリ(段階47 の `LattagFollowsS47.setVisibility`)は 生まれ年を 送らない ので、鍵 → 公開 は 403 `age` に なり 画面は「失敗」と だけ 出る(決定 6 で サーバーが 断る のが 正しい ・ 公開を 鍵に もどす ことは できる)。②と ③は できる だけ 同じ 日に する
- ③ を ② より 先に しない:段階50 の アプリは 古い サーバーに `PATCH /v1/me {birth_year}` を 送り、古い サーバーは だまって すてる(200)。アプリは「送った」と 覚えるので、② の あと 公開に する 時 403 `needsBirthYear` に なる(段階50 側で 403 `needsBirthYear` を 受けたら もう一度 送る ように して おくと 安全)
- 0010 より 前に 公開に した 人(生まれ年 なし)は、生まれ年を 入れる まで **鍵と 同じに 扱う**(`policy.ts` の `isPublicAccount`:公開の 写真は 友だち 以外に 出ない ・ 新しい フォロー ・ 公開の 写真は できない ・ `GET /v1/me` に `visibility` が 付かない)。フォロワーと 写真の `audience` は 消さない ので、18歳 以上の 年を 入れれば そのまま もどる。18歳未満の 年を 入れたら その場で 鍵に もどす(フォロワーも 外す)
