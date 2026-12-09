-- 名前 か @ID で さがす(GET /v1/users/search)。足すだけ(今の 列 ・ 行は 変えない)。
-- discoverable:「名前で 見つかる」(v94)。初期 オン = アプリの privacy.discoverableByName の 初期値と 同じ。
--   オフの 人は 名前 ・ @ID の 前方一致では 出ない(@ID ぴったり では いつでも 見つかる = by-handle と 同じ)。
-- name_key:名前の さがす 用の 形(NFKC ・ 小文字 ・ カタカナ → ひらがな ・ 空白なし)。名前を 変えた 時に Worker が 書く。
--   この migration の 前の 人は NULL(cron が 少しずつ 埋める ・ 埋まる までは lower(display_name) で さがす)。
ALTER TABLE users ADD COLUMN discoverable INTEGER NOT NULL DEFAULT 1;
ALTER TABLE users ADD COLUMN name_key TEXT;
