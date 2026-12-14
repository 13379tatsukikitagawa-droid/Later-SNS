-- 段階95:予告(Lattag の ストーリー)。まだ ひらいて いない 自分の 1枚を、友だちの Home の 丸に 出す。
-- 1人 1つ(のせなおすと 置きかえ)。写真は 持たない(shots の blur_key = 撮った 時に のせた 32px 以下の ぼかし を 使う)。
-- ひらく 時刻(shots.unlock_at = 次の 9:00)で 切れる。写真を 消した ・ 退会 ・ 7日の 片づけ(cron)でも 消える
CREATE TABLE IF NOT EXISTS teasers (
  owner_uid  TEXT PRIMARY KEY,
  shot_id    TEXT NOT NULL,
  kind       TEXT NOT NULL CHECK (kind IN ('sealed', 'guess')),
  created_at TEXT NOT NULL,
  expires_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS teasers_expires ON teasers (expires_at);
CREATE INDEX IF NOT EXISTS teasers_shot ON teasers (shot_id);
