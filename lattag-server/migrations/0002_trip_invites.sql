-- Trip の 合言葉 → 共有リンク(CKShare の URL)。公開DB の GroupInvite の かわり。
-- 合言葉が 合った 人(ログイン ずみ)だけに 返す。1つの Trip に 有効な 合言葉は 1つ(作りなおすと 前の 合言葉は 使えなく なる)
CREATE TABLE trip_invites (
  code TEXT PRIMARY KEY,
  trip_id TEXT NOT NULL,
  owner_uid TEXT NOT NULL,
  share_url TEXT NOT NULL,
  group_name TEXT NOT NULL DEFAULT '',
  member_count INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  expires_at TEXT NOT NULL
);
CREATE INDEX idx_trip_invites_trip ON trip_invites (trip_id);
CREATE INDEX idx_trip_invites_exp ON trip_invites (expires_at);
