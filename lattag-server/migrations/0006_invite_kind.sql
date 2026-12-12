-- 招待リンクの 種類:direct(LINE などで 送る・QR = ひらいて 即 Friend)/ story(ストーリーに 貼る = 申請制)。今までの リンクは direct
ALTER TABLE invites ADD COLUMN kind TEXT NOT NULL DEFAULT 'direct';
