-- 段階80:Trip を つくる 時に えらんだ 友だち への 招待(お知らせの Trip の 行)。足すだけ(今の 表 ・ 列は 変えない)。
-- 送れるのは Trip の 持ち主(trip_invites に KEY を 登録した 人)から 友だち だけ。共有リンクは ここに 持たない
-- (受け取った 本人が お知らせを 読む 時に trip_invites から 引く = KEY を 作りなおしても 同じ 行で 入れる)。
-- 1つの Trip に 1人 1行(何回 送っても ふえない)。退会で 両方向 消す(me.ts)
CREATE TABLE IF NOT EXISTS trip_friend_invites (
  id TEXT PRIMARY KEY,
  trip_id TEXT NOT NULL,
  from_uid TEXT NOT NULL,
  to_uid TEXT NOT NULL,
  created_at TEXT NOT NULL,
  UNIQUE (trip_id, to_uid)
);
CREATE INDEX IF NOT EXISTS idx_trip_friend_invites_to ON trip_friend_invites (to_uid, created_at);
CREATE INDEX IF NOT EXISTS idx_trip_friend_invites_from ON trip_friend_invites (from_uid);
