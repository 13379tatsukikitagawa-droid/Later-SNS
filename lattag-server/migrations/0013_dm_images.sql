-- 段階82:1対1(DM)の 写真。足すだけ(今の 列 ・ 行は 変えない)。
-- 写真は R2 の dm/<送った人の uid>/<メッセージの id>.jpg(Exif などは サーバーでも 取る)。見るのは 2人 だけ
-- (GET /v1/dm/:uid が 友だちを たしかめて から 10分の 署名つき URL を 出す)。
-- 写真 だけの 1通は body = ''。7日で cron が 行と いっしょに R2 からも 消す ・ 友だちを やめる / ブロック / 退会 でも 消す。
ALTER TABLE messages ADD COLUMN image_key TEXT;
ALTER TABLE messages ADD COLUMN image_w INTEGER;
ALTER TABLE messages ADD COLUMN image_h INTEGER;
