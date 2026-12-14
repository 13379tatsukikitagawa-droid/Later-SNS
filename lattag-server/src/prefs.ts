import type { Env } from "./types.ts";
import type { PushKind } from "./push.ts";

// F-G-02:通知の 種類ごとの オン・オフ。名前は アプリの NotifPrefs(NotificationsV111.swift)と そろえる + dm + new_follower(0009 ・ 公開垢の フォロー)。
export const PREF_KEYS = ["friend_request", "friend_accepted", "dm", "trip_invite", "trip_chat", "opened", "lastcall", "new_follower", "friend_post", "moment"] as const;      // S118L:moment = Same Minute(0023)
export type PrefKey = (typeof PREF_KEYS)[number];
export type Prefs = Record<PrefKey, boolean>;

/** 行が ない 人の 値(今までどおり ぜんぶ 届く。lastcall は アプリと 同じ 初期 オフ) */
export const DEFAULT_PREFS: Prefs = { friend_request: true, friend_accepted: true, dm: true, trip_invite: true, trip_chat: true, opened: true, lastcall: false, new_follower: true, friend_post: true, moment: true };

/** サーバーが 送る 4種類 → どの スイッチで 止まるか */
export const PUSH_PREF: Record<PushKind, PrefKey> = { request: "friend_request", accepted: "friend_accepted", invite_accepted: "friend_accepted", dm: "dm", follow: "new_follower", trip_invite: "trip_invite",
  post: "friend_post", comment: "friend_post", deco: "friend_post" };      // 段階91:友だちの 投稿 ・ コメント(0016)・ 段階109:デコ

export async function readPrefs(env: Env, uid: string): Promise<Prefs> {
  const r = await env.DB.prepare(`SELECT ${PREF_KEYS.join(", ")} FROM notif_prefs WHERE uid = ?1`).bind(uid).first<Record<PrefKey, number>>();
  if (!r) return { ...DEFAULT_PREFS };
  const out = { ...DEFAULT_PREFS };
  for (const k of PREF_KEYS) out[k] = Number(r[k]) !== 0;
  return out;
}

/** GET 用:値 + 最後に 保存した 時(保存した ことが なければ null) */
export async function readPrefsWithTime(env: Env, uid: string): Promise<Prefs & { updatedAt: string | null }> {
  const r = await env.DB.prepare("SELECT updated_at FROM notif_prefs WHERE uid = ?1").bind(uid).first<{ updated_at: string }>();
  return { ...(await readPrefs(env, uid)), updatedAt: r?.updated_at ?? null };
}

/** 来た キーだけ 上書き(ほかは 今の 値の まま) */
export async function writePrefs(env: Env, uid: string, patch: Partial<Prefs>, at: string): Promise<Prefs> {
  const next = { ...(await readPrefs(env, uid)), ...patch };
  const cols = PREF_KEYS.join(", ");
  const vals = PREF_KEYS.map((_, i) => `?${i + 2}`).join(", ");
  const sets = PREF_KEYS.map((k, i) => `${k} = ?${i + 2}`).join(", ");
  const at_ = `?${PREF_KEYS.length + 2}`;
  await env.DB.prepare(`INSERT INTO notif_prefs (uid, ${cols}, updated_at) VALUES (?1, ${vals}, ${at_}) ON CONFLICT(uid) DO UPDATE SET ${sets}, updated_at = ${at_}`)
    .bind(uid, ...PREF_KEYS.map((k) => (next[k] ? 1 : 0)), at).run();
  return next;
}

/** この 種類の 通知を 受けとるか(読めない 時は 送る = 今までどおり) */
export async function wantsPush(env: Env, uid: string, kind: PushKind): Promise<boolean> {
  try { return (await readPrefs(env, uid))[PUSH_PREF[kind]]; } catch { return true; }
}
