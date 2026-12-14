import type { Env } from "./types.ts";
import { signedUrl } from "./signing.ts";
import { canSeeShotPublic } from "./policy.ts";

export interface UserRow { uid: string; handle: string; display_name: string; avatar_key: string | null; avatar_updated_at: string | null; tags_json: string; tz: string; created_at: string; cover_shot_id: string | null; name_emoji: string; cover_key?: string | null }

export async function userRow(env: Env, uid: string): Promise<UserRow | null> {
  return await env.DB.prepare("SELECT uid, handle, display_name, avatar_key, avatar_updated_at, tags_json, tz, created_at, cover_shot_id, name_emoji, cover_key FROM users WHERE uid = ?1 AND banned_at IS NULL AND deleted_at IS NULL").bind(uid).first<UserRow>();
}

/** 見せて よい 項目だけ(メール・連絡先は 持って いない) */
export async function userCard(env: Env, u: UserRow, now: Date) {
  return {
    uid: u.uid, handle: u.handle, name: u.display_name,
    avatarUrl: u.avatar_key ? await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, u.avatar_key, now) : null,
    tags: JSON.parse(u.tags_json || "[]"),
  };
}

/** 見る 人に あわせた カード:タグは 本人と Friend だけ(友だち前は 空 ・ 形は 同じ) */
export async function userCardFor(env: Env, u: UserRow, now: Date, relation: string) {
  const card = await userCard(env, u, now);
  return relation === "friend" || relation === "me" ? card : { ...card, tags: [] };
}

/** v161:名前の となりに 出せる 絵文字(この 6つと 空だけ) */
export const NAME_EMOJIS = ["🌙", "🫧", "🍋", "📷", "🎧", "🌷"] as const;
export const isNameEmoji = (s: string) => s === "" || (NAME_EMOJIS as readonly string[]).includes(s);

/** カバーに できる 写真の 状態:のせた(posted)写真だけ(F-E-01。自分だけ・ひらいただけの 写真は カバーに しない) */
export const COVER_STATE_SQL = "state = 'posted' AND full_key IS NOT NULL";

/** v161:カバーの 写真。自分が のせた 写真(消して いない・写真の ファイルが ある もの)だけ。なければ null。
 *  F-E-01:見せて よいのは 本人と Friend だけ(呼ぶ 側で relation が friend / me の 時だけ 使う → coverForViewer) */
export async function coverOf(env: Env, u: UserRow, now: Date): Promise<{ coverUrl: string | null; coverTakenAt: string | null }> {
  if (u.cover_key) return { coverUrl: await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, u.cover_key, now), coverTakenAt: null };   // 段階96:写真から えらんだ カバー
  if (!u.cover_shot_id) return { coverUrl: null, coverTakenAt: null };
  const r = await env.DB.prepare(`SELECT full_key, taken_at FROM shots WHERE id = ?1 AND owner_uid = ?2 AND ${COVER_STATE_SQL}`).bind(u.cover_shot_id, u.uid).first<{ full_key: string; taken_at: string }>();
  if (!r) return { coverUrl: null, coverTakenAt: null };
  return { coverUrl: await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, r.full_key, now), coverTakenAt: r.taken_at };
}

/** F-E-01:友だち前(申請中・知らない 人)には カバーを 出さない(約束 6:友だち前は 写真を 見せない)。形は 同じで 値は null。
 *  公開垢(0009):カバーの 1枚が 公開の 道で 見られる 時(公開 ・ posted ・ 7日 以内 ・ 9:00〜24:00)だけ 友だち前にも 出す */
export async function coverForViewer(env: Env, u: UserRow, relation: string, now: Date, viewer?: string): Promise<{ coverUrl: string | null; coverTakenAt: string | null }> {
  if (relation === "friend" || relation === "me") return coverOf(env, u, now);
  const none = { coverUrl: null, coverTakenAt: null };
  if (!viewer || !u.cover_shot_id || u.cover_key) return none;                // 段階96:写真から えらんだ カバーは 友だち前に 出さない
  const s = await env.DB.prepare(`SELECT id, owner_uid, state, unlock_at, open_until, expires_at, full_key, blur_key, audience, taken_at FROM shots WHERE id = ?1 AND owner_uid = ?2 AND ${COVER_STATE_SQL}`).bind(u.cover_shot_id, u.uid).first<any>();
  if (!s || !(await canSeeShotPublic(env, viewer, s, now))) return none;
  return { coverUrl: await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, s.full_key, now), coverTakenAt: s.taken_at };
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
