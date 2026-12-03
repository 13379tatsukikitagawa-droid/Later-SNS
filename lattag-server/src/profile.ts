import type { Env } from "./types.ts";
import { signedUrl } from "./signing.ts";

export interface UserRow { uid: string; handle: string; display_name: string; avatar_key: string | null; avatar_updated_at: string | null; tags_json: string; tz: string; created_at: string; cover_shot_id: string | null; name_emoji: string }

export async function userRow(env: Env, uid: string): Promise<UserRow | null> {
  return await env.DB.prepare("SELECT uid, handle, display_name, avatar_key, avatar_updated_at, tags_json, tz, created_at, cover_shot_id, name_emoji FROM users WHERE uid = ?1 AND banned_at IS NULL AND deleted_at IS NULL").bind(uid).first<UserRow>();
}

/** 見せて よい 項目だけ(メール・連絡先は 持って いない) */
export async function userCard(env: Env, u: UserRow, now: Date) {
  return {
    uid: u.uid, handle: u.handle, name: u.display_name,
    avatarUrl: u.avatar_key ? await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, u.avatar_key, now) : null,
    tags: JSON.parse(u.tags_json || "[]"),
  };
}

/** v161:名前の となりに 出せる 絵文字(この 6つと 空だけ) */
export const NAME_EMOJIS = ["🌙", "🫧", "🍋", "📷", "🎧", "🌷"] as const;
export const isNameEmoji = (s: string) => s === "" || (NAME_EMOJIS as readonly string[]).includes(s);

/** v161:カバーの 写真。自分が のせた 写真(消して いない・写真の ファイルが ある もの)だけ。なければ null */
export async function coverOf(env: Env, u: UserRow, now: Date): Promise<{ coverUrl: string | null; coverTakenAt: string | null }> {
  if (!u.cover_shot_id) return { coverUrl: null, coverTakenAt: null };
  const r = await env.DB.prepare("SELECT full_key, taken_at FROM shots WHERE id = ?1 AND owner_uid = ?2 AND state IN ('opened','posted','private') AND full_key IS NOT NULL").bind(u.cover_shot_id, u.uid).first<{ full_key: string; taken_at: string }>();
  if (!r) return { coverUrl: null, coverTakenAt: null };
  return { coverUrl: await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, r.full_key, now), coverTakenAt: r.taken_at };
}

/** R2 の 前方一致で ぜんぶ 消す */
export async function deletePrefix(env: Env, prefix: string): Promise<void> {
  let cursor: string | undefined;
  do {
    const l = await env.MEDIA.list({ prefix, cursor });
    if (l.objects.length) await env.MEDIA.delete(l.objects.map((o) => o.key));
    cursor = l.truncated ? l.cursor : undefined;
  } while (cursor);
}
