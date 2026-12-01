import type { Env } from "./types.ts";
import { signedUrl } from "./signing.ts";

export interface UserRow { uid: string; handle: string; display_name: string; avatar_key: string | null; avatar_updated_at: string | null; tags_json: string; tz: string; created_at: string }

export async function userRow(env: Env, uid: string): Promise<UserRow | null> {
  return await env.DB.prepare("SELECT uid, handle, display_name, avatar_key, avatar_updated_at, tags_json, tz, created_at FROM users WHERE uid = ?1 AND banned_at IS NULL AND deleted_at IS NULL").bind(uid).first<UserRow>();
}

/** 見せて よい 項目だけ(メール・連絡先は 持って いない) */
export async function userCard(env: Env, u: UserRow, now: Date) {
  return {
    uid: u.uid, handle: u.handle, name: u.display_name,
    avatarUrl: u.avatar_key ? await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, u.avatar_key, now) : null,
    tags: JSON.parse(u.tags_json || "[]"),
  };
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
