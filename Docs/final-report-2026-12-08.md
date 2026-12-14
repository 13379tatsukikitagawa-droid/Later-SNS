# 夜の 仕上げ(2026-12-08 ・ 段階49〜62)

- 監査:全画面の スクショ ・ 最新アプリの 研究 ・ 統一感 ・ 足りない 要素 → 指摘 153件。決めた ことは scratchpad の decisions.md(日本だけ ・ iPhone だけ ・ チャットは 案A+B ・ 公開は 18歳以上 など)。
- 審査の 穴(段階50 ・ 51 ・ 52):退会で Apple 失効と Firebase 削除 ・ PrivacyInfo ・ iPhone だけ ・ 写真ごとの 通報(3人で 公開から 外す)・ ストーリーの「…」・ ブロック一覧と 解除 ・ 問い合わせ(アプリ → Worker)・ 公開に する 時の 生まれ年 ・ DM の 入口を 閉じる ・ 友だちの 数を 出さない ・ 名前の なりすまし ・ 回数制限 ・ 夜の 通知は 9:00 に まとめる。
- 本番:バックアップ `~/lattag-backups/lattag-prod-20261208-0308.sql` → migration 0010 → Worker f13a43fd。
- 土台(段階53 ・ 54):共通の 部品(DesignSystem/README.md)・ 文言(9:00 の 1文を 本当の 動きに ・ のこり時間 ・ 時刻 ・ わかち書き)。
- 画面(段階55〜61):チャットを ChatKit 1つに(ミルクの 吹き出し ・ ステッカーの リアクション ・ ガラスの 入力)・ Trip の 券を TripPass 1つに ・ Home ・ Friends ・ 撮る/ひらく ・ 設定/共有/はじめて を 共通の 部品へ。
- 片づけ(段階62):呼ぶ 所の ない 古い 画面と 部品 ・ 使わない 緑を 消した。
- テスト:LaterTests + UI 1362件 通過(スキップ 1)・ サーバー 201件 ・ Release ビルド 通過。

ユーザーが する こと:
- Firebase の Apple プロバイダに Services ID ・ Key ID ・ 秘密鍵が 入って いるか(退会の 失効に 要る ・ 無くても 2回目の 長押しで 退会は できる)。
- App Store Connect:出す 国を 日本に ・ App Privacy の 答えを PrivacyInfo に 合わせる ・ 年齢の 区分。
- 規約 ・ プライバシー:`lattag-server/site/terms.html` ・ `privacy.html` を 書き直した。github.io の 公開先へ 反映するか。
- 実機で:チャットの 長押し ・ ダブルタップ、搭乗ゲート、動画、撮った あとの 軽さ。
