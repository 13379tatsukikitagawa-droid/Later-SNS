-- v148 S8:Trip の コード(OSA-7Q2K)。足すだけ。今の 表は 変えない。
CREATE TABLE IF NOT EXISTS trip_codes (
  code TEXT PRIMARY KEY,          -- ハイフンなし 7文字(OSA7Q2K)。動いている 間は かぶらない
  trip_id TEXT NOT NULL,          -- LaterGroup.id(小文字 UUID)
  uid TEXT NOT NULL,              -- 作った 人
  key TEXT NOT NULL,              -- 参加に 使う KEY(ページ ・ ログには 出さない)
  group_name TEXT NOT NULL DEFAULT '',
  dates TEXT NOT NULL DEFAULT '',
  members INTEGER NOT NULL DEFAULT 0,
  revoked INTEGER NOT NULL DEFAULT 0,   -- 1 = 止めた(resolve は 「見つかりません」)
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL     -- Trip が 終わった 次の 日(cron で 消える)
);
CREATE UNIQUE INDEX IF NOT EXISTS trip_codes_trip ON trip_codes(uid, trip_id);
CREATE INDEX IF NOT EXISTS trip_codes_exp ON trip_codes(expires_at);
-- 回数の 制限(10分の 窓)
CREATE TABLE IF NOT EXISTS code_hits (
  scope TEXT NOT NULL,            -- ru / ri(resolve の ユーザー / IP)・ mu(管理)
  id TEXT NOT NULL,
  bucket INTEGER NOT NULL,
  n INTEGER NOT NULL,
  PRIMARY KEY (scope, id, bucket)
);
