-- F-G-02:通知の 種類ごとの オン・オフ(1人 1行)。行が ない 人は ぜんぶ 今までどおり(lastcall だけ 初期 オフ = アプリと 同じ)。
-- サーバーが 送る 4種類との 対応:request → friend_request / accepted・invite_accepted → friend_accepted / dm → dm。
-- trip_invite・trip_chat・opened・lastcall は 端末(または CloudKit)で 出す 通知。ここには 端末どうしで そろえる ために 置くだけ。
-- 足すだけ(今の 表・列は 変えない)
CREATE TABLE IF NOT EXISTS notif_prefs (
  uid TEXT PRIMARY KEY,
  friend_request INTEGER NOT NULL DEFAULT 1,
  friend_accepted INTEGER NOT NULL DEFAULT 1,
  dm INTEGER NOT NULL DEFAULT 1,
  trip_invite INTEGER NOT NULL DEFAULT 1,
  trip_chat INTEGER NOT NULL DEFAULT 1,
  opened INTEGER NOT NULL DEFAULT 1,
  lastcall INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL
);
