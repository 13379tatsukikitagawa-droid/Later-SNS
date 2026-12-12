-- 動画も 友だちに 動画で 届ける(720×960 ・ 約3.5Mbps ・ 10秒 約4.5MB ・ 上限 6MB)。
-- kind = 'photo' | 'video'。動画でも full / blur は 今までどおり ポスターの JPEG。mp4 は R2 の shots/<uid>/<id>/video.mp4
-- 足すだけ(今の 行は ぜんぶ 写真の まま ・ 古い アプリは kind を 送らない ので 写真)
ALTER TABLE shots ADD COLUMN kind TEXT NOT NULL DEFAULT 'photo';
ALTER TABLE shots ADD COLUMN video_key TEXT;
ALTER TABLE shots ADD COLUMN duration_ms INTEGER;
