import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv } from "../types.ts";
import { convId, iso, uuid } from "../types.ts";
import { body, clean, err } from "../util.ts";
import { areFriends, canReadConversation, canSeeProfile, canSendDM } from "../policy.ts";
import { hit } from "../limits.ts";
import { notify } from "../push.ts";
import { userRow } from "../profile.ts";

// 1対1の DM。Friend どうしだけ・読めるのは 送った 人と 受けとった 人だけ・送ってから 7日で 本当に 消える。
// 送り主は サーバーが ログインから 決める(端末から sender は 受けとらない=送ってきたら 400)。既読・入力中は 作らない。
export const dmRoutes = new Hono<AppEnv>();
export const DM_TTL_MS = 7 * 86_400_000;

const sendBody = z.object({ client_msg_id: z.string().min(8).max(64), body: z.string() }).strict();      // strict:sender などの よけいな 項目は 400

dmRoutes.get("/dm", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const rows = (await c.env.DB.prepare(
    `SELECT m.conv_id, m.sender_uid, m.receiver_uid, m.body, m.created_at FROM messages m
       JOIN (SELECT conv_id, MAX(created_at) AS t FROM messages WHERE (sender_uid = ?1 OR receiver_uid = ?1) AND expires_at > ?2 GROUP BY conv_id) l ON l.conv_id = m.conv_id AND l.t = m.created_at
       WHERE m.expires_at > ?2 ORDER BY m.created_at DESC LIMIT 100`).bind(me, iso(now)).all<any>()).results ?? [];
  const out = [];
  for (const r of rows) {
    const other = r.sender_uid === me ? r.receiver_uid : r.sender_uid;
    const u = await userRow(c.env, other);
    if (!u || !(await canSeeProfile(c.env, me, other))) continue;
    out.push({ uid: other, name: u.display_name, handle: u.handle, lastAt: r.created_at, preview: Array.from(r.body as string).slice(0, 20).join("") });
  }
  return c.json({ conversations: out });
});

dmRoutes.get("/dm/:uid", async (c) => {
  const me = c.get("uid"), other = c.req.param("uid"), now = c.get("now");
  // Friend どうしの 会話だけ(Friend を やめたら DM は 消える ので、Friend でない 人との 会話は 存在しない)
  if (!canReadConversation(me, other) || !(await canSeeProfile(c.env, me, other)) || !(await areFriends(c.env, me, other))) return err(c, 404, "not_found");
  const after = c.req.query("after") ?? "";
  const limit = Math.min(50, Math.max(1, Number(c.req.query("limit") ?? 50) || 50));
  const rows = (await c.env.DB.prepare("SELECT id, sender_uid, body, created_at FROM messages WHERE conv_id = ?1 AND expires_at > ?2 AND created_at > ?3 ORDER BY created_at ASC LIMIT ?4")
    .bind(convId(me, other), iso(now), after, limit).all<any>()).results ?? [];
  return c.json({ messages: rows.map((r) => ({ id: r.id, from: r.sender_uid === me ? "me" : "them", body: r.body, createdAt: r.created_at })) });
});

dmRoutes.post("/dm/:uid", async (c) => {
  const me = c.get("uid"), other = c.req.param("uid"), now = c.get("now");
  const b = await body(c, sendBody);
  if (!b) return err(c, 400, "bad_input");
  const text = clean(b.body);
  if (!text.trim() || Array.from(text).length > 500) return err(c, 400, "bad_input");
  if (!(await canSendDM(c.env, me, other))) return err(c, 404, "not_found");
  if (!(await hit(c.env, "dmDay", me, now)) || !(await hit(c.env, "dmMinute", me, now))) return err(c, 429, "rate_limited");
  const id = uuid();
  const created = iso(now), expires = iso(new Date(now.getTime() + DM_TTL_MS));
  try {
    await c.env.DB.prepare("INSERT INTO messages (id, conv_id, sender_uid, receiver_uid, client_msg_id, body, created_at, expires_at) VALUES (?1,?2,?3,?4,?5,?6,?7,?8)")
      .bind(id, convId(me, other), me, other, b.client_msg_id, text, created, expires).run();
  } catch {                                                                    // 二重送信:前に 作った 1通を 返す
    const prev = await c.env.DB.prepare("SELECT id, created_at FROM messages WHERE sender_uid = ?1 AND client_msg_id = ?2").bind(me, b.client_msg_id).first<{ id: string; created_at: string }>();
    return c.json({ id: prev?.id, createdAt: prev?.created_at });
  }
  await notify(c.env, other, "dm", (await userRow(c.env, me))?.display_name ?? "Friend");      // 本文は 通知に 入れない
  return c.json({ id, createdAt: created }, 201);
});

dmRoutes.delete("/dm/messages/:id", async (c) => {
  const r = await c.env.DB.prepare("DELETE FROM messages WHERE id = ?1 AND sender_uid = ?2").bind(c.req.param("id"), c.get("uid")).run();
  return (r.meta?.changes ?? 0) ? new Response(null, { status: 204 }) : err(c, 404, "not_found");
});
