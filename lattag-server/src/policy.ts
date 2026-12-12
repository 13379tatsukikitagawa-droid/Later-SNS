// 「見せる・URL を 出す」は ぜんぶ ここを 通す。見られない 時は 403 では なく 404(「ある」ことも 教えない)。
import type { Env } from "./types.ts";
import { pair } from "./types.ts";
import { isShootingWindow } from "./clock.ts";
import { maxAdultBirthYear } from "./safety.ts";

export interface ShotRow {
  id: string; owner_uid: string; state: string; unlock_at: string; open_until: string; expires_at: string;
  full_key: string | null; blur_key: string | null; kept_until?: string | null; pinned_at?: string | null;
  audience?: string | null;          // 'friends' | 'public'(0009。選んで いない 行・古い SELECT は 友だちだけ と みなす)
  public_hidden_at?: string | null;  // 0010:3人に 通報されて 公開から 外した 時刻(SELECT に 無い 時は canSeeShotPublic が DB を 見る)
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

/** 本物の 写真。持ち主は opened / posted / private だけ(sealed は 持ち主にも 出さない)。
 *  ほかの人は ① Friend かつ posted かつ 期限内(ピン ・ のこす で のびる)、または ② 公開の 道(canSeeShotPublic) */
export async function canSeeShotFull(env: Env, viewer: string, s: ShotRow, now: Date): Promise<boolean> {
  if (!s.full_key || s.state === "deleted") return false;
  if (viewer === s.owner_uid) return s.state === "opened" || s.state === "posted" || s.state === "private";
  if (s.state !== "posted") return false;
  const live = new Date(s.expires_at) > now || !!s.pinned_at || !!(s.kept_until && new Date(s.kept_until) > now);
  if (live && (await areFriends(env, viewer, s.owner_uid)) && !(await isBlockedEither(env, viewer, s.owner_uid))) return true;
  return await canSeeShotPublic(env, viewer, s, now);
}

/**
 * 公開垢として 見せて よい 人の 条件(SQL ・ users の 列)。?N に maxAdultBirthYear(now) を 入れる。
 * 段階52(決定 6):生まれ年で 18歳 以上と 言える 人 だけ。0010 より 前に 公開に した 人(生まれ年 なし)は、
 * 生まれ年を 入れる まで 鍵と 同じに 扱う(フォロワーと 写真の audience は 消さない ・ 18歳 以上を 入れれば もどる)
 */
export const publicAccountSql = (alias: string, param: string) =>
  `${alias}visibility = 'public' AND ${alias}banned_at IS NULL AND ${alias}deleted_at IS NULL AND ${alias}birth_year IS NOT NULL AND ${alias}birth_year <= ${param}`;

/** 公開垢か(有効な 人だけ。鍵 ・ 退会 ・ BAN ・ 18歳 以上と 言えない 人は false) */
export async function isPublicAccount(env: Env, uid: string, now: Date): Promise<boolean> {
  return !!(await env.DB.prepare(`SELECT 1 x FROM users WHERE uid = ?1 AND ${publicAccountSql("", "?2")}`).bind(uid, maxAdultBirthYear(now)).first());
}

/** 見る 人の 時間で 9:00〜24:00 か(0:00〜9:00 は 公開の 写真も 見せない) */
export async function viewerInDaylight(env: Env, viewer: string, now: Date): Promise<boolean> {
  const tz = (await env.DB.prepare("SELECT tz FROM users WHERE uid = ?1").bind(viewer).first<{ tz: string }>())?.tz ?? "Asia/Tokyo";
  return isShootingWindow(now, tz);
}

/**
 * 公開の 道(友だちで ない 人):公開(audience=public)で のせた(posted)1枚 ・ 持ち主が 今 公開垢 ・ 7日 以内(ピン ・ のこす で のばさない)
 * ・ どちら向きの ブロックも ない ・ 見る 人の 時間で 9:00〜24:00。この 道で 見せる 時は 場所(place)を 出さない(呼ぶ 側で null)
 * ・ 段階52:3人に 通報されて 外した(public_hidden_at)1枚は 出さない(友だちの 道 canSeeShotFull は そのまま)
 */
export async function canSeeShotPublic(env: Env, viewer: string, s: ShotRow, now: Date): Promise<boolean> {
  if (!s.full_key || s.state !== "posted" || s.audience !== "public" || viewer === s.owner_uid) return false;
  if (new Date(s.expires_at) <= now) return false;
  if (await isHiddenFromPublic(env, s)) return false;
  if (!(await isPublicAccount(env, s.owner_uid, now))) return false;
  if (await isBlockedEither(env, viewer, s.owner_uid)) return false;
  return await viewerInDaylight(env, viewer, now);
}

/** 公開から 外した 1枚か。SELECT に 列が 無い 呼び出し(カバー など)でも 取りこぼさない ように、無ければ DB を 見る */
export async function isHiddenFromPublic(env: Env, s: ShotRow): Promise<boolean> {
  if (s.public_hidden_at !== undefined) return !!s.public_hidden_at;
  return !!(await env.DB.prepare("SELECT public_hidden_at FROM shots WHERE id = ?1").bind(s.id).first<{ public_hidden_at: string | null }>())?.public_hidden_at;
}

/** a と b の あいだの follows を 両方向 消す(ブロック ・ 退会 ・ BAN) */
export async function dropFollowsBetween(env: Env, a: string, b: string): Promise<void> {
  await env.DB.prepare("DELETE FROM follows WHERE (follower = ?1 AND followee = ?2) OR (follower = ?2 AND followee = ?1)").bind(a, b).run();
}

/**
 * 段階86:まだ ひらいて いない 友だちの 1枚を「かくした カード」(時刻 ・ タグ ・ 場所 ・ 曲 + 32px 以下の ぼかし)と して 見せて よいか。
 * Friend かつ sealed / opened かつ 9:00 以降 かつ 24:00 まえ。ぼかしの 絵が まだ 無くても よい(本物の 写真は ひらく まで 出さない)
 */
export async function canSeeShotLocked(env: Env, viewer: string, s: ShotRow, now: Date): Promise<boolean> {
  if (viewer === s.owner_uid) return false;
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
