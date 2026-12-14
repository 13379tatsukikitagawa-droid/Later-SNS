import { Hono } from "hono";
import type { AppEnv } from "../types.ts";
import { iso } from "../types.ts";
import { deletePrefix } from "../profile.ts";
import { deleteCards } from "../invite_card.ts";
import { safeEqual } from "../signing.ts";
import { sendPushDetailed } from "../apns.ts";
import { addDays, at, dayOf } from "../clock.ts";
import { uuid, pair } from "../types.ts";
import { SAMPLE_BLUR, SAMPLE_FULL, b64 } from "../devbot_images.ts";
import { signedUrl } from "../signing.ts";
import { PUBLIC_HIDE_REPORTERS } from "../safety.ts";
import { nameKey, setNameKey } from "../namesearch.ts";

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
  const s = await c.env.DB.prepare("SELECT full_key, blur_key, video_key FROM shots WHERE id = ?1").bind(c.req.param("id")).first<{ full_key: string | null; blur_key: string | null; video_key: string | null }>();
  if (!s) return c.json({ error: "not_found" }, 404);
  const keys = [s.full_key, s.blur_key, s.video_key].filter((k): k is string => !!k);
  if (keys.length) await c.env.MEDIA.delete(keys);
  await c.env.DB.prepare("UPDATE shots SET state = 'deleted', full_key = NULL, blur_key = NULL, video_key = NULL, deleted_at = ?2 WHERE id = ?1").bind(c.req.param("id"), iso(c.get("now"))).run();
  await c.env.DB.prepare("UPDATE reports SET status = 'actioned', handled_at = ?2 WHERE target_type = 'shot' AND target_id = ?1").bind(c.req.param("id"), iso(c.get("now"))).run();
  return c.json({ ok: true });
});

// ---- 段階52(決定 7):通報の 集計 ----
// 通報(open)が ある 写真を 1枚ごとに まとめる。公開から 外した 物(3人)が 先 ・ 人数の 多い 順。url は 確かめる ための 10分の 署名つき
adminRoutes.get("/shots/flagged", async (c) => {
  const now = c.get("now");
  const rows = (await c.env.DB.prepare(
    `SELECT s.id, s.owner_uid, s.state, s.audience, s.public_hidden_at, s.full_key, s.posted_at,
            COUNT(DISTINCT r.reporter_uid) AS reporters, COUNT(DISTINCT CASE WHEN r.hide_vote = 1 THEN r.reporter_uid END) AS votes, GROUP_CONCAT(DISTINCT r.reason) AS reasons, MIN(r.created_at) AS first_reported_at
       FROM reports r JOIN shots s ON s.id = r.target_id
      WHERE r.target_type = 'shot' AND r.status = 'open'
      GROUP BY s.id
      ORDER BY (s.public_hidden_at IS NULL), reporters DESC, first_reported_at
      LIMIT 200`).all<any>()).results ?? [];
  const shots = await Promise.all(rows.map(async (r) => ({
    id: r.id, ownerUid: r.owner_uid, state: r.state, audience: r.audience, postedAt: r.posted_at,
    reporters: Number(r.reporters), votes: Number(r.votes), reasons: String(r.reasons ?? "").split(",").filter(Boolean), firstReportedAt: r.first_reported_at,
    hiddenAt: r.public_hidden_at, url: r.full_key ? await signedUrl(c.env.API_ORIGIN, c.env.MEDIA_SIGNING_SECRET, r.full_key, now) : null,
  })));
  return c.json({ shots, hideAt: PUBLIC_HIDE_REPORTERS });
});

// 見て 問題が なかった:公開に もどし、その 写真の 通報を dismissed に する(もどした あとは 新しい 3人で また 外れる)
adminRoutes.post("/shots/:id/restore", async (c) => {
  const id = c.req.param("id"), t = iso(c.get("now"));
  const r = await c.env.DB.prepare("UPDATE shots SET public_hidden_at = NULL WHERE id = ?1").bind(id).run();
  if (!Number(r.meta?.changes ?? 0)) return c.json({ error: "not_found" }, 404);
  await c.env.DB.prepare("UPDATE reports SET status = 'dismissed', handled_at = ?2 WHERE target_type = 'shot' AND target_id = ?1 AND status = 'open'").bind(id, t).run();
  return c.json({ ok: true });
});

// 名前 ・ アイコンだけ 初期に もどす(なりすまし ・ 不適切な アイコン。BAN まで しない 時)。名前は @ID に もどす
adminRoutes.post("/users/:uid/reset-profile", async (c) => {
  const uid = c.req.param("uid");
  const b = await c.req.json().catch(() => ({})) as { name?: boolean; avatar?: boolean };
  const u = await c.env.DB.prepare("SELECT handle, avatar_key FROM users WHERE uid = ?1").bind(uid).first<{ handle: string; avatar_key: string | null }>();
  if (!u) return c.json({ error: "not_found" }, 404);
  const doName = b.name !== false, doAvatar = b.avatar !== false;                    // 何も 書かなければ 両方
  if (doName) { await c.env.DB.prepare("UPDATE users SET display_name = handle WHERE uid = ?1").bind(uid).run(); await setNameKey(c.env, uid, u.handle); }
  if (doAvatar) {
    if (u.avatar_key) await c.env.MEDIA.delete(u.avatar_key);
    await c.env.DB.prepare("UPDATE users SET avatar_key = NULL, avatar_updated_at = ?2 WHERE uid = ?1").bind(uid, iso(c.get("now"))).run();
    // 段階96:写真から えらんだ カバーも 同じく 消す(のせた 写真の カバーは 写真の 通報で あつかう)
    const cv = await c.env.DB.prepare("SELECT cover_key FROM users WHERE uid = ?1").bind(uid).first<{ cover_key: string | null }>();
    if (cv?.cover_key) { await c.env.MEDIA.delete(cv.cover_key); await c.env.DB.prepare("UPDATE users SET cover_key = NULL WHERE uid = ?1").bind(uid).run(); }
  }
  await c.env.DB.prepare("UPDATE reports SET status = 'actioned', handled_at = ?2 WHERE target_type = 'user' AND target_id = ?1 AND status = 'open'").bind(uid, iso(c.get("now"))).run();
  return c.json({ ok: true, name: doName, avatar: doAvatar });
});

// ---- 段階52(決定 8):問い合わせ ----
// status = open(まだ ・ 初期)| handled | all。古い 順(open は 待たせて いる 順)
adminRoutes.get("/support", async (c) => {
  const status = c.req.query("status") ?? "open";
  const where = status === "handled" ? "WHERE m.handled_at IS NOT NULL" : status === "all" ? "" : "WHERE m.handled_at IS NULL";
  const rows = (await c.env.DB.prepare(
    `SELECT m.id, m.uid, u.handle, m.kind, m.body, m.app_version, m.created_at, m.handled_at
       FROM support_messages m LEFT JOIN users u ON u.uid = m.uid ${where} ORDER BY m.created_at LIMIT 200`).all<any>()).results ?? [];
  return c.json({ messages: rows.map((r) => ({ id: r.id, uid: r.uid, handle: r.handle ?? null, kind: r.kind, body: r.body, appVersion: r.app_version, createdAt: r.created_at, handledAt: r.handled_at })) });
});

adminRoutes.post("/support/:id/handled", async (c) => {
  const r = await c.env.DB.prepare("UPDATE support_messages SET handled_at = ?2 WHERE id = ?1 AND handled_at IS NULL").bind(c.req.param("id"), iso(c.get("now"))).run();
  if (!Number(r.meta?.changes ?? 0)) {
    const ex = await c.env.DB.prepare("SELECT handled_at FROM support_messages WHERE id = ?1").bind(c.req.param("id")).first<{ handled_at: string | null }>();
    if (!ex) return c.json({ error: "not_found" }, 404);
  }
  return c.json({ ok: true });
});

// 招待の カードを 消す(消すと 固定の 絵に もどる)。人が 上げた 絵が そのまま 公開の カードに なるので、通報の ときに 使う
adminRoutes.delete("/invites/:code/card", async (c) => {
  const code = c.req.param("code");
  if (!/^[A-Za-z0-9]{12}$/.test(code)) return c.json({ error: "bad_code" }, 400);
  await deleteCards(c.env, [code]);
  return c.json({ ok: true });
});

adminRoutes.post("/users/:uid/ban", async (c) => {
  const uid = c.req.param("uid");
  await c.env.DB.prepare("UPDATE users SET banned_at = ?2 WHERE uid = ?1").bind(uid, iso(c.get("now"))).run();
  await c.env.DB.prepare("DELETE FROM follows WHERE follower = ?1 OR followee = ?1").bind(uid).run();   // フォロー(両方向)も 切る
  await deletePrefix(c.env, `shots/${uid}/`);
  await deleteCards(c.env, ((await c.env.DB.prepare("SELECT code FROM invites WHERE owner_uid = ?1").bind(uid).all<{ code: string }>()).results ?? []).map((r) => r.code));
  await c.env.DB.prepare("UPDATE shots SET state = 'deleted', full_key = NULL, blur_key = NULL, video_key = NULL, deleted_at = ?2 WHERE owner_uid = ?1 AND state != 'deleted'").bind(uid, iso(c.get("now"))).run();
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

// ---- dev だけ:テスト用の 友だち(testbot)。production では ぜんぶ 404 ----
// 2つめの Apple ID が なくても、iPhone 1台で Friend の 流れ(申請 → 承認 → 写真 → Home)を 試す ため。
// 友だちは 何人でも 作れる:{ bot: "testbot2" } のように 名前を わたす(英小文字と 数字 3〜12文字・省略は testbot)
const botOf = (b: any) => { const slug = typeof b?.bot === "string" && /^[a-z0-9]{3,12}$/.test(b.bot) ? b.bot : "testbot"; return { uid: `bot_${slug}`, handle: slug, name: slug === "testbot" ? "テスト" : slug }; };
const devOnly = (env: { ENV: string }) => env.ENV === "dev" || env.ENV === "test";
adminRoutes.use("/dev/*", async (c, next) => { if (!devOnly(c.env)) return c.json({ error: "not_found" }, 404); await next(); });

async function ensureBot(env: any, now: Date, bot: { uid: string; handle: string; name: string }) {
  await env.DB.prepare("INSERT OR IGNORE INTO users (uid, handle, display_name, tags_json, terms_version, created_at) VALUES (?1,?2,?3,'[]','2026-12-01',?4)")
    .bind(bot.uid, bot.handle, bot.name, iso(now)).run();
  await env.DB.prepare("UPDATE users SET name_key = ?2 WHERE uid = ?1 AND name_key IS NULL").bind(bot.uid, nameKey(bot.name)).run();   // 0014
}

// testbot を 作る(あれば そのまま)
adminRoutes.post("/dev/bot", async (c) => {
  const bot = botOf(await c.req.json().catch(() => ({})));
  await ensureBot(c.env, c.get("now"), bot);
  return c.json({ uid: bot.uid, handle: bot.handle });
});

// testbot と Friend に する({ to_uid })。申請が 来て いれば 承認、なければ すぐ Friend
adminRoutes.post("/dev/bot/befriend", async (c) => {
  const now = c.get("now");
  const b = await c.req.json().catch(() => null) as { to_uid?: string; bot?: string } | null;
  const bot = botOf(b);
  if (!b?.to_uid || b.to_uid === bot.uid) return c.json({ error: "bad_input" }, 400);
  const u = await c.env.DB.prepare("SELECT 1 x FROM users WHERE uid = ?1").bind(b.to_uid).first();
  if (!u) return c.json({ error: "not_found" }, 404);
  await ensureBot(c.env, now, bot);
  await c.env.DB.prepare("UPDATE friend_requests SET status = 'accepted', decided_at = ?3 WHERE from_uid = ?1 AND to_uid = ?2 AND status = 'pending'").bind(b.to_uid, bot.uid, iso(now)).run();
  const [x, y] = pair(b.to_uid, bot.uid);
  await c.env.DB.prepare("INSERT OR IGNORE INTO friendships (uid_a, uid_b, created_at) VALUES (?1,?2,?3)").bind(x, y, iso(now)).run();
  return c.json({ status: "friends" });
});

// testbot から 申請を 送る({ to_uid })。承認の 画面を 試す 用
adminRoutes.post("/dev/bot/request", async (c) => {
  const now = c.get("now");
  const b = await c.req.json().catch(() => null) as { to_uid?: string; bot?: string } | null;
  const bot = botOf(b);
  if (!b?.to_uid) return c.json({ error: "bad_input" }, 400);
  await ensureBot(c.env, now, bot);
  await c.env.DB.prepare("INSERT OR IGNORE INTO friend_requests (id, from_uid, to_uid, status, created_at) VALUES (?1,?2,?3,'pending',?4)").bind(uuid(), bot.uid, b.to_uid, iso(now)).run();
  return c.json({ status: "requested" });
});

// testbot として 写真を 1枚。mode = posted(きのうの 写真を のせた 状態 → すぐ Home に 出る)/ pending(まだ のせて いない → ぼかしで 出る)
adminRoutes.post("/dev/bot/shoot", async (c) => {
  const now = c.get("now");
  const b = await c.req.json().catch(() => ({})) as { mode?: string; tag?: string; place?: string; variant?: number; bot?: string };
  const mode = b.mode === "pending" ? "pending" : "posted";
  const bot = botOf(b);
  await ensureBot(c.env, now, bot);
  const tz = "Asia/Tokyo";
  const day = dayOf(now, tz), yday = addDays(day, -1);
  const n = Math.abs(Number.isFinite(b.variant) ? Number(b.variant) : Math.floor(now.getTime() / 1000)) % SAMPLE_FULL.length;
  const id = uuid();
  const fullKey = `shots/${bot.uid}/${id}/full.jpg`, blurKey = `shots/${bot.uid}/${id}/blur.jpg`;
  await c.env.MEDIA.put(fullKey, b64(SAMPLE_FULL[n]), { httpMetadata: { contentType: "image/jpeg" } });
  await c.env.MEDIA.put(blurKey, b64(SAMPLE_BLUR[n]), { httpMetadata: { contentType: "image/jpeg" } });
  const took = at(yday, "16:42", tz), unlock = at(day, "09:00", tz), openUntil = at(day, "24:00", tz);
  const tags = JSON.stringify([String(b.tag ?? "テスト").slice(0, 10)]);
  await c.env.DB.prepare(
    `INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, full_key, blur_key, tags_json, place_label, state, opened_at, posted_at)
     VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15)`)
    .bind(id, bot.uid, `bot-${id}`, iso(took), yday, iso(unlock), iso(openUntil), iso(new Date(now.getTime() + 7 * 86_400_000)), fullKey, blurKey, tags, String(b.place ?? "目黒区").slice(0, 20),
      mode === "posted" ? "posted" : "sealed", mode === "posted" ? iso(now) : null, mode === "posted" ? iso(now) : null).run();
  return c.json({ shot_id: id, mode });
});
