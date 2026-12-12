-- 招待リンク(lattag.app/i/<code>):使える 回数と、だれが 使ったか
ALTER TABLE invites ADD COLUMN max_uses INTEGER NOT NULL DEFAULT 10;
ALTER TABLE invites ADD COLUMN used_count INTEGER NOT NULL DEFAULT 0;
-- 1つの コードを 同じ 人が 2回 使えない(Friend を 外された あとに 同じ リンクで もどれない)
CREATE TABLE invite_uses (
  code TEXT NOT NULL,
  uid TEXT NOT NULL,
  used_at TEXT NOT NULL,
  PRIMARY KEY (code, uid)
);
CREATE INDEX idx_invites_owner ON invites (owner_uid);
