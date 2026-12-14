-- lattag-server D1。時刻は すべて UTC の ISO 文字列(例 2026-12-01T01:00:00.000Z)
CREATE TABLE users (
  uid TEXT PRIMARY KEY,
  handle TEXT NOT NULL UNIQUE COLLATE NOCASE,
  display_name TEXT NOT NULL,
  avatar_key TEXT,
  avatar_updated_at TEXT,
  tags_json TEXT NOT NULL DEFAULT '[]',
  tz TEXT NOT NULL DEFAULT 'Asia/Tokyo',
  terms_version TEXT NOT NULL,
  created_at TEXT NOT NULL,
  banned_at TEXT,
  deleted_at TEXT
);

CREATE TABLE friend_requests (
  id TEXT PRIMARY KEY,
  from_uid TEXT NOT NULL,
  to_uid TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('pending','accepted','declined','cancelled')),
  created_at TEXT NOT NULL,
  decided_at TEXT
);
CREATE INDEX idx_req_to ON friend_requests (to_uid, status);
CREATE UNIQUE INDEX uq_req_pending ON friend_requests (from_uid, to_uid) WHERE status = 'pending';

CREATE TABLE friendships (
  uid_a TEXT NOT NULL,
  uid_b TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (uid_a, uid_b)
);
CREATE INDEX idx_fr_b ON friendships (uid_b);

CREATE TABLE blocks (blocker TEXT NOT NULL, blocked TEXT NOT NULL, created_at TEXT NOT NULL, PRIMARY KEY (blocker, blocked));
CREATE TABLE mutes  (muter TEXT NOT NULL, muted TEXT NOT NULL, created_at TEXT NOT NULL, PRIMARY KEY (muter, muted));

CREATE TABLE shots (
  id TEXT PRIMARY KEY,
  owner_uid TEXT NOT NULL,
  client_shot_id TEXT NOT NULL,
  taken_at TEXT NOT NULL,
  taken_day TEXT NOT NULL,
  unlock_at TEXT NOT NULL,
  open_until TEXT NOT NULL,
  expires_at TEXT NOT NULL,
  tags_json TEXT NOT NULL DEFAULT '[]',
  place_label TEXT,
  song_json TEXT,
  state TEXT NOT NULL CHECK (state IN ('sealed','opened','posted','private','deleted')),
  full_key TEXT,
  blur_key TEXT,
  opened_at TEXT,
  posted_at TEXT,
  pinned_at TEXT,
  kept_at TEXT,
  kept_until TEXT,
  deleted_at TEXT,
  UNIQUE (owner_uid, client_shot_id)
);
CREATE INDEX idx_shots_owner_day ON shots (owner_uid, taken_day);
CREATE INDEX idx_shots_expire ON shots (expires_at);
CREATE INDEX idx_shots_open_until ON shots (open_until);

CREATE TABLE tag_replies (
  id TEXT PRIMARY KEY,
  shot_id TEXT NOT NULL,
  from_uid TEXT NOT NULL,
  tag TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX idx_replies_shot ON tag_replies (shot_id);

CREATE TABLE invites (
  code TEXT PRIMARY KEY,
  owner_uid TEXT NOT NULL,
  created_at TEXT NOT NULL,
  expires_at TEXT NOT NULL,
  revoked_at TEXT
);

CREATE TABLE reports (
  id TEXT PRIMARY KEY,
  reporter_uid TEXT NOT NULL,
  target_type TEXT NOT NULL CHECK (target_type IN ('user','shot','reply','message')),
  target_id TEXT NOT NULL,
  reason TEXT NOT NULL CHECK (reason IN ('nudity','violence','bullying','spam','self_harm','minor_safety','other')),
  note TEXT,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','actioned','dismissed')),
  created_at TEXT NOT NULL,
  handled_at TEXT
);

CREATE TABLE messages (
  id TEXT PRIMARY KEY,
  conv_id TEXT NOT NULL,
  sender_uid TEXT NOT NULL,
  receiver_uid TEXT NOT NULL,
  client_msg_id TEXT NOT NULL,
  body TEXT NOT NULL,
  created_at TEXT NOT NULL,
  expires_at TEXT NOT NULL,
  UNIQUE (sender_uid, client_msg_id)
);
CREATE INDEX idx_msg_conv ON messages (conv_id, created_at);
CREATE INDEX idx_msg_expire ON messages (expires_at);

CREATE TABLE ck_links (
  uid TEXT PRIMARY KEY,
  ck_user_id TEXT NOT NULL UNIQUE,
  created_at TEXT NOT NULL
);
CREATE TABLE ck_friend_claims (
  uid TEXT NOT NULL,
  other_ck_user_id TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (uid, other_ck_user_id)
);

-- 通知の 宛先。今の social-worker と 同じ APNs の 端末トークン(FCM では ない)。env = development | production
CREATE TABLE devices (
  uid TEXT NOT NULL,
  token TEXT NOT NULL,
  env TEXT NOT NULL DEFAULT 'production',
  updated_at TEXT NOT NULL,
  PRIMARY KEY (uid, token)
);

-- 回数の 制限(Rate Limiting バインディングの かわりに D1 で 数える。テストが しやすい)
CREATE TABLE rate_hits (
  scope TEXT NOT NULL,
  id TEXT NOT NULL,
  bucket INTEGER NOT NULL,
  n INTEGER NOT NULL,
  PRIMARY KEY (scope, id, bucket)
);
