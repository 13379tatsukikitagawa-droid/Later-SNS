-- S116:Lattag に いる 人(0人の Home の「Lattagにいる人」・ GET /v1/users/discover)。足すだけ(今の 列 ・ 行は 変えない)。
-- active_day:最後に Home(GET /v1/feed)を ひらいた 日(UTC の YYYY-MM-DD ・ 日 だけ = 何時に ひらいたかは 持たない)。
--   NULL = まだ Home に 来て いない(はじめての 設定の とちゅう)→ 一覧に 出さない。
--   この migration の 前の 人:撮った ことが ある 人は 最後に 撮った 日で 埋める(撮った = 設定を 終えて いる)。ほかは 次に Home を ひらいた 時。
ALTER TABLE users ADD COLUMN active_day TEXT;
UPDATE users SET active_day = (SELECT MAX(s.taken_day) FROM shots s WHERE s.owner_uid = users.uid) WHERE active_day IS NULL;
CREATE INDEX IF NOT EXISTS idx_users_active ON users (active_day, created_at, uid);
