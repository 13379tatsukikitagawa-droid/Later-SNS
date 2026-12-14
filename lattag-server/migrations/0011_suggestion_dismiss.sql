-- おすすめの 友だち(知り合いかも ・ 2026-12-09 の 決定):×で 消した 人を おぼえる。足すだけ(今の 表 ・ 列は 変えない)。
-- uid = 消した 本人 ・ other = 出さなく する 人。1度 消したら もう 出さない(退会で 両方向 消す ・ me.ts)
CREATE TABLE IF NOT EXISTS suggestion_dismissals (
  uid TEXT NOT NULL,
  other TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (uid, other)
);
CREATE INDEX IF NOT EXISTS idx_sugg_dismiss_other ON suggestion_dismissals (other);
