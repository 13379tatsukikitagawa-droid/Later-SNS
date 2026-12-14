-- 段階91:友だちの 投稿に コメント ・ シール ・ チャットで 送る。足すだけ(今の 列 ・ 行は 変えない)。
-- 見えるのは その 投稿が 見える 人(持ち主の 友だち ・ ブロックなし ・ 見る 人の 9:00〜24:00)だけ。サーバーが 読む たびに たしかめる。
-- 投稿が 消えたら(7日 ・ 本人が 消す ・ 退会)コメントと シールも 消す。

-- コメント(だれでも 見える ・ 300字まで ・ 消せるのは 書いた 人 と 投稿の 持ち主)
CREATE TABLE post_comments (
  id TEXT PRIMARY KEY,
  shot_id TEXT NOT NULL,
  owner_uid TEXT NOT NULL,
  author_uid TEXT NOT NULL,
  client_id TEXT NOT NULL,
  text TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX idx_post_comments_shot ON post_comments (shot_id, created_at);
CREATE UNIQUE INDEX idx_post_comments_client ON post_comments (author_uid, client_id);

-- シール(1人 1枚 / 投稿 ・ 位置は 写真の 中の 0〜1 ・ 角度は -20〜20°)
CREATE TABLE post_stickers (
  shot_id TEXT NOT NULL,
  owner_uid TEXT NOT NULL,
  author_uid TEXT NOT NULL,
  kind TEXT NOT NULL,
  x REAL NOT NULL,
  y REAL NOT NULL,
  rot REAL NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (shot_id, author_uid)
);

-- DM で 送った 投稿(読む 時に 受けた 人が 見られるかを たしかめる ・ 見られなければ 写真の URL を 出さない)
ALTER TABLE messages ADD COLUMN post_shot_id TEXT;
ALTER TABLE messages ADD COLUMN post_owner_uid TEXT;
