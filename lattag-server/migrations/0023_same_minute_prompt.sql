-- S118L:Same Minute(1日 1回の 同じ 10分)・ みんなの お題。足すだけ(今の 表 ・ 列は 変えない)。
-- notif_prefs.moment:Same Minute の 通知(初期 オン ・ 行が ない 人は DEFAULT_PREFS で オン)
ALTER TABLE notif_prefs ADD COLUMN moment INTEGER NOT NULL DEFAULT 1;
-- shots.prompt_key:「お題で撮る」で 撮った 1枚の お題の 日(YYYY-MM-DD ・ 撮った 日と 同じ 時 だけ 入る)。ない = NULL
ALTER TABLE shots ADD COLUMN prompt_key TEXT;
-- moment_sent:その 日 ・ その tz に もう 送った(cron が 2回 送らない)。7日で 消す
CREATE TABLE IF NOT EXISTS moment_sent (
  day TEXT NOT NULL,
  tz TEXT NOT NULL,
  sent_at TEXT NOT NULL,
  PRIMARY KEY (day, tz)
);
