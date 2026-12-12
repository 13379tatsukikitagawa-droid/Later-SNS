-- v143:連絡先から さがす。メールの HMAC だけを 持つ(メールそのものは 持たない)。**12/17 まで 流さない**
CREATE TABLE IF NOT EXISTS contact_keys (
  uid TEXT PRIMARY KEY,
  key_hash TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS contact_keys_hash ON contact_keys(key_hash);
-- 1人 1日 5回まで(連絡先の 総当たり よけ)
CREATE TABLE IF NOT EXISTS contact_lookups (
  uid TEXT NOT NULL,
  day TEXT NOT NULL,
  n INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (uid, day)
);
