import { Hono, type Context } from "hono";
import { z } from "zod";
import type { AppEnv } from "../types.ts";
import { iso } from "../types.ts";
import { body, clean, err } from "../util.ts";
import { hit, LIMITS, used } from "../limits.ts";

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
