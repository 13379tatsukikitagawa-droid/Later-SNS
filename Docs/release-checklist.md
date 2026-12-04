# Release のアプリを本番の lattag-server に向ける(2026-12-03・12-04 に lattag.app へ更新)

Release(TestFlight / App Store のビルド)は `https://api.lattag.app`(本番の API)につながる。招待リンクは `https://lattag.app/i/<コード>`。Debug は今までどおり dev(`lattag-api-dev`)。workers.dev(`lattag-api.aihack-tatsuki.workers.dev`)も同じ Worker なので古いリンクは動く

## ビルド番号のルール(2026-12-04 から)
- `CURRENT_PROJECT_VERSION` は「**日付 + 2けたの連番**」(例:`2026120401`、同じ日の次は `2026120402`)。`MARKETING_VERSION` は 1.0 のまま
- 6か所(アプリの Debug / Release・ウィジェット・テストなど `project.pbxproj` の全部)を **同じ番号にそろえる**
- App Store Connect に上げた番号より、必ず大きくする。最後に上げた番号:`2026120401`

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
