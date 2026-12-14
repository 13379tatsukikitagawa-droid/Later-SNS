import { Hono, type Context } from "hono";
import { z } from "zod";
import type { AppEnv } from "../types.ts";
import { iso, uuid } from "../types.ts";
import { body, clean, err } from "../util.ts";
import { hit, LIMITS, used } from "../limits.ts";
import { areFriends, isBlockedEither } from "../policy.ts";
import { notifyLater } from "../push.ts";
import { userRow } from "../profile.ts";

// Trip の 合言葉。公開DB(誰でも 読める)に 置いて いた GroupInvite の かわり。
// - 合言葉は 作った 人(Trip の 持ち主)だけが 登録 / 作りなおし / 止める
// - 引けるのは ログイン ずみの 人だけ。まちがいを 数えて(ユーザー 10回/時・IP 30回/時)こえたら 429
// - ない・期限切れ・止めた は ぜんぶ 同じ 404(ちがいを 教えない)
export const tripRoutes = new Hono<AppEnv>();

const TRIP_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
// 新しい 長い 形 / 前の 形(hikari-2741)/ もっと 前の 形(peach408)。すでに 配った 合言葉も 登録できる
const CODE_RES = [/^[a-z]+(-[a-z]+){2}-[2-9]{4}$/, /^[a-z]+-\d{4}$/, /^[a-z]+\d{2,3}$/];
export const validCode = (s: string) => s.length <= 48 && CODE_RES.some((r) => r.test(s));
const normCode = (s: unknown) => String(s ?? "").normalize("NFKC").trim().toLowerCase().replace(/[\s_]+/g, "-").replace(/^#+/, "");

const DAY = 86_400_000, DEFAULT_TTL = 60 * DAY, MAX_TTL = 120 * DAY, GRACE = DAY;
function expiry(now: Date, endsAtMs?: number) {
  const e = endsAtMs && Number.isFinite(endsAtMs) && endsAtMs > now.getTime() ? endsAtMs + GRACE : now.getTime() + DEFAULT_TTL;
  return new Date(Math.min(e, now.getTime() + MAX_TTL));
}
const okShareUrl = (u: string) => { try { const x = new URL(u); return x.protocol === "https:" && (x.hostname === "www.icloud.com" || x.hostname === "icloud.com") && u.length <= 600; } catch { return false; } };

const putBody = z.object({ code: z.string(), shareURL: z.string(), groupName: z.string().max(40).default(""), memberCount: z.number().int().min(0).max(99).default(0), endsAt: z.number().optional() }).strict();

// 登録 / 作りなおし の 中身(PUT と rotate で 同じ)。
// 前の 合言葉を 消す ・ 新しい 合言葉を 入れる は 1つの batch(D1 では 1つの トランザクション):
// とちゅうで 失敗しても「前の 合言葉が 消えて 新しいのも ない」には ならない
async function register(c: Context<AppEnv>, rotate: boolean) {
  const me = c.get("uid"), now = c.get("now");
  const tripId = (c.req.param("tripId") ?? "").toLowerCase();
  if (!TRIP_ID.test(tripId)) return err(c, 400, "bad_trip");
  if (!(await hit(c.env, "tripManage", me, now))) return err(c, 429, "rate_limited");
  const b = await body(c, putBody);
  if (!b) return err(c, 400, "bad_input");
  const code = normCode(b.code);
  if (!validCode(code)) return err(c, 400, "bad_code");
  if (!okShareUrl(b.shareURL)) return err(c, 400, "bad_url");
  const owner = await c.env.DB.prepare("SELECT owner_uid FROM trip_invites WHERE trip_id = ?1 LIMIT 1").bind(tripId).first<{ owner_uid: string }>();
  if (owner && owner.owner_uid !== me) return err(c, 403, "not_owner");
  const taken = await c.env.DB.prepare("SELECT trip_id FROM trip_invites WHERE code = ?1").bind(code).first<{ trip_id: string }>();
  if (taken && taken.trip_id !== tripId) return err(c, 409, "code_taken");
  // 作りなおしは かならず 新しい 合言葉に(同じ 合言葉を 送ると 期限の 更新に なって しまい、前の KEY が 生きのこる)
  if (rotate && taken) return err(c, 409, "same_code");
  const exp = iso(expiry(now, b.endsAt));
  await c.env.DB.batch([
    c.env.DB.prepare("DELETE FROM trip_invites WHERE expires_at <= ?1").bind(iso(now)),
    c.env.DB.prepare("DELETE FROM trip_invites WHERE trip_id = ?1 AND code != ?2").bind(tripId, code),
    c.env.DB.prepare(
      `INSERT INTO trip_invites (code, trip_id, owner_uid, share_url, group_name, member_count, created_at, expires_at) VALUES (?1,?2,?3,?4,?5,?6,?7,?8)
       ON CONFLICT(code) DO UPDATE SET share_url = ?4, group_name = ?5, member_count = ?6, expires_at = ?8`)
      .bind(code, tripId, me, b.shareURL, clean(b.groupName), b.memberCount, iso(now), exp),
  ]);
  console.log(JSON.stringify({ r: rotate ? "trip_invite_rotate" : "trip_invite_put", uid: me }));    // 合言葉そのものは ログに 出さない
  return c.json({ code, expiresAt: exp });
}

// 登録 / 期限の 更新:同じ Trip の 前の 合言葉は ぜんぶ 使えなく なる。同じ 合言葉の くりかえしは 期限と リンクの 更新だけ
tripRoutes.put("/trip-invites/:tripId", (c) => register(c, false));

// KEY を 作りなおす(持ち主だけ)。前の KEY と /t/<前の KEY> の リンクは すぐ 使えなく なる。同じ KEY は 409 same_code
tripRoutes.post("/trip-invites/:tripId/rotate", (c) => register(c, true));

// 止める(持ち主だけ)
tripRoutes.delete("/trip-invites/:tripId", async (c) => {
  const me = c.get("uid");
  const tripId = c.req.param("tripId").toLowerCase();
  if (!TRIP_ID.test(tripId)) return err(c, 400, "bad_trip");
  await c.env.DB.prepare("DELETE FROM trip_invites WHERE trip_id = ?1 AND owner_uid = ?2").bind(tripId, me).run();
  return c.json({ stopped: true });
});

// 段階80:Trip を つくる 時に えらんだ 友だち へ 招待を 送る(持ち主 だけ ・ KEY を 登録 ずみの Trip だけ)。
// 送れるのは 友だち(相互)で ブロックの ない 人 だけ(ほかは だまって 外す)。
// 同じ 人には 1つの Trip で 1行 ・ 通知も はじめての 1回 だけ。共有リンクは 受け取った 本人が お知らせで 読む 時に 渡す
const friendsBody = z.object({ to: z.array(z.string().min(1).max(128)).min(1).max(30) }).strict();
tripRoutes.post("/trip-invites/:tripId/friends", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const tripId = (c.req.param("tripId") ?? "").toLowerCase();
  if (!TRIP_ID.test(tripId)) return err(c, 400, "bad_trip");
  const b = await body(c, friendsBody);
  if (!b) return err(c, 400, "bad_input");
  if (!(await hit(c.env, "tripManage", me, now))) return err(c, 429, "rate_limited");
  const own = await c.env.DB.prepare("SELECT 1 x FROM trip_invites WHERE trip_id = ?1 AND owner_uid = ?2 AND expires_at > ?3 LIMIT 1").bind(tripId, me, iso(now)).first();
  if (!own) return err(c, 404, "not_found");                                   // KEY が まだ ない ・ 持ち主で ない ・ 期限切れ
  const sent: string[] = [];
  for (const to of [...new Set(b.to)]) {
    if (to === me || !(await areFriends(c.env, me, to)) || (await isBlockedEither(c.env, me, to))) continue;
    const r = await c.env.DB.prepare("INSERT INTO trip_friend_invites (id, trip_id, from_uid, to_uid, created_at) VALUES (?1,?2,?3,?4,?5) ON CONFLICT(trip_id, to_uid) DO NOTHING")
      .bind(uuid(), tripId, me, to, iso(now)).run();
    sent.push(to);
    if ((r.meta?.changes ?? 0) > 0) await notifyLater(c, to, "trip_invite", me);
  }
  console.log(JSON.stringify({ r: "trip_friend_invite", uid: me, n: sent.length }));
  return c.json({ sent });
});

// 段階80:自分あての Trip の 招待(お知らせの Trip の 行)。今も 友だちで ブロックの ない 人から の、KEY が 生きて いる Trip だけ
tripRoutes.get("/trip-invites/inbox", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const rows = (await c.env.DB.prepare(
    `SELECT f.id, f.trip_id, f.from_uid, f.created_at, t.share_url, t.group_name, t.member_count FROM trip_friend_invites f
       JOIN trip_invites t ON t.trip_id = f.trip_id AND t.owner_uid = f.from_uid
       WHERE f.to_uid = ?1 AND t.expires_at > ?2 ORDER BY f.created_at DESC LIMIT 30`).bind(me, iso(now)).all<any>()).results ?? [];
  const out = [];
  for (const r of rows) {
    const u = await userRow(c.env, r.from_uid);
    if (!u || !(await areFriends(c.env, me, r.from_uid)) || (await isBlockedEither(c.env, me, r.from_uid))) continue;
    out.push({ id: r.id, tripId: r.trip_id, fromUid: r.from_uid, fromName: u.display_name, groupName: r.group_name, memberCount: r.member_count, shareURL: r.share_url, createdAt: r.created_at });
  }
  return c.json({ invites: out });
});

// 段階80:お知らせの Trip の 行を 消す(受け取った 本人 だけ ・ 送った 人には 知らせない)
tripRoutes.delete("/trip-invites/inbox/:id", async (c) => {
  await c.env.DB.prepare("DELETE FROM trip_friend_invites WHERE id = ?1 AND to_uid = ?2").bind(c.req.param("id"), c.get("uid")).run();
  return c.json({ removed: true });
});

// 合言葉 → 共有リンク
tripRoutes.post("/trip-invites/resolve", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const ip = c.req.header("cf-connecting-ip") ?? "unknown";
  if ((await used(c.env, "tripResolveFailUser", me, now)) >= LIMITS.tripResolveFailUser.max || (await used(c.env, "tripResolveFailIp", ip, now)) >= LIMITS.tripResolveFailIp.max) {
    console.log(JSON.stringify({ r: "trip_resolve", uid: me, limited: true }));
    return err(c, 429, "rate_limited");
  }
  const b = await body(c, z.object({ code: z.string().max(120) }).strict());
  const code = b ? normCode(b.code) : "";
  const row = validCode(code)
    ? await c.env.DB.prepare("SELECT share_url, group_name, member_count FROM trip_invites WHERE code = ?1 AND expires_at > ?2").bind(code, iso(now)).first<any>()
    : null;
  if (!row) {
    await hit(c.env, "tripResolveFailUser", me, now); await hit(c.env, "tripResolveFailIp", ip, now);
    console.log(JSON.stringify({ r: "trip_resolve", uid: me, ok: false }));    // 合言葉そのものは ログに 出さない
    return err(c, 404, "not_found");
  }
  console.log(JSON.stringify({ r: "trip_resolve", uid: me, ok: true }));
  return c.json({ shareURL: row.share_url, groupName: row.group_name, memberCount: row.member_count });
});
