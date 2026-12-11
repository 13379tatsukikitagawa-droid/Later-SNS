-- 段階96:写真(端末の ライブラリ)から えらんだ カバー。R2 の covers/<uid>/<時刻>.jpg(Exif なし ・ 2MB まで)。
-- cover_shot_id(のせた 写真)と どちらか 1つ。見せて よいのは 本人と Friend だけ(公開の 道には 出さない)
ALTER TABLE users ADD COLUMN cover_key TEXT;
