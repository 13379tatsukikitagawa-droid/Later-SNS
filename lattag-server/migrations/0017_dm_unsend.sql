-- 段階91:1対1 の 送信取り消し(送った 人 だけ)。行は のこして 印 だけ(本文 ・ 写真 ・ 投稿は 消す)。
-- 読む 時に 取り消しの 印として 返し、もう 1台の 端末や 相手の 画面からも 消える
ALTER TABLE messages ADD COLUMN unsent_at TEXT;
