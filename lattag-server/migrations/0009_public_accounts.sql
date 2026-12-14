-- 鍵垢 / 公開垢(2026-12-07 ユーザーの 決定)。足すだけ(今の 表・列は 変えない)。
-- 今 いる 人は ぜんぶ 'private'(鍵)・ 今 ある 写真は ぜんぶ 'friends'(友だちだけ)→ 今の 人 ・ 今の 写真は 何も 変わらない。
-- 公開垢 = 9:00 以降 ・ 7日 以内の「公開」の 1枚を、承認なしで フォローした 人(と プロフィールを 見た 人)に 見せる。
-- 片方 だけの フォロー(follows)は 公開垢に かぎる。鍵に もどすと フォロワーは 全員 外れる(アプリと policy.ts が 守る)。
ALTER TABLE users ADD COLUMN visibility TEXT NOT NULL DEFAULT 'private';      -- 'private' | 'public'(zod で しばる)
ALTER TABLE users ADD COLUMN visibility_changed_at TEXT;
CREATE TABLE IF NOT EXISTS follows (
  follower TEXT NOT NULL,
  followee TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (follower, followee)
);
CREATE INDEX IF NOT EXISTS idx_follows_followee ON follows (followee, created_at);
ALTER TABLE shots ADD COLUMN audience TEXT NOT NULL DEFAULT 'friends';         -- 'friends' | 'public'
CREATE INDEX IF NOT EXISTS idx_shots_public ON shots (owner_uid, audience, state, posted_at);
ALTER TABLE notif_prefs ADD COLUMN new_follower INTEGER NOT NULL DEFAULT 1;
