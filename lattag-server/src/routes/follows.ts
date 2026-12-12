// 公開垢(0009):鍵 / 公開の 切りかえ ・ フォロー(承認なし ・ 公開垢だけ)・ フォロワーを 外す ・ 本人だけの 一覧(数は 返さない)。
// 約束:privacy_contract.md。鍵垢の ふるまいは 変えない(友だちは 今までどおり 申請 → 承認)。
import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv } from "../types.ts";
import { iso } from "../types.ts";
import { body, err, type Ctx } from "../util.ts";
import { areFriends, canSeeProfile, isPublicAccount } from "../policy.ts";
import { hit } from "../limits.ts";
import { notifyLater } from "../push.ts";
import { userCardFor } from "../profile.ts";
import { isAdultBirthYear, makeAccountPrivate, saveBirthYear } from "../safety.ts";

export const followRoutes = new Hono<AppEnv>();

// ---- 鍵 / 公開 ----
// 段階52(決定 6):公開に する 時は 生まれ年が 要る ・ 18歳未満は 公開に できない(403 { error: "age", code: "age" })。
// 生まれ年は PATCH /v1/me の birth_year か、この 本文の birth_year(1回で すませる 時)で 入れる
followRoutes.put("/me/visibility", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, z.object({ visibility: z.enum(["private", "public"]), birth_year: z.number().int().optional() }));
  if (!b) return err(c, 400, "bad_input");
  const read = () => c.env.DB.prepare("SELECT visibility, visibility_changed_at, birth_year FROM users WHERE uid = ?1").bind(me).first<{ visibility: string; visibility_changed_at: string | null; birth_year: number | null }>();
  if (!(await read())) return err(c, 404, "not_found");
  if (b.birth_year !== undefined) {
    const bad = await saveBirthYear(c.env, me, b.birth_year, now);                       // 公開垢が 18歳未満の 年を 入れたら ここで 鍵に もどる
    if (bad) return err(c, bad === "birth_year_locked" ? 409 : 400, bad);
  }
  const cur = (await read())!;
  // 公開に する 時は 今 公開でも 年齢を 見る(回数は 数えない)。0010 より 前に 公開に した 人(生まれ年 なし)も ここで 聞かれる
  // (policy.ts の isPublicAccount が 生まれ年 なしを 鍵と 同じに 扱うので、同じ 値で 200 を 返すと「公開の はず」と うそに なる)。生まれ年が まだ なら needsBirthYear
  if (b.visibility === "public" && !isAdultBirthYear(cur.birth_year, now)) return c.json({ error: "age", code: "age", ...(cur.birth_year == null ? { needsBirthYear: true } : {}) }, 403);
  if (cur.visibility === b.visibility) return c.json({ visibility: cur.visibility, changedAt: cur.visibility_changed_at });   // 同じ 値は 何も しない(数えない)
  if (!(await hit(c.env, "visibility", me, now))) return err(c, 429, "rate_limited");
  const t = iso(now);
  if (b.visibility === "private") await makeAccountPrivate(c.env, me, now);               // フォロワーを 外し、前の 写真も 友だちだけ に もどす(safety.ts)
  else await c.env.DB.prepare("UPDATE users SET visibility = ?2, visibility_changed_at = ?3 WHERE uid = ?1").bind(me, b.visibility, t).run();
  console.log(JSON.stringify({ r: "visibility", uid: me.slice(0, 6), v: b.visibility }));
  return c.json({ visibility: b.visibility, changedAt: t });
});

// ---- フォロー ----
followRoutes.post("/follows", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, z.object({ uid: z.string().min(1).max(128) }));
  if (!b || b.uid === me) return err(c, 400, "bad_input");
  if (!(await hit(c.env, "follow", me, now))) return err(c, 429, "rate_limited");
  if (!(await canSeeProfile(c.env, me, b.uid))) return err(c, 404, "not_found");          // いない ・ 退会 ・ BAN ・ ブロック(どちら向きも)
  if (!(await isPublicAccount(c.env, b.uid, now))) return err(c, 409, "private_account");     // 鍵垢 → アプリは 友だち申請へ
  const r = await c.env.DB.prepare("INSERT OR IGNORE INTO follows (follower, followee, created_at) VALUES (?1,?2,?3)").bind(me, b.uid, iso(now)).run();
  if (!(r.meta?.changes ?? 0)) return c.json({ status: "following" });                    // もう フォロー中
  // 同時に 相手が 鍵に もどした 時、のこった 行が また 公開に した 時に だまって 戻らない ように 確かめなおす
  if (!(await isPublicAccount(c.env, b.uid, now))) {
    await c.env.DB.prepare("DELETE FROM follows WHERE follower = ?1 AND followee = ?2").bind(me, b.uid).run();
    return err(c, 409, "private_account");
  }
  // 同じ 2人の 通知は 1日 1回(フォロー → やめる → フォロー で 送りつけ られない)
  if (await hit(c.env, "followNotify", `${me}|${b.uid}`, now)) await notifyLater(c, b.uid, "follow", me);
  return c.json({ status: "following" }, 201);
});

followRoutes.delete("/follows/:uid", async (c) => {                          // やめる(知らせない)
  await c.env.DB.prepare("DELETE FROM follows WHERE follower = ?1 AND followee = ?2").bind(c.get("uid"), c.req.param("uid")).run();
  return new Response(null, { status: 204 });
});

followRoutes.delete("/followers/:uid", async (c) => {                        // フォロワーを 外す(知らせない ・ 相手は また フォローできる)
  await c.env.DB.prepare("DELETE FROM follows WHERE follower = ?1 AND followee = ?2").bind(c.req.param("uid"), c.get("uid")).run();
  return new Response(null, { status: 204 });
});

// ---- 本人だけの 一覧(新しい 順 ・ 50件ずつ ・ 合計の 数は 返さない)----
const PAGE = 50;
async function listOf(c: Ctx, which: "followers" | "following") {
  const me = c.get("uid"), now = c.get("now");
  let after: { t: string; u: string } | null = null;
  const cur = c.req.query("cursor");
  if (cur) {
    try { const j = JSON.parse(atob(cur)); if (typeof j?.t !== "string" || typeof j?.u !== "string") throw 0; after = j; }
    catch { return err(c, 400, "bad_cursor"); }
  }
  const [mine, other] = which === "followers" ? ["followee", "follower"] : ["follower", "followee"];
  const rows = (await c.env.DB.prepare(
    `SELECT u.uid, u.handle, u.display_name, u.avatar_key, u.avatar_updated_at, u.tags_json, u.tz, u.created_at, u.cover_shot_id, u.name_emoji, f.created_at AS followed_at
       FROM follows f JOIN users u ON u.uid = f.${other}
      WHERE f.${mine} = ?1 AND u.deleted_at IS NULL AND u.banned_at IS NULL
        AND u.uid NOT IN (SELECT blocked FROM blocks WHERE blocker = ?1) AND u.uid NOT IN (SELECT blocker FROM blocks WHERE blocked = ?1)
        AND (?2 IS NULL OR f.created_at < ?2 OR (f.created_at = ?2 AND u.uid < ?3))
      ORDER BY f.created_at DESC, u.uid DESC LIMIT ?4`).bind(me, after?.t ?? null, after?.u ?? "", PAGE + 1).all<any>()).results ?? [];
  const page = rows.slice(0, PAGE);
  const next = rows.length > PAGE ? btoa(JSON.stringify({ t: page[PAGE - 1].followed_at, u: page[PAGE - 1].uid })) : null;
  const users = [];
  for (const r of page) {
    const rel = (await areFriends(c.env, me, r.uid)) ? "friend" : "none";                 // タグは 友だち だけ
    users.push({ ...(await userCardFor(c.env, r, now, rel)), followedAt: r.followed_at });
  }
  return c.json(which === "followers" ? { followers: users, next } : { following: users, next });
}
followRoutes.get("/followers", (c) => listOf(c, "followers"));
followRoutes.get("/following", (c) => listOf(c, "following"));
