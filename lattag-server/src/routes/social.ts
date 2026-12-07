import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv, Env } from "../types.ts";
import { iso, pair, uuid, convId, HANDLE_RE } from "../types.ts";
import { body, clean, err, type Ctx } from "../util.ts";
import { coverForViewer, userCard, userCardFor, userRow } from "../profile.ts";
import { areFriends, canSeePins, canSeeProfile, dropFollowsBetween, isBlockedEither } from "../policy.ts";
import { publicKeys, recentOf } from "../public.ts";
import { hit, LIMITS, used } from "../limits.ts";
import { notifyLater } from "../push.ts";
import { signedUrl } from "../signing.ts";
import { CARD_H, CARD_MAX_BYTES, CARD_W, cardKey, deleteCards, jpegSize } from "../invite_card.ts";
import { hideShotIfReported, isHideVote } from "../safety.ts";

export const socialRoutes = new Hono<AppEnv>();

async function relation(env: Env, me: string, other: string): Promise<"me" | "friend" | "requested" | "incoming" | "none"> {
  if (me === other) return "me";
  if (await areFriends(env, me, other)) return "friend";
  const out = await env.DB.prepare("SELECT 1 x FROM friend_requests WHERE from_uid = ?1 AND to_uid = ?2 AND status = 'pending'").bind(me, other).first();
  if (out) return "requested";
  const inc = await env.DB.prepare("SELECT 1 x FROM friend_requests WHERE from_uid = ?1 AND to_uid = ?2 AND status = 'pending'").bind(other, me).first();
  return inc ? "incoming" : "none";
}

/** 共通の Friend(見る人も Friend の 人だけ・最大3人・顔と名前。人数は 返さない) */
async function mutuals(env: Env, a: string, b: string, now: Date) {
  const rows = (await env.DB.prepare(
    `SELECT u.uid, u.handle, u.display_name, u.avatar_key, u.avatar_updated_at, u.tags_json, u.tz, u.created_at FROM users u
       WHERE u.deleted_at IS NULL AND u.banned_at IS NULL
         AND u.uid IN (SELECT CASE WHEN uid_a = ?1 THEN uid_b ELSE uid_a END FROM friendships WHERE uid_a = ?1 OR uid_b = ?1)
         AND u.uid IN (SELECT CASE WHEN uid_a = ?2 THEN uid_b ELSE uid_a END FROM friendships WHERE uid_a = ?2 OR uid_b = ?2)
       ORDER BY u.display_name LIMIT 3`).bind(a, b).all<any>()).results ?? [];
  return Promise.all(rows.map(async (r) => { const c = await userCard(env, r, now); return { uid: c.uid, name: c.name, avatarUrl: c.avatarUrl }; }));
}

/** 待って いる 申請だけを 承認に する。変わらなければ false(取り消し・断る・2重の 承認と ぶつかった)→ Friend にも 通知にも 進まない */
async function acceptPending(env: Env, id: string, now: Date): Promise<boolean> {
  const r = await env.DB.prepare("UPDATE friend_requests SET status = 'accepted', decided_at = ?2 WHERE id = ?1 AND status = 'pending'").bind(id, iso(now)).run();
  return (r.meta?.changes ?? 0) > 0;
}

async function makeFriends(env: Env, a: string, b: string, now: Date) {
  const [x, y] = pair(a, b);
  await env.DB.prepare("INSERT OR IGNORE INTO friendships (uid_a, uid_b, created_at) VALUES (?1,?2,?3)").bind(x, y, iso(now)).run();
}
/**
 * 同時に おたがいが 申請した 時(どちらも 相手の 申請を まだ 見て いなかった)の あと始末。自分の 申請(myId)を 入れた あとに 呼ぶ。
 * 相手の 待って いる 申請が あれば 両方 承認して Friend(通知は「友だちに なった」)。相手が 先に まとめて いれば(自分の 申請が もう 承認ずみ)それも Friend。
 * どちらも 申請中の まま のこって、2人とも「申請中」で 止まる のを ふせぐ。true = Friend に なった
 */
async function settleCrossed(c: Ctx, me: string, to: string, myId: string, now: Date): Promise<boolean> {
  const rev = await c.env.DB.prepare("SELECT id FROM friend_requests WHERE from_uid = ?1 AND to_uid = ?2 AND status = 'pending'").bind(to, me).first<{ id: string }>();
  if (rev) {                                                                // 2つを 1つの 書きこみで 承認(先に 書いた 方 だけが 数を 得る → 通知は 1回)
    const r = await c.env.DB.prepare("UPDATE friend_requests SET status = 'accepted', decided_at = ?4 WHERE status = 'pending' AND ((id = ?1 AND from_uid = ?2 AND to_uid = ?3) OR (id = ?5 AND from_uid = ?3 AND to_uid = ?2))")
      .bind(rev.id, to, me, iso(now), myId).run();
    if ((r.meta?.changes ?? 0) > 0) {
      await makeFriends(c.env, me, to, now);
      await notifyLater(c, to, "accepted", me);
      return true;
    }
  }
  const mine = await c.env.DB.prepare("SELECT status FROM friend_requests WHERE id = ?1").bind(myId).first<{ status: string }>();
  if (mine?.status !== "accepted") return false;
  await makeFriends(c.env, me, to, now);                                    // 相手の 側の 書きこみを 待たない(同じ 組は 1つ だけ)
  return true;
}

async function breakFriendship(env: Env, a: string, b: string) {
  const [x, y] = pair(a, b);
  await env.DB.prepare("DELETE FROM friendships WHERE uid_a = ?1 AND uid_b = ?2").bind(x, y).run();
  await env.DB.prepare("DELETE FROM messages WHERE conv_id = ?1").bind(convId(a, b)).run();         // 2人の DM は 両方から 消える
}

// ---- 人 ----
socialRoutes.get("/users/by-handle/:handle", async (c) => {            // 完全一致だけ(名簿を 抜かれない)
  const me = c.get("uid"), now = c.get("now");
  if (!(await hit(c.env, "byHandle", me, now))) return err(c, 429, "rate_limited");
  const h = c.req.param("handle").toLowerCase().replace(/^@/, "");
  if (!HANDLE_RE.test(h)) return err(c, 404, "not_found");
  const u = await c.env.DB.prepare("SELECT uid FROM users WHERE handle = ?1").bind(h).first<{ uid: string }>();
  if (!u || !(await canSeeProfile(c.env, me, u.uid))) return err(c, 404, "not_found");
  const row = (await userRow(c.env, u.uid))!;
  const rel = await relation(c.env, me, u.uid);
  return c.json({ ...(await userCardFor(c.env, row, now, rel)), relation: rel, ...(await publicKeys(c.env, me, u.uid, now)) });   // 公開垢の キーは 公開の 時 だけ 付く
});

socialRoutes.get("/users/:uid", async (c) => {
  const me = c.get("uid"), now = c.get("now"), uid = c.req.param("uid");
  if (!(await canSeeProfile(c.env, me, uid))) return err(c, 404, "not_found");
  const row = await userRow(c.env, uid);
  if (!row) return err(c, 404, "not_found");
  const rel = await relation(c.env, me, uid);
  const pub = await publicKeys(c.env, me, uid, now);
  // 公開垢を 友だちで ない 人が 見る 時だけ 数える(名簿を 抜かれない ように)。鍵垢 ・ 友だちの プロフィールは 今と 同じ
  if (pub.visibility === "public" && rel !== "friend" && rel !== "me" && !(await hit(c.env, "publicProfile", me, now))) return err(c, 429, "rate_limited");
  let since: string | null = null;
  if (rel === "friend") { const [x, y] = pair(me, uid); since = (await c.env.DB.prepare("SELECT created_at FROM friendships WHERE uid_a = ?1 AND uid_b = ?2").bind(x, y).first<{ created_at: string }>())?.created_at ?? null; }
  const out: any = { ...(await userCardFor(c.env, row, now, rel)), nameEmoji: row.name_emoji, avatarDate: row.avatar_key ? row.avatar_updated_at : null, ...(await coverForViewer(c.env, row, rel, now, me)), relation: rel, since: since ? since.slice(0, 7) : null, mutual: rel === "me" ? [] : await mutuals(c.env, me, uid, now) };
  if (await canSeePins(c.env, me, uid)) out.pins = await pinsOf(c.env, uid, now); else out.pins = null;
  if (rel === "friend") {                                                   // v161:Friend の 時だけ SHOTS・KEPT(のせた 枚数・1年のこした 枚数)。フォロワー数のような くらべる 数は 出さない
    const n = await c.env.DB.prepare("SELECT COUNT(*) AS shots, COALESCE(SUM(CASE WHEN kept_at IS NOT NULL THEN 1 ELSE 0 END), 0) AS kept FROM shots WHERE owner_uid = ?1 AND state IN ('opened','posted','private')").bind(uid).first<{ shots: number; kept: number }>();
    out.stats = { shots: n?.shots ?? 0, kept: n?.kept ?? 0 };
  }
  // 公開垢(0009):visibility ・ following(初期値の 時は 付けない)・ 公開の 写真(7日 以内 ・ 9:00 前は locked)
  Object.assign(out, pub);
  if (pub.visibility === "public") out.recent = await recentOf(c.env, me, uid, now);
  return c.json(out);
});

async function pinsOf(env: Env, uid: string, now: Date) {
  const rows = (await env.DB.prepare("SELECT id, full_key, taken_at, tags_json, place_label FROM shots WHERE owner_uid = ?1 AND state = 'posted' AND pinned_at IS NOT NULL AND full_key IS NOT NULL ORDER BY pinned_at DESC LIMIT 3").bind(uid).all<any>()).results ?? [];
  return Promise.all(rows.map(async (r) => ({ id: r.id, url: await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, r.full_key, now), takenAt: r.taken_at, tags: JSON.parse(r.tags_json), place: r.place_label })));
}
socialRoutes.get("/users/:uid/pins", async (c) => {
  const me = c.get("uid"), uid = c.req.param("uid");
  if (!(await canSeePins(c.env, me, uid))) return err(c, 404, "not_found");
  return c.json({ pins: await pinsOf(c.env, uid, c.get("now")) });
});

// ---- 申請 ----
const toBody = z.object({ to_uid: z.string().min(1).max(128) });
socialRoutes.post("/friend-requests", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, toBody);
  if (!b) return err(c, 400, "bad_input");
  const to = b.to_uid;
  if (to === me) return err(c, 400, "bad_input");
  if (!(await hit(c.env, "request", me, now))) return err(c, 429, "rate_limited");
  if (!(await canSeeProfile(c.env, me, to))) return err(c, 404, "not_found");
  if (await areFriends(c.env, me, to)) return err(c, 409, "already_friends");
  const reverse = await c.env.DB.prepare("SELECT id FROM friend_requests WHERE from_uid = ?1 AND to_uid = ?2 AND status = 'pending'").bind(to, me).first<{ id: string }>();
  if (reverse) {                                                            // おたがいに 申請 → すぐ Friend
    if (!(await acceptPending(c.env, reverse.id, now))) return err(c, 404, "not_found");   // その 間に 取り消された・断られた
    await makeFriends(c.env, me, to, now);
    await notifyLater(c, to, "accepted", me);
    return c.json({ status: "friends" });
  }
  const id = uuid();
  try { await c.env.DB.prepare("INSERT INTO friend_requests (id, from_uid, to_uid, status, created_at) VALUES (?1,?2,?3,'pending',?4)").bind(id, me, to, iso(now)).run(); }
  catch { return c.json({ status: "requested" }); }                       // もう 申請ずみ
  if (await settleCrossed(c, me, to, id, now)) return c.json({ status: "friends" });   // その 間に 相手も 申請して いた
  await notifyLater(c, to, "request", me);
  return c.json({ status: "requested", id }, 201);
});

socialRoutes.get("/friend-requests", async (c) => {
  const me = c.get("uid"), now = c.get("now"), box = c.req.query("box") === "out" ? "out" : "in";
  const rows = (await c.env.DB.prepare(box === "in"
    ? "SELECT id, from_uid AS other, created_at FROM friend_requests WHERE to_uid = ?1 AND status = 'pending' ORDER BY created_at DESC LIMIT 100"
    : "SELECT id, to_uid AS other, created_at FROM friend_requests WHERE from_uid = ?1 AND status = 'pending' ORDER BY created_at DESC LIMIT 100").bind(me).all<any>()).results ?? [];
  const out = [];
  for (const r of rows) {                                                   // 待って いる 申請の 相手は Friend では ない → タグは 空(友だち前に 見せない)
    if (!(await canSeeProfile(c.env, me, r.other))) continue;
    const u = await userRow(c.env, r.other); if (!u) continue;
    out.push({ id: r.id, createdAt: r.created_at, user: await userCardFor(c.env, u, now, "none"), mutual: await mutuals(c.env, me, r.other, now) });
  }
  return c.json({ requests: out });
});

socialRoutes.post("/friend-requests/:id/accept", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const r = await c.env.DB.prepare("SELECT id, from_uid FROM friend_requests WHERE id = ?1 AND to_uid = ?2 AND status = 'pending'").bind(c.req.param("id"), me).first<{ id: string; from_uid: string }>();
  if (!r || !(await canSeeProfile(c.env, me, r.from_uid))) return err(c, 404, "not_found");
  if (!(await acceptPending(c.env, r.id, now))) return err(c, 404, "not_found");   // その 間に 取り消された・断った・2重の 承認
  await makeFriends(c.env, me, r.from_uid, now);
  await notifyLater(c, r.from_uid, "accepted", me);
  return c.json({ status: "friends" });
});

socialRoutes.post("/friend-requests/:id/decline", async (c) => {         // 相手には 知らせない(通知を 呼ばない)
  const r = await c.env.DB.prepare("UPDATE friend_requests SET status = 'declined', decided_at = ?3 WHERE id = ?1 AND to_uid = ?2 AND status = 'pending'").bind(c.req.param("id"), c.get("uid"), iso(c.get("now"))).run();
  return (r.meta?.changes ?? 0) ? c.json({ ok: true }) : err(c, 404, "not_found");
});

socialRoutes.delete("/friend-requests/:id", async (c) => {
  const r = await c.env.DB.prepare("UPDATE friend_requests SET status = 'cancelled', decided_at = ?3 WHERE id = ?1 AND from_uid = ?2 AND status = 'pending'").bind(c.req.param("id"), c.get("uid"), iso(c.get("now"))).run();
  return (r.meta?.changes ?? 0) ? c.json({ ok: true }) : err(c, 404, "not_found");
});

// 相手の uid で 取り消す(自分が 出した 待って いる 申請だけ。一覧の 100件の 上限に かからない)。待って いる 申請が なければ 404
socialRoutes.delete("/friend-requests/to/:uid", async (c) => {
  const r = await c.env.DB.prepare("UPDATE friend_requests SET status = 'cancelled', decided_at = ?3 WHERE from_uid = ?1 AND to_uid = ?2 AND status = 'pending'").bind(c.get("uid"), c.req.param("uid"), iso(c.get("now"))).run();
  return (r.meta?.changes ?? 0) ? c.json({ ok: true }) : err(c, 404, "not_found");
});

// ---- Friend ----
socialRoutes.get("/friends", async (c) => {                                // 合計の 人数は 返さない
  const me = c.get("uid"), now = c.get("now");
  let after = { n: "", u: "" };
  const cur = c.req.query("cursor");
  if (cur) { try { after = JSON.parse(atob(cur)); } catch { return err(c, 400, "bad_cursor"); } }
  const rows = (await c.env.DB.prepare(
    `SELECT u.uid, u.handle, u.display_name, u.avatar_key, u.avatar_updated_at, u.tags_json, u.tz, u.created_at FROM users u
       WHERE u.deleted_at IS NULL AND u.banned_at IS NULL
         AND u.uid IN (SELECT CASE WHEN uid_a = ?1 THEN uid_b ELSE uid_a END FROM friendships WHERE uid_a = ?1 OR uid_b = ?1)
         AND (u.display_name > ?2 OR (u.display_name = ?2 AND u.uid > ?3))
       ORDER BY u.display_name, u.uid LIMIT 51`).bind(me, after.n, after.u).all<any>()).results ?? [];
  const page = rows.slice(0, 50);
  const next = rows.length > 50 ? btoa(JSON.stringify({ n: page[49].display_name, u: page[49].uid })) : null;
  return c.json({ friends: await Promise.all(page.map((r) => userCard(c.env, r, now))), next });
});

socialRoutes.delete("/friends/:uid", async (c) => {                        // 相手には 知らせない
  await breakFriendship(c.env, c.get("uid"), c.req.param("uid"));
  return new Response(null, { status: 204 });
});

// ---- 招待リンク(https://<origin>/i/<code>)----
// コード:54字の 中から 12文字(約 10^21 通り・推測できない)。期限 7日・使える 回数 10回・1人 1回だけ。
// リンクで Friend に なったら 招待した 本人に 通知(APNs)。外す ときは ふつうの Friend 解除(DELETE /friends/:uid)
const CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789";
const newCode = (): string => { const a = crypto.getRandomValues(new Uint8Array(24)); let o = ""; for (const b of a) { if (o.length < 12 && b < 216) o += CODE_ALPHABET[b % CODE_ALPHABET.length]; } return o.length === 12 ? o : newCode(); };
export const INVITE_TTL_MS = 7 * 86_400_000, INVITE_MAX_USES = 10, INVITE_ACTIVE_CAP = 5;
const CODE_RE = /^[A-Za-z0-9]{12}$/;
const activeInvite = (now: Date) => ({ sql: "revoked_at IS NULL AND expires_at > ?2 AND used_count < max_uses", arg: iso(now) });

// リンクを 作る(いま 使える リンクが あれば それを かえす。{ regenerate: true } で 前の リンクを ぜんぶ 止めて 作りなおす)
socialRoutes.post("/invites", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  if (!(await hit(c.env, "invite", me, now))) return err(c, 429, "rate_limited");
  const b = await c.req.json().catch(() => ({})) as { regenerate?: boolean; kind?: string };
  const kind = b?.kind === "story" ? "story" : "direct";              // direct = LINE などで 送る・QR(ひらいて 即 Friend)/ story = ストーリーに 貼る(申請制)
  const a = activeInvite(now);
  if (b?.regenerate) {
    const old = (await c.env.DB.prepare("SELECT code FROM invites WHERE owner_uid = ?1 AND kind = ?2 AND revoked_at IS NULL").bind(me, kind).all<{ code: string }>()).results ?? [];
    await c.env.DB.prepare("UPDATE invites SET revoked_at = ?2 WHERE owner_uid = ?1 AND kind = ?3 AND revoked_at IS NULL").bind(me, iso(now), kind).run();
    await deleteCards(c.env, old.map((r) => r.code));                                          // 止めた リンクの カードも 消す
  }
  else {
    const cur = await c.env.DB.prepare(`SELECT code, expires_at, max_uses, used_count FROM invites WHERE owner_uid = ?1 AND kind = ?3 AND ${a.sql} ORDER BY created_at DESC LIMIT 1`).bind(me, a.arg, kind).first<any>();
    if (cur) return c.json({ code: cur.code, url: `${c.env.INVITE_ORIGIN}/i/${cur.code}`, expiresAt: cur.expires_at, remaining: cur.max_uses - cur.used_count, kind });
  }
  const n = (await c.env.DB.prepare(`SELECT COUNT(*) n FROM invites WHERE owner_uid = ?1 AND kind = ?3 AND ${a.sql}`).bind(me, a.arg, kind).first<{ n: number }>())?.n ?? 0;
  if (n >= INVITE_ACTIVE_CAP) return err(c, 409, "too_many");
  const code = newCode(), exp = iso(new Date(now.getTime() + INVITE_TTL_MS));
  await c.env.DB.prepare("INSERT INTO invites (code, owner_uid, created_at, expires_at, max_uses, used_count, kind) VALUES (?1,?2,?3,?4,?5,0,?6)").bind(code, me, iso(now), exp, INVITE_MAX_USES, kind).run();
  return c.json({ code, url: `${c.env.INVITE_ORIGIN}/i/${code}`, expiresAt: exp, remaining: INVITE_MAX_USES, kind }, 201);
});

// 止める(作った 人だけ)
socialRoutes.delete("/invites/:code", async (c) => {
  await c.env.DB.prepare("UPDATE invites SET revoked_at = ?3 WHERE code = ?1 AND owner_uid = ?2 AND revoked_at IS NULL").bind(c.req.param("code"), c.get("uid"), iso(c.get("now"))).run();
  if (await c.env.DB.prepare("SELECT 1 x FROM invites WHERE code = ?1 AND owner_uid = ?2").bind(c.req.param("code"), c.get("uid")).first()) await deleteCards(c.env, [c.req.param("code")]);
  return c.json({ stopped: true });
});

// カードを 置く(作った 本人だけ・JPEG・1200×630 ちょうど・400KB 以下)。同じ コードは 上書き。/i/<コード> の og:image に なる
socialRoutes.put("/invites/:code/card", async (c) => {
  const me = c.get("uid"), now = c.get("now"), code = c.req.param("code");
  if (!CODE_RE.test(code)) return err(c, 404, "not_found");
  if (!(await hit(c.env, "inviteCard", me, now))) return err(c, 429, "rate_limited");
  const a = activeInvite(now);
  const inv = await c.env.DB.prepare(`SELECT 1 x FROM invites WHERE code = ?1 AND owner_uid = ?3 AND ${a.sql}`).bind(code, a.arg, me).first();
  if (!inv) return err(c, 404, "not_found");                                                   // ない・他人の・止めた・期限切れは 同じ 返事
  if ((c.req.header("content-type") ?? "").split(";")[0].trim().toLowerCase() !== "image/jpeg") return err(c, 400, "bad_type");
  const declared = Number(c.req.header("content-length") ?? 0);
  if (declared > CARD_MAX_BYTES) return err(c, 400, "too_large");
  const bytes = new Uint8Array(await c.req.arrayBuffer());
  if (bytes.length === 0 || bytes.length > CARD_MAX_BYTES) return err(c, 400, bytes.length ? "too_large" : "bad_image");
  const size = jpegSize(bytes);
  if (!size) return err(c, 400, "bad_image");
  if (size.w !== CARD_W || size.h !== CARD_H) return err(c, 400, "bad_size");
  await c.env.MEDIA.put(cardKey(code), bytes, { httpMetadata: { contentType: "image/jpeg" } });
  return c.json({ ok: true, url: `${c.env.INVITE_ORIGIN}/og/i/${code}.jpg` });
});

// リンクで Friend に なる。ない・期限切れ・止めた・回数 いっぱい・自分・ブロック・もう 使った(外されたあと)は ぜんぶ 同じ 404。まちがいは 数える
socialRoutes.post("/invites/:code/accept", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const ip = c.req.header("cf-connecting-ip") ?? "unknown";
  if ((await used(c.env, "inviteFailUser", me, now)) >= LIMITS.inviteFailUser.max || (await used(c.env, "inviteFailIp", ip, now)) >= LIMITS.inviteFailIp.max) return err(c, 429, "rate_limited");
  const miss = async () => { await hit(c.env, "inviteFailUser", me, now); await hit(c.env, "inviteFailIp", ip, now); return err(c, 404, "not_found"); };
  const code = c.req.param("code");
  if (!CODE_RE.test(code)) return await miss();
  const inv = await c.env.DB.prepare("SELECT owner_uid, revoked_at, expires_at, max_uses, used_count, kind FROM invites WHERE code = ?1").bind(code).first<any>();
  if (!inv || inv.revoked_at || new Date(inv.expires_at) <= now || inv.owner_uid === me || !(await canSeeProfile(c.env, me, inv.owner_uid))) return await miss();
  const storyRequest = async () => {
    const reverse = await c.env.DB.prepare("SELECT id FROM friend_requests WHERE from_uid = ?1 AND to_uid = ?2 AND status = 'pending'").bind(inv.owner_uid, me).first<{ id: string }>();
    if (reverse && await acceptPending(c.env, reverse.id, now)) {                                            // 相手も すでに 申請して いた → すぐ Friend(その 間に 取り消されたら ふつうの 申請へ)
      await makeFriends(c.env, me, inv.owner_uid, now);
      await notifyLater(c, inv.owner_uid, "accepted", me);
      return c.json({ status: "friends" });
    }
    const id = uuid();
    try { await c.env.DB.prepare("INSERT INTO friend_requests (id, from_uid, to_uid, status, created_at) VALUES (?1,?2,?3,'pending',?4)").bind(id, me, inv.owner_uid, iso(now)).run(); }
    catch { return c.json({ status: "requested" }); }                                                        // もう 申請ずみ
    if (await settleCrossed(c, me, inv.owner_uid, id, now)) return c.json({ status: "friends" });           // その 間に 相手も 申請して いた
    await notifyLater(c, inv.owner_uid, "request", me);
    return c.json({ status: "requested" });
  };
  if (await c.env.DB.prepare("SELECT 1 x FROM invite_uses WHERE code = ?1 AND uid = ?2").bind(code, me).first()) {
    if (await areFriends(c.env, me, inv.owner_uid)) return c.json({ status: "friends" });
    if (inv.kind === "story") {
      const last = await c.env.DB.prepare("SELECT status FROM friend_requests WHERE from_uid = ?1 AND to_uid = ?2 ORDER BY created_at DESC, rowid DESC LIMIT 1").bind(me, inv.owner_uid).first<{ status: string }>();
      if (last?.status === "pending") return c.json({ status: "requested" });                                // 申請ずみ
      if (last?.status === "cancelled") {                                                                    // 自分で 取り消した あとは 同じ リンクで もう一度 申請できる(回数も まちがいも 数えない)
        if (!(await hit(c.env, "request", me, now))) return err(c, 429, "rate_limited");                     // 申請 → 取り消しの くり返しで 通知を 送りつけない
        return await storyRequest();
      }
    }
    return await miss();                                                                                     // 外された・ことわられた あとは 同じ リンクで もどれない
  }
  if (await areFriends(c.env, me, inv.owner_uid)) return c.json({ status: "friends" });                    // もう Friend(回数は 使わない)
  const r = await c.env.DB.prepare("UPDATE invites SET used_count = used_count + 1 WHERE code = ?1 AND revoked_at IS NULL AND expires_at > ?2 AND used_count < max_uses").bind(code, iso(now)).run();
  if (!(r.meta?.changes ?? 0)) return await miss();                                                           // 回数が いっぱい
  await c.env.DB.prepare("INSERT OR IGNORE INTO invite_uses (code, uid, used_at) VALUES (?1,?2,?3)").bind(code, me, iso(now)).run();
  if (inv.kind === "story") return await storyRequest();                                                   // ストーリーの リンク:申請制(開いた 人が 申請 → 招待した 人が 承認で Friend)
  await makeFriends(c.env, me, inv.owner_uid, now);
  await c.env.DB.prepare("UPDATE friend_requests SET status = 'accepted', decided_at = ?3 WHERE status = 'pending' AND ((from_uid = ?1 AND to_uid = ?2) OR (from_uid = ?2 AND to_uid = ?1))").bind(me, inv.owner_uid, iso(now)).run();
  await notifyLater(c, inv.owner_uid, "invite_accepted", me);                            // 招待した 本人に 通知
  return c.json({ status: "friends" });
});

// ---- ブロック・ミュート・通報 ----
socialRoutes.post("/blocks", async (c) => {
  const me = c.get("uid");
  const b = await body(c, z.object({ uid: z.string().min(1).max(128) }));
  if (!b || b.uid === me) return err(c, 400, "bad_input");
  const t = iso(c.get("now"));
  await c.env.DB.prepare("INSERT OR IGNORE INTO blocks (blocker, blocked, created_at) VALUES (?1,?2,?3)").bind(me, b.uid, t).run();
  await breakFriendship(c.env, me, b.uid);
  await c.env.DB.prepare("DELETE FROM friend_requests WHERE (from_uid = ?1 AND to_uid = ?2) OR (from_uid = ?2 AND to_uid = ?1)").bind(me, b.uid).run();
  await c.env.DB.prepare("DELETE FROM mutes WHERE muter = ?1 AND muted = ?2").bind(me, b.uid).run();
  await dropFollowsBetween(c.env, me, b.uid);                                 // フォローも 両方向 切る(ブロックを 外しても 戻らない)
  return c.json({ ok: true });                                                // 知らせない
});
socialRoutes.delete("/blocks/:uid", async (c) => { await c.env.DB.prepare("DELETE FROM blocks WHERE blocker = ?1 AND blocked = ?2").bind(c.get("uid"), c.req.param("uid")).run(); return new Response(null, { status: 204 }); });
socialRoutes.get("/blocks", async (c) => {
  const now = c.get("now");
  const rows = (await c.env.DB.prepare("SELECT u.uid, u.handle, u.display_name, u.avatar_key, u.avatar_updated_at, u.tags_json, u.tz, u.created_at FROM blocks b JOIN users u ON u.uid = b.blocked WHERE b.blocker = ?1 ORDER BY b.created_at DESC LIMIT 200").bind(c.get("uid")).all<any>()).results ?? [];
  return c.json({ blocked: await Promise.all(rows.map((r) => userCardFor(c.env, r, now, "none"))) });   // ブロックした 人は Friend では ない(タグは 出さない)
});
socialRoutes.post("/mutes", async (c) => {
  const b = await body(c, z.object({ uid: z.string().min(1).max(128) }));
  if (!b || b.uid === c.get("uid")) return err(c, 400, "bad_input");
  await c.env.DB.prepare("INSERT OR IGNORE INTO mutes (muter, muted, created_at) VALUES (?1,?2,?3)").bind(c.get("uid"), b.uid, iso(c.get("now"))).run();
  return c.json({ ok: true });
});
socialRoutes.delete("/mutes/:uid", async (c) => { await c.env.DB.prepare("DELETE FROM mutes WHERE muter = ?1 AND muted = ?2").bind(c.get("uid"), c.req.param("uid")).run(); return new Response(null, { status: 204 }); });

const reportBody = z.object({ target_type: z.enum(["user", "shot", "reply", "message"]), target_id: z.string().min(1).max(128),
  reason: z.enum(["nudity", "violence", "bullying", "spam", "self_harm", "minor_safety", "other"]), note: z.string().max(200).optional() });
socialRoutes.post("/reports", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  if (!(await hit(c.env, "report", me, now))) return err(c, 429, "rate_limited");
  const b = await body(c, reportBody);
  if (!b) return err(c, 400, "bad_input");
  // 段階52(決定 7):写真の 通報は、その 写真を 見られる ・ 作った ばかりで ない 人の もの だけ 外す 数に 入れる(safety.ts の isHideVote)
  const vote = b.target_type === "shot" && (await isHideVote(c.env, me, b.target_id, now));
  await c.env.DB.prepare("INSERT INTO reports (id, reporter_uid, target_type, target_id, reason, note, created_at, hide_vote) VALUES (?1,?2,?3,?4,?5,?6,?7,?8)")
    .bind(uuid(), me, b.target_type, b.target_id, b.reason, b.note ? clean(b.note) : null, iso(now), vote ? 1 : 0).run();
  // 通報した 人からは すぐ 見えなくする(ミュートと 同じ)
  let muted: string | null = null;
  if (b.target_type === "user") muted = b.target_id;
  else if (b.target_type === "shot") muted = (await c.env.DB.prepare("SELECT owner_uid FROM shots WHERE id = ?1").bind(b.target_id).first<{ owner_uid: string }>())?.owner_uid ?? null;
  else if (b.target_type === "message") muted = (await c.env.DB.prepare("SELECT sender_uid FROM messages WHERE id = ?1").bind(b.target_id).first<{ sender_uid: string }>())?.sender_uid ?? null;
  if (muted && muted !== me) await c.env.DB.prepare("INSERT OR IGNORE INTO mutes (muter, muted, created_at) VALUES (?1,?2,?3)").bind(me, muted, iso(now)).run();
  // 段階52(決定 7):同じ 写真に ちがう 3人 → 公開(友だち 以外)から 外す。友だちには 見える まま。運営は GET /admin/shots/flagged で 見て もどす / 消す
  const hidden = vote ? await hideShotIfReported(c.env, b.target_id, now) : false;
  // 運営への メールは 送らない(決定 8:メールは 新しく 作らない)。運営は GET /admin/reports ・ /admin/shots/flagged で 見る(docs/moderation.md)
  console.log(JSON.stringify({ r: "report", uid: me, type: b.target_type, reason: b.reason, ...(hidden ? { hidden: true } : {}) }));
  return c.json({ ok: true }, 201);
});

// ---- CloudKit からの 移行(12/17 の あと・30日で 閉じる)。おたがいが 申し出た 組 だけ Friend に する ----
const ckLink = z.object({ ck_user_id: z.string().min(3).max(128) });
async function resolveClaims(env: Env, uid: string, now: Date) {
  const mine = await env.DB.prepare("SELECT ck_user_id FROM ck_links WHERE uid = ?1").bind(uid).first<{ ck_user_id: string }>();
  if (!mine) return;
  const pairs = (await env.DB.prepare(
    `SELECT l.uid AS other FROM ck_friend_claims c JOIN ck_links l ON l.ck_user_id = c.other_ck_user_id
       WHERE c.uid = ?1 AND EXISTS (SELECT 1 FROM ck_friend_claims r WHERE r.uid = l.uid AND r.other_ck_user_id = ?2)`).bind(uid, mine.ck_user_id).all<{ other: string }>()).results ?? [];
  for (const p of pairs) if (p.other !== uid && !(await isBlockedEither(env, uid, p.other))) await makeFriends(env, uid, p.other, now);
}
socialRoutes.post("/migrate/ck-link", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  if (!(await hit(c.env, "migrate", me, now))) return err(c, 429, "rate_limited");
  const b = await body(c, ckLink);
  if (!b) return err(c, 400, "bad_input");
  const taken = await c.env.DB.prepare("SELECT uid FROM ck_links WHERE ck_user_id = ?1").bind(b.ck_user_id).first<{ uid: string }>();
  if (taken && taken.uid !== me) return err(c, 409, "ck_taken");              // 同じ ID を 2人が 登録 できない
  await c.env.DB.prepare("INSERT OR IGNORE INTO ck_links (uid, ck_user_id, created_at) VALUES (?1,?2,?3)").bind(me, b.ck_user_id, iso(now)).run();
  await resolveClaims(c.env, me, now);
  return c.json({ ok: true });
});
socialRoutes.post("/migrate/ck-friends", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  if (!(await hit(c.env, "migrate", me, now))) return err(c, 429, "rate_limited");
  const b = await body(c, z.object({ other_ck_user_ids: z.array(z.string().min(3).max(128)).max(500) }));
  if (!b) return err(c, 400, "bad_input");
  for (const o of b.other_ck_user_ids) await c.env.DB.prepare("INSERT OR IGNORE INTO ck_friend_claims (uid, other_ck_user_id, created_at) VALUES (?1,?2,?3)").bind(me, o, iso(now)).run();
  await resolveClaims(c.env, me, now);
  // 相手が あとから 申し出た 時に 成立する ように、相手側の 評価も 行う
  const others = (await c.env.DB.prepare("SELECT uid FROM ck_links WHERE ck_user_id IN (SELECT other_ck_user_id FROM ck_friend_claims WHERE uid = ?1)").bind(me).all<{ uid: string }>()).results ?? [];
  for (const o of others) await resolveClaims(c.env, o.uid, now);
  return c.json({ ok: true });
});

export { isBlockedEither };
