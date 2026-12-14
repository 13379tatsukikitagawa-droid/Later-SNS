-- 段階98:撮る 時の ひとこと(1行 ・ 140字 まで ・ 制御文字 なし)。フィードの のせた 投稿と まだの カードで 写真の 上に 出す
-- (タグ ・ 曲と 同じく ひらく 前から 見える)。今日の のぞき見(today-preview)・ 公開の 道には 出さない。古い アプリは 送らない(NULL)
ALTER TABLE shots ADD COLUMN caption TEXT;
