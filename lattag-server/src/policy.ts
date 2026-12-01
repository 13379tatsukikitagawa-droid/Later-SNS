// 「見せる・URL を 出す」は ぜんぶ ここを 通す。見られない 時は 403 では なく 404(「ある」ことも 教えない)。
import type { Env } from "./types.ts";
import { pair } from "./types.ts";

export interface ShotRow {
  id: string; owner_uid: string; state: string; unlock_at: string; open_until: string; expires_at: string;
  full_key: string | null; blur_key: string | null; kept_until?: string | null; pinned_at?: string | null;
}

export async function isBlockedEither(env: Env, a: string, b: string): Promise<boolean> {
  const r = await env.DB.prepare("SELECT 1 x FROM blocks WHERE (blocker = ?1 AND blocked = ?2) OR (blocker = ?2 AND blocked = ?1) LIMIT 1").bind(a, b).first();
  return !!r;
}
export async function areFriends(env: Env, a: string, b: string): Promise<boolean> {
  const [x, y] = pair(a, b);
  return !!(await env.DB.prepare("SELECT 1 x FROM friendships WHERE uid_a = ?1 AND uid_b = ?2").bind(x, y).first());
}
async function active(env: Env, uid: string): Promise<boolean> {
  return !!(await env.DB.prepare("SELECT 1 x FROM users WHERE uid = ?1 AND banned_at IS NULL AND deleted_at IS NULL").bind(uid).first());
}

export async function canSeeProfile(env: Env, viewer: string, owner: string): Promise<boolean> {
  if (viewer === owner) return true;
  if (!(await active(env, owner))) return false;
  return !(await isBlockedEither(env, viewer, owner));
}
export const canSeePins = async (env: Env, viewer: string, owner: string) => viewer === owner || (await canSeeProfile(env, viewer, owner) && await areFriends(env, viewer, owner));

/** 本物の 写真。持ち主は opened / posted / private だけ(sealed は 持ち主にも 出さない)。ほかの人は Friend かつ posted かつ 期限内 */
export async function canSeeShotFull(env: Env, viewer: string, s: ShotRow, now: Date): Promise<boolean> {
  if (!s.full_key || s.state === "deleted") return false;
  if (viewer === s.owner_uid) return s.state === "opened" || s.state === "posted" || s.state === "private";
  if (s.state !== "posted") return false;
  if (new Date(s.expires_at) <= now && !(s.pinned_at || (s.kept_until && new Date(s.kept_until) > now))) return false;
  return (await areFriends(env, viewer, s.owner_uid)) && !(await isBlockedEither(env, viewer, s.owner_uid));
}

/** ぼかし(Friend の「まだ」表示)。Friend かつ sealed / opened かつ 9:00 以降 かつ 24:00 まえ */
export async function canSeeShotBlur(env: Env, viewer: string, s: ShotRow, now: Date): Promise<boolean> {
  if (!s.blur_key || viewer === s.owner_uid) return false;
  if (s.state !== "sealed" && s.state !== "opened") return false;
  if (!(now >= new Date(s.unlock_at) && now < new Date(s.open_until))) return false;
  return (await areFriends(env, viewer, s.owner_uid)) && !(await isBlockedEither(env, viewer, s.owner_uid));
}

/** 会話は conv_id(2人の uid)で 引くので、当事者の 2人だけが 読める。自分どうしは 不可 */
export const canReadConversation = (viewer: string, other: string) => viewer !== other;
export async function canSendDM(env: Env, sender: string, receiver: string): Promise<boolean> {
  if (sender === receiver) return false;
  if (!(await active(env, sender)) || !(await active(env, receiver))) return false;
  return (await areFriends(env, sender, receiver)) && !(await isBlockedEither(env, sender, receiver));
}
