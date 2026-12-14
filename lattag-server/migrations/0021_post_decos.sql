-- 段階109:デコる(プリクラの ように 友だちの のせた 写真に スタンプ ・ ひとこと ・ ペンを 貼る)。足すだけ(今の 列 ・ 行は 変えない)。
-- 見えるのは その 投稿が 見える 人(コメントと 同じ 決まり)。1人 3つ / 写真 ・ 写真ごと 30 まで(サーバーが 数える)。
-- 位置は 写真の 中の 0〜1(x = 幅 ・ y = 高さ)・ 大きさ 0.4〜3 ・ 角度 -180〜180°。中身(payload)は サーバーが 決まった 形だけ 通す JSON。
-- 投稿が 消えたら(7日 ・ 本人が 消す ・ 退会)デコも 消す。消せるのは 貼った 人 と 投稿の 持ち主。
CREATE TABLE post_decos (
  id TEXT PRIMARY KEY,
  shot_id TEXT NOT NULL,
  owner_uid TEXT NOT NULL,
  author_uid TEXT NOT NULL,
  client_id TEXT NOT NULL,
  kind TEXT NOT NULL,
  payload TEXT NOT NULL,
  x REAL NOT NULL,
  y REAL NOT NULL,
  scale REAL NOT NULL,
  rot REAL NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX idx_post_decos_shot ON post_decos (shot_id, created_at);
CREATE INDEX idx_post_decos_author ON post_decos (shot_id, author_uid);
CREATE UNIQUE INDEX idx_post_decos_client ON post_decos (author_uid, client_id);
