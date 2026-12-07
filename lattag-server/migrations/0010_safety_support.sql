-- 段階52(2026-12-08 の 決定 6 ・ 7 ・ 8):年齢 ・ 問い合わせ ・ 通報で 公開から 外す ・ 夜の 通知の まとめ。足すだけ(今の 表 ・ 列は 変えない)。
-- 今 いる 人 ・ 今 ある 写真は 何も 変わらない(birth_year は 空 ・ public_hidden_at は 空)。

-- 決定 6:公開に 切りかえる 時に 1回 聞く 生まれ年(西暦 4桁)。空 = まだ 聞いて いない。18歳未満は 公開に できない(follows.ts)
ALTER TABLE users ADD COLUMN birth_year INTEGER;

-- 決定 8:アプリの 中の 問い合わせ(メールは 新しく 作らない)。運営は GET /admin/support で 読む
CREATE TABLE IF NOT EXISTS support_messages (
  id TEXT PRIMARY KEY,
  uid TEXT NOT NULL,
  kind TEXT NOT NULL,                 -- 'bug' | 'account' | 'safety' | 'other'(zod で しばる)
  body TEXT NOT NULL,                 -- 1〜2000字
  app_version TEXT,
  created_at TEXT NOT NULL,
  handled_at TEXT                     -- 運営が 処理した 時(空 = まだ)
);
CREATE INDEX IF NOT EXISTS idx_support_open ON support_messages (handled_at, created_at);
CREATE INDEX IF NOT EXISTS idx_support_uid ON support_messages (uid);

-- 決定 7:同じ 写真に 別の 3人が 通報 → 公開(友だち 以外)から 外す。友だちには 見える まま。運営が 見て もどす か 消す
ALTER TABLE shots ADD COLUMN public_hidden_at TEXT;
-- 外す 数に 入れる 通報か(1 = 通報した 時に その 写真を 見られた ・ 持ち主との ブロック なし ・ アカウントが 3日 以上 前から ある)。
-- 0 の 通報も 運営の 一覧には 出る(外す 数に 入れない だけ)。今 ある 通報は 0(さかのぼって 数えない)
ALTER TABLE reports ADD COLUMN hide_vote INTEGER NOT NULL DEFAULT 0;
-- 通報の 集計(1枚ごとに 何人か)
CREATE INDEX IF NOT EXISTS idx_reports_target ON reports (target_type, target_id, status);

-- 夜(0:00〜9:00)の 申請 ・ 友だちに なった ・ フォローの 通知は ここに ためて、9:00 すぎの cron で 1人 1通に まとめて 送る
CREATE TABLE IF NOT EXISTS push_queue (
  to_uid TEXT NOT NULL,
  kind TEXT NOT NULL,                 -- 'request' | 'accepted' | 'invite_accepted' | 'follow'
  from_uid TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (to_uid, kind, from_uid)
);
