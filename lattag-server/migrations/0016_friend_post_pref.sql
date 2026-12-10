-- 段階91:友だちの 投稿 ・ コメント ・ ステッカーの 通知(push の post / comment / sticker)の オン・オフ。初期 オン。
-- 足すだけ(今の 表・列は 変えない)。行が ない 人は DEFAULT_PREFS(オン)
ALTER TABLE notif_prefs ADD COLUMN friend_post INTEGER NOT NULL DEFAULT 1;
