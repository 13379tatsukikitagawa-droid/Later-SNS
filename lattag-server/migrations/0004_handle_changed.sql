-- @ID を かえた 日時(14日に 1回の きまりを サーバーでも まもる)
ALTER TABLE users ADD COLUMN handle_changed_at TEXT;
