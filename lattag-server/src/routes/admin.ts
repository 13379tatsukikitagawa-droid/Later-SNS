import { Hono } from "hono";
import type { AppEnv } from "../types.ts";
import { iso } from "../types.ts";
import { deletePrefix } from "../profile.ts";
import { safeEqual } from "../signing.ts";
import { sendPushDetailed } from "../apns.ts";

// 運営用(ADMIN_TOKEN が 合う 時だけ)。24時間以内に 対応する 前提(docs/moderation.md)
export const adminRoutes = new Hono<AppEnv>();
const enc = new TextEncoder();

adminRoutes.use("*", async (c, next) => {
  const t = c.req.header("x-admin-token") ?? "";
  if (!c.env.ADMIN_TOKEN || !safeEqual(enc.encode(t), enc.encode(c.env.ADMIN_TOKEN))) return c.json({ error: "forbidden" }, 403);
  await next();
});

adminRoutes.get("/reports", async (c) => {
  const status = c.req.query("status") ?? "open";
  const rows = (await c.env.DB.prepare("SELECT id, reporter_uid, target_type, target_id, reason, note, status, created_at FROM reports WHERE status = ?1 ORDER BY created_at LIMIT 200").bind(status).all()).results ?? [];
  return c.json({ reports: rows });
});

adminRoutes.post("/shots/:id/takedown", async (c) => {
  const s = await c.env.DB.prepare("SELECT full_key, blur_key FROM shots WHERE id = ?1").bind(c.req.param("id")).first<{ full_key: string | null; blur_key: string | null }>();
  if (!s) return c.json({ error: "not_found" }, 404);
  const keys = [s.full_key, s.blur_key].filter((k): k is string => !!k);
  if (keys.length) await c.env.MEDIA.delete(keys);
  await c.env.DB.prepare("UPDATE shots SET state = 'deleted', full_key = NULL, blur_key = NULL, deleted_at = ?2 WHERE id = ?1").bind(c.req.param("id"), iso(c.get("now"))).run();
  await c.env.DB.prepare("UPDATE reports SET status = 'actioned', handled_at = ?2 WHERE target_type = 'shot' AND target_id = ?1").bind(c.req.param("id"), iso(c.get("now"))).run();
  return c.json({ ok: true });
});

adminRoutes.post("/users/:uid/ban", async (c) => {
  const uid = c.req.param("uid");
  await c.env.DB.prepare("UPDATE users SET banned_at = ?2 WHERE uid = ?1").bind(uid, iso(c.get("now"))).run();
  await deletePrefix(c.env, `shots/${uid}/`);
  await c.env.DB.prepare("UPDATE shots SET state = 'deleted', full_key = NULL, blur_key = NULL, deleted_at = ?2 WHERE owner_uid = ?1 AND state != 'deleted'").bind(uid, iso(c.get("now"))).run();
  await c.env.DB.prepare("UPDATE reports SET status = 'actioned', handled_at = ?2 WHERE target_type = 'user' AND target_id = ?1").bind(uid, iso(c.get("now"))).run();
  return c.json({ ok: true });
});

// dev だけ:端末の APNs トークンを 直接 指定して テスト通知を 送る(アプリの ログインが なくても 試せる)。production では 404。
adminRoutes.post("/push-test", async (c) => {
  if (c.env.ENV !== "dev") return c.json({ error: "not_found" }, 404);
  const b = await c.req.json().catch(() => null) as { token?: string; env?: string } | null;
  if (!b?.token || b.token.length < 16 || b.token.length > 200) return c.json({ error: "bad_input" }, 400);
  const r = await sendPushDetailed(c.env, { token: b.token, env: b.env === "production" ? "production" : "development" }, { title: "Lattag", body: "dev からの テスト通知です", kind: "test" });
  return c.json(r);            // result: ok | gone | skip(キー未設定)| fail、reason は APNs の 返事(BadDeviceToken など)
});
