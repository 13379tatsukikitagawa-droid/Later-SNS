# Release のアプリを本番の lattag-server に向ける(2026-12-03・12-04 に lattag.app へ更新)

Release(TestFlight / App Store のビルド)は `https://api.lattag.app`(本番の API)につながる。招待リンクは `https://lattag.app/i/<コード>`。Debug は今までどおり dev(`lattag-api-dev`)。workers.dev(`lattag-api.aihack-tatsuki.workers.dev`)も同じ Worker なので古いリンクは動く

## ビルド番号のルール(2026-12-04 から)
- `CURRENT_PROJECT_VERSION` は「**日付 + 2けたの連番**」(例:`2026120401`、同じ日の次は `2026120402`)。`MARKETING_VERSION` は 1.0 のまま
- 6か所(アプリの Debug / Release・ウィジェット・テストなど `project.pbxproj` の全部)を **同じ番号にそろえる**
- App Store Connect に上げた番号より、必ず大きくする。最後に上げた番号:`2026120402`

## Release で変わること
- 接続先:`LATTAG_API_BASE_URL`(Release)= `https://api.lattag.app`・`LATTAG_INVITE_HOST` = `lattag.app`。`Later 再度.entitlements` に `applinks:lattag.app`(workers.dev の `applinks:` は古い招待リンク用に残す)
- `SocialBackend`:Release でも API(接続先が入っている版)。Friend・申請・写真の送信・ひらく・招待リンク・Trip の合言葉は、すべて本番のサーバー
- **登録**:サインインと初回設定のあとで、名前・@ID・利用規約の版(`2026-12-01`)を本番に登録(`LattagAccount`)。@ID が重なったら 3回再試行 → だめなら「@ID を かえて ください」(@ID を変えるシート)
- **通知**:端末のトークンを本番に登録。`env`(development / production)は**ビルド設定ではなく、実際に署名に入った `aps-environment`**(`embedded.mobileprovision`)で決める。Xcode から実機に入れた Release は開発用のプロビジョニング → `development`・TestFlight / App Store のビルドは `embedded.mobileprovision` がない → `production`。サーバーも、申告と違う宛先で通ったら `devices.env` を自動で直す。ログアウトで解除
- **退会**:本番のアカウント(写真・Friend・DM・招待・R2 の写真)を先に消す。消せなければ止まって「もう一度」。そのあと端末のデータを消す
- 古い Worker(later-social)には つながない(API の版では)

## Release で「変わらない / 触っていない」もの
- Trip(CloudKit の共有ゾーン)・ME・Recap は今のまま
- 古い公開DB(GroupInvite・Friendship・ConnectionRequest・DirectMessage など)は触っていない(読むだけ。新しい書き込みはしない)
- 今の CloudKit の Friend は移していない → **新しい版を入れると Friend の一覧は空から始まる**
- DM を隠す変更(1ad2498)はそのまま
- dev の道具(testbot・時計を進める・dev ログイン・LattagLab)は Release に入っていない(ビルドの中身で確認ずみ)

## 受け入れていること
- 新しい版にした日の「きのうの写真」(更新前に撮ったもの)は、サーバーにないのでひらかない(その日だけ)
- Trip を作る時の「友だちに招待カード」は送らない(合言葉か QR で招待する)

## 出す前に、あなたがやること
1. **App Store Connect の App Privacy**:写真・名前・@ID・端末トークンを、Cloudflare のサーバーで扱うと答える(「Friend に見せるため」「アカウント」)。プライバシーポリシーのページにも、サーバーに預かるものと 7日で消えることを書く
2. **Sign in with Apple のトークン失効**(退会時):Firebase の Apple プロバイダに Services ID と Key が入っているか確認(入っていなければ、退会は Apple 側に失効の通知が行かない)
3. **本番のプッシュ**:TestFlight のビルドを実機に入れて、本番のキー(5AN2SXUZ9N)で届くか確認(下の手順)
4. **配布は、あなたがやる**(私は TestFlight にも App Store Connect にも出さない)

## 元に戻す方法
`Later 再度.xcodeproj` の Release の `LATTAG_API_BASE_URL` と `LATTAG_INVITE_HOST` を空にしたビルドを出す(今までの CloudKit と古い Worker の動きに戻る。本番のデータは残る)

## iPhone(実機)でやる手順:Release(本番)
前提:Apple ID が 1つなので、Friend の申請と招待リンクで Friend になる確認は、別の人と本番でやる必要がある。ここでは 1人でできる所まで
1. Xcode でスキームの Run の Build Configuration を **Release** にして、実機に Run する(終わったら Debug に戻す)。Arguments に `-logAPNs YES -logAuth YES` を足すとログが見える
2. サインインして初回設定を終える → 本番に登録される。Mac で確認(読むだけ・値は出さない):
   `cd ~/"Later 再度"/lattag-server && npx wrangler d1 execute lattag-prod --remote --env production --command "SELECT handle, display_name, created_at FROM users"`
3. 通知の許可を出す → 端末のトークンが登録される:`... --command "SELECT env, substr(token,1,8) t, updated_at FROM devices"`(Xcode から入れた Release は `env` が **`development`**。TestFlight のビルドなら `production`。コンソールの `[APNs] サーバーに 端末を 登録(env = …)` と同じ)
4. 写真を 1枚撮る → `... --command "SELECT state, taken_day, (full_key IS NOT NULL) full, (blur_key IS NOT NULL) blur FROM shots"` で `sealed`・full/blur が揃っている
5. あした 9:00 のあと、もう 1枚撮る → きのうの写真がひらく画面が出る。「のせる」→ `state` が `posted`
6. Home の「リンクを送る」で出るリンクが `https://lattag.app/i/…` になっていること(送る文は「〇〇が Lattag で待ってる」+ リンクだけ)。メモに貼ってタップ → Lattag が開く(自分のリンクなので「見つかりません」でもよい)
7. 設定 → ログアウト → もう一度サインイン:Friend・写真の控えが消えて、また登録ずみで入れる(`SELECT COUNT(*) FROM devices` がログアウトで減る)
8. (退会の確認は最後に)設定 → アカウントを消す → `users` から消える。**本番の自分のアカウントが消えるので、最後に**
9. 機内モードで Home を開く:前の Friend の分が残る・撮ると待ち列に入って、電波が戻ると送られる

## v159 Friend 0人の Home(C 奥から来る)で 使わなくなった コード(消さずに のこす)
- `Today/V152/ZeroFriendsHomeV156.swift` の `ZeroFriendsHomeV156`(撮る前)。`ZeroFriendsSentV156` は DEBUG の `-debugZeroState sent` で まだ 使う
- `EmptyFriendsV134`(v156 から 使っていない)
- サンプル写真は `Media.xcassets/SampleScene_*`(顔の 写らない 景色・物 5枚。ユーザーの 写真は 使わない)

## v161 プロフィールの 頭(カバー + A 文字の輪)で 使わなくなった コード(消さずに のこす)
- `ProfileIdentityV152`(ななめの チェキ・テープ・タグの シール・大きな 名前・SINCE)と `TagStickerV149`・`ProfileHeroCardV147`(いまは どの 画面からも 使わない)
- `ProfileV143View` の `developing`(アイコンを かえた 時の チェキの 現像)と `ProfileV82Host.developChekiV149`(呼ばなく した)。カバーを かえた 時の 現像は `ProfileCoverV161`
- サーバー(`lattag-server`)の v161 は dev だけ。本番に 出す 手順は `lattag-server/docs/production.md`

## 公開前の手順:招待の土台(段階8・F-D-04・F-Z-04)
**本番(api.lattag.app・本番の D1・CloudKit Production)・TestFlight は、あなたの OK のあと(決めてほしいこと 24)。** ここまでは dev だけで作って確かめた。順番を守らないと、本番で「LINE は即友だち・ストーリーは申請」がくずれる

### いまの差(2026-12-07)
- 本番の D1 は migration 0001〜0004 だけ。**0005(カバー)・0006(リンクの種類 direct / story)・0007(通知の種類ごとのオフ)は dev だけ**
- 0006 のない本番は `kind` を知らない → ストーリーの「申請のリンク」を頼んでも direct(即友だち)のリンクを返す。アプリは「story と名のらない返事」を受けとらない(SNS には出さない)ので、ストーリーに貼る・共有シート(リンクを送る)は本番では「リンクを作れませんでした」になる(即友だちのリンクが SNS に流れることはない)。初回設定の［LINEで送る］(direct だけ)・QR は 0006 がなくても動く
- 本番の `wrangler.toml` に `APP_STORE_URL` がない → 招待ページの主ボタンは押せない「App Storeで入手(準備中)」のまま
- 新しいサーバーを先に deploy すると、列がなくてプロフィールなどが 500 になる(**migration が先**)

### 手順(OK のあと・この順番で)
1. 本番の D1 に migration を入れる:`cd lattag-server && npx wrangler d1 migrations apply DB --env production --remote`(0005・0006・0007)
2. `npm run check:prod`(dev の道具が入っていない・型・本番のテスト)
3. `[env.production.vars]` に `APP_STORE_URL = "https://apps.apple.com/app/id<本番のID>"` を入れる(公開前は TestFlight の公開リンクでもよい。**値は本人が決める**)
4. `npx wrangler deploy --env production`
5. 確かめる(読むだけ):
   - `https://lattag.app/.well-known/apple-app-site-association` が 200・`/i/*` だけ・`G79GN2S2U5.com.tatsukikitagawa.laternew2`
   - `https://lattag.app/i/<ないコード>` が 404・「このリンクは使えません」・［アプリで@IDをさがす］
   - 自分の招待リンクのページ:いちばん目立つライムが「App Storeで入手」(押すとリンクをコピーしてから App Store)・2番目が「アプリで開く」・下に「入れたら、このリンクをもう一度押してね」
   - ストーリー用のリンクのページ:「申請すると、〇〇に届きます。〇〇が承認したら友だちです」・タグが出ない
6. アプリの `AppLinks.storeURL`(`id6797838593`)が本番の App Store の ID と同じかを見る(ちがえばアプリも直す)

### TestFlight で通しで試す4本(OK のあと・2台 / 2人で)
1. **LINE**:初回設定の［LINEで送る］→ 相手が LINE でリンクを押す → アプリが開く → すぐ友だち(承認なし)→ あしたの 9:00 にいっしょにひらく
2. **QR**:プロフィールの QR を読む → すぐ友だち
3. **ストーリー**:0人 Home の［ストーリーに貼る］→ 見た人がリンクを押す → **申請になる**(すぐ友だちにならない)→ 承認で友だち。承認するまで写真は見えない
4. **ページから入手**:アプリのない端末で招待リンクを開く → ［App Storeで入手］→ 入れる → 招待リンクをもう一度押す(か、貼りつける)→ サインインの直後に「〇〇からの招待」→ 初回設定の友だちの段で 1タップでつながる
- 4本とも、つながった人が通知で知らされること・数がどこにも出ないことも見る

### のこり(答え待ち)
- ストーリーのリンクの回数(いまは direct と同じ 10回)と 1日の申請数:決めてほしいこと 6
- 招待ページのアイコン(いまは出す):決めてほしいこと 2
- ［撮って招待］の撮ったあとの招待シート:決めてほしいこと 5(撮りきった日は、今の招待カードを開くようにだけ直した)
