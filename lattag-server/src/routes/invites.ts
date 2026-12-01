import { Hono } from "hono";
import type { AppEnv } from "../types.ts";
import { iso } from "../types.ts";
import { userCard, userRow } from "../profile.ts";

// ログインなしで 見られる 招待の 中身:名前・@ID・写真の URL・タグ だけ(検索エンジンには 出さない)
export const inviteWeb = new Hono<AppEnv>();

async function invitePayload(c: any) {
  const code = c.req.param("code");
  const inv = await c.env.DB.prepare("SELECT owner_uid FROM invites WHERE code = ?1 AND revoked_at IS NULL AND expires_at > ?2").bind(code, iso(c.get("now"))).first();
  if (!inv) return null;
  const u = await userRow(c.env, inv.owner_uid);
  if (!u) return null;
  const card = await userCard(c.env, u, c.get("now"));
  return { name: card.name, handle: card.handle, avatarUrl: card.avatarUrl, tags: card.tags };
}

inviteWeb.get("/v1/invites/:code", async (c) => {
  const p = await invitePayload(c);
  return p ? c.json(p, 200, { "x-robots-tag": "noindex, nofollow" }) : c.json({ error: "not_found" }, 404);
});
