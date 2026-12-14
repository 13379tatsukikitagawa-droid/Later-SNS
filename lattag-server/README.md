# lattag-server

Lattag の Friend・写真・DM の 新しい サーバー(Cloudflare Workers + D1 + R2。Hono・zod)。
**12/17 まで 本番を さわらない**:`social-worker`・本番の D1・CloudKit の Production スキーマは 変えない。ここは dev だけを 動かす。

## 作った もの(フェーズ 1)
- `migrations/0001_init.sql`(表)・`src/`(API・権限 `policy.ts`・時刻 `clock.ts`・署名つき URL `signing.ts`・通知 `push.ts`・cron `cron.ts`)
- 通知は **今の APNs 直接**(`src/apns.ts` は social-worker から コピー)。FCM は 使わない
- 回数の 制限は Rate Limiting バインディングでは なく D1(`rate_hits`)で 数える(テストが しやすい ため)
- テスト:`npm test`(`node:test` + `node:sqlite` の D1 かわり + R2 の にせもの。26件)

## ローカルで 動かす
```sh
npm install
npm test                                   # 26件
printf 'MEDIA_SIGNING_SECRET=localsecret\nADMIN_TOKEN=localadmin\n' > .dev.vars
npx wrangler d1 migrations apply lattag-dev --local --env dev
npx wrangler dev --env dev --local --port 8799
```

## あなたが やる こと(dev。production は 12/17 の あと)
1. `npx wrangler logout` → `npx wrangler login`(使う アカウントで)→ `npx wrangler whoami` で 確認
2. `npx wrangler d1 create lattag-dev` → 出た `database_id` を `wrangler.toml` の `[env.dev]` に 入れる
3. `npx wrangler d1 migrations apply lattag-dev --remote --env dev`
4. `npx wrangler r2 bucket create lattag-media-dev`(公開しない・r2.dev も ONに しない)
5. 秘密(値は ここに 書かない):
   ```sh
   openssl rand -base64 48 | npx wrangler secret put MEDIA_SIGNING_SECRET --env dev
   openssl rand -base64 48 | npx wrangler secret put ADMIN_TOKEN --env dev
   npx wrangler secret put APNS_KEY_ID --env dev
   npx wrangler secret put APNS_TEAM_ID --env dev
   npx wrangler secret put APNS_PRIVATE_KEY --env dev      # .p8 の 中身
   ```
6. `npx wrangler deploy --env dev` → 出た URL を `wrangler.toml` の `API_ORIGIN`(dev)に 入れて もう一度 deploy

## 通知が 実機に 届くか(フェーズ 1 の 最初の 確認)
APNs の 端末トークンが 要る。手に 入れる 方法(どれか):
- 今の アプリの ログ / 今の `social-worker` の D1 の `devices`(読むだけ):`npx wrangler d1 execute later-social --remote --command "SELECT token, env FROM devices LIMIT 5"`
```sh
curl -sS -X POST "$API/admin/push-test" -H "x-admin-token: $ADMIN_TOKEN" -H 'content-type: application/json' \
  -d '{"token":"<端末トークン>","env":"development"}'
```
- `{"result":"ok"}` → 届く。端末に「dev からの テスト通知です」が 出る
- `skip` → APNs の 秘密が 未設定 / `fail`・`gone` → `reason`(BadDeviceToken・TopicDisallowed など)を 教えて ください。**届かなかった 時だけ** FCM に 切りかえる 案を 出します

## production(12/17 の あと。書いて あるだけ)
`wrangler.toml` の `[env.production]` に D1・R2・ドメイン(`api.lattag.app`)を 入れて、同じ 手順を `--env production` で。`ENV="production"` の 間は `X-Debug-Now` と `/v1/dev/*`・`/admin/push-test` は 無効。
