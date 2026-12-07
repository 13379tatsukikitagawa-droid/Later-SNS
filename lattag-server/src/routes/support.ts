// 段階52(決定 8):アプリの 中の 問い合わせ(メールは 新しく 作らない)。D1 に 入れて、運営は GET /admin/support で 読む。
// ログには 本文を 出さない(uid の 頭 と 種類 だけ)。退会で 消す(me.ts)。
import { Hono } from "hono";
import { z } from "zod";
import type { AppEnv } from "../types.ts";
import { iso, uuid } from "../types.ts";
import { body, clean, err } from "../util.ts";
import { hit } from "../limits.ts";

export const supportRoutes = new Hono<AppEnv>();

export const SUPPORT_KINDS = ["bug", "account", "safety", "other"] as const;
export const SUPPORT_BODY_MAX = 2000;
/** アプリの 版(例 1.4.2 (318))。見えない 字や 長い 字は 入れない */
const APP_VERSION_RE = /^[0-9A-Za-z.()\- ]{1,32}$/;

const supportBody = z.object({
  kind: z.enum(SUPPORT_KINDS).default("other"),
  body: z.string().max(SUPPORT_BODY_MAX * 2),           // 字数は 下で 文字(コードポイント)で 数える
  app_version: z.string().regex(APP_VERSION_RE).optional(),
});

supportRoutes.post("/support", async (c) => {
  const me = c.get("uid"), now = c.get("now");
  const b = await body(c, supportBody);
  if (!b) return err(c, 400, "bad_input");
  const text = clean(b.body).trim();
  const n = Array.from(text).length;
  if (n < 1 || n > SUPPORT_BODY_MAX) return err(c, 400, "bad_input");
  if (!(await hit(c.env, "support", me, now))) return err(c, 429, "rate_limited");      // 5通/日(まちがった 形は 数えない)
  const id = uuid();
  await c.env.DB.prepare("INSERT INTO support_messages (id, uid, kind, body, app_version, created_at) VALUES (?1,?2,?3,?4,?5,?6)")
    .bind(id, me, b.kind, text, b.app_version ?? null, iso(now)).run();
  console.log(JSON.stringify({ r: "support", uid: me.slice(0, 6), kind: b.kind }));
  return c.json({ ok: true, id }, 201);
});
