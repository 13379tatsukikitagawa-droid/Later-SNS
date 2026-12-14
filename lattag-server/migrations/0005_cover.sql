-- v161:プロフィールの カバー(自分が のせた 写真の ID)と 名前の となりの 絵文字(決まった 6つだけ)
-- cover_shot_id = shots.id(自分の 写真)。cron は カバーに 使って いる 写真を 7日で 消さない
ALTER TABLE users ADD COLUMN cover_shot_id TEXT;
ALTER TABLE users ADD COLUMN name_emoji TEXT NOT NULL DEFAULT '';
