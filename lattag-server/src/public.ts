// 公開垢(0009):友だちで ない 人に 見せる 形。見せて よいかは policy.ts(canSeeShotPublic)が 決める。
// 公開の 道では 場所(place)を いつも null に する(場所の 字は 友だち だけ)。
import type { Env } from "./types.ts";
import { signedUrl } from "./signing.ts";
import { canSeeShotPublic, isPublicAccount, viewerInDaylight, type ShotRow } from "./policy.ts";

/** 公開の 道で 見せる shots の 列(shots.ts の SHOT_COLS と 同じ 物 + audience ・ public_hidden_at) */
export const PUBLIC_SHOT_COLS = "id, owner_uid, state, unlock_at, open_until, expires_at, full_key, blur_key, kept_until, pinned_at, taken_at, taken_day, tags_json, place_label, song_json, opened_at, posted_at, kept_at, kind, video_key, duration_ms, audience, public_hidden_at";
export const RECENT_MAX = 21;

const sign = (env: Env, key: string, now: Date) => signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, key, now);

/** PublicShot(feed の posted と 同じ キー ・ owner なし ・ place は null)。呼ぶ 前に canSeeShotPublic を 通す */
export async function publicShotJson(env: Env, s: any, now: Date) {
  const video = s.kind === "video";
  return { id: s.id, url: await sign(env, s.full_key, now), takenAt: s.taken_at, postedAt: s.posted_at, tags: JSON.parse(s.tags_json || "[]"), place: null,
    song: s.song_json ? JSON.parse(s.song_json) : null,
    kind: video ? "video" : "photo", durationMs: video ? (s.duration_ms ?? null) : null, videoUrl: video && s.video_key ? await sign(env, s.video_key, now) : null };
}

/** プロフィールの 公開の 写真(7日 以内 ・ 新しい 順 ・ 最大 21)。見る 人の 時間で 0:00〜9:00 は locked */
export async function recentOf(env: Env, viewer: string, owner: string, now: Date): Promise<{ locked: boolean; shots: unknown[] }> {
  if (!(await viewerInDaylight(env, viewer, now))) return { locked: true, shots: [] };
  const rows = (await env.DB.prepare(`SELECT ${PUBLIC_SHOT_COLS} FROM shots WHERE owner_uid = ?1 AND audience = 'public' AND public_hidden_at IS NULL AND state = 'posted' AND full_key IS NOT NULL AND expires_at > ?2 ORDER BY posted_at DESC LIMIT ?3`)
    .bind(owner, now.toISOString(), RECENT_MAX).all<any>()).results ?? [];
  const shots = [];
  for (const s of rows) if (await canSeeShotPublic(env, viewer, s as ShotRow, now)) shots.push(await publicShotJson(env, s, now));
  return { locked: false, shots };
}

export async function isFollowing(env: Env, follower: string, followee: string): Promise<boolean> {
  return !!(await env.DB.prepare("SELECT 1 x FROM follows WHERE follower = ?1 AND followee = ?2").bind(follower, followee).first());
}

/** プロフィールに 足す キー(初期値の 時は 付けない:鍵垢の 返事を 変えない) */
export async function publicKeys(env: Env, viewer: string, owner: string, now: Date): Promise<{ visibility?: "public"; following?: true }> {
  const out: { visibility?: "public"; following?: true } = {};
  if (await isPublicAccount(env, owner, now)) out.visibility = "public";
  if (viewer !== owner && (await isFollowing(env, viewer, owner))) out.following = true;
  return out;
}
