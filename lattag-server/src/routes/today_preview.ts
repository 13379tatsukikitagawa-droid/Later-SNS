import { Hono } from "hono";
import type { AppEnv, Env } from "../types.ts";
import { addDays, dayOf, isShootingWindow } from "../clock.ts";
import { err } from "../util.ts";
import { areFriends, canSeeProfile } from "../policy.ts";
import { signedUrl } from "../signing.ts";

// 段階93:プロフィールの「今日の写真」の ぼかし(友だちで ない 人にも)。
// 返すのは 32px 以下の ぼかしの 絵(署名つき ・ 短い 期限)と 撮った 時刻 と 枚数 だけ。本物の 写真 ・ ひとこと ・ タグ ・ 場所は 出さない。
// 見える 決まり:見る 人が プロフィールを 見られる(どちらも ブロック なし ・ 持ち主が 止められて いない)。
// 持ち主が「名前で 見つかる」を 切って いて、友だちでも 申請中(どちら向き)でも ない 時は 何も 返さない。
// 時刻の 決まりは フィードと 同じ(見る 人の 0:00〜9:00 は 何も 返さない ・ 9:00 から きのうの 分)。

export const todayPreviewRoutes = new Hono<AppEnv>();

const TZ_DEFAULT = "Asia/Tokyo";
async function tzOf(env: Env, uid: string): Promise<string> {
  return (await env.DB.prepare("SELECT tz FROM users WHERE uid = ?1").bind(uid).first<{ tz: string }>())?.tz ?? TZ_DEFAULT;
}

async function mayPreview(env: Env, viewer: string, owner: string): Promise<boolean> {
  if (!(await canSeeProfile(env, viewer, owner))) return false;
  const u = await env.DB.prepare("SELECT discoverable FROM users WHERE uid = ?1").bind(owner).first<{ discoverable: number | null }>();
  if ((u?.discoverable ?? 1) !== 0) return true;
  if (await areFriends(env, viewer, owner)) return true;
  const req = await env.DB.prepare(
    "SELECT 1 x FROM friend_requests WHERE status = 'pending' AND ((from_uid = ?1 AND to_uid = ?2) OR (from_uid = ?2 AND to_uid = ?1)) LIMIT 1",
  ).bind(viewer, owner).first();
  return !!req;
}

todayPreviewRoutes.get("/users/:uid/today-preview", async (c) => {
  const me = c.get("uid"), now = c.get("now"), owner = c.req.param("uid");
  if (owner === me) return err(c, 404, "not_found");                                  // 自分の 写真は 端末に ある
  if (!(await mayPreview(c.env, me, owner))) return c.json({ preview: null });
  const tz = await tzOf(c.env, me);
  if (!isShootingWindow(now, tz)) return c.json({ preview: null, lights_off: true });
  const yday = addDays(dayOf(now, tz), -1);
  const rows = (await c.env.DB.prepare(
    "SELECT blur_key, taken_at FROM shots WHERE owner_uid = ?1 AND taken_day = ?2 AND state IN ('sealed','opened','posted') ORDER BY taken_at DESC LIMIT 3",
  ).bind(owner, yday).all<{ blur_key: string | null; taken_at: string }>()).results ?? [];
  if (rows.length === 0) return c.json({ preview: null });
  const latest = rows[0];
  const blurUrl = latest.blur_key ? await signedUrl(c.env.API_ORIGIN, c.env.MEDIA_SIGNING_SECRET, latest.blur_key, now) : null;
  return c.json({ preview: { blurUrl, takenAt: latest.taken_at, count: rows.length } });
});
