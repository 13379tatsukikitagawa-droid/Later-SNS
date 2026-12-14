import { Hono } from "hono";
import type { AppEnv, Env } from "./types.ts";
import { safeEqual } from "./signing.ts";
import { verifyFirebaseToken } from "./auth.ts";
import { verifyMedia } from "./signing.ts";
import { meRoutes } from "./routes/me.ts";
import { socialRoutes } from "./routes/social.ts";
import { dmRoutes } from "./routes/dm.ts";
import { shotRoutes } from "./routes/shots.ts";
import { postSocialRoutes } from "./routes/post_social.ts";
import { postDecoRoutes } from "./routes/post_decos.ts";
import { todayPreviewRoutes } from "./routes/today_preview.ts";
import { teaserRoutes } from "./routes/teasers.ts";
import { adminRoutes } from "./routes/admin.ts";
import { tripRoutes } from "./routes/trips.ts";
import { followRoutes } from "./routes/follows.ts";
import { inviteWeb } from "./routes/invites.ts";
import { supportRoutes } from "./routes/support.ts";
import { suggestRoutes } from "./routes/suggest.ts";
import { discoverRoutes } from "./routes/discover.ts";
import { searchRoutes } from "./routes/search.ts";

/** `Range: bytes=a-b` / `bytes=a-` / `bytes=-n` を 1つ だけ 読む。無い ・ 読めない ・ 2つ以上 は null(ぜんぶ 返す)。範囲の 外は "unsatisfiable" */
export function parseRange(h: string | undefined, size: number): { offset: number; length: number } | "unsatisfiable" | null {
  const m = /^bytes=(\d*)-(\d*)$/.exec((h ?? "").trim());
  if (!m || (m[1] === "" && m[2] === "")) return null;
  if (m[1] === "") {                                            // 終わりから n バイト
    const n = Number(m[2]);
    if (n === 0 || size === 0) return "unsatisfiable";
    const len = Math.min(n, size);
    return { offset: size - len, length: len };
  }
  const start = Number(m[1]);
  if (start >= size) return "unsatisfiable";
  const end = m[2] === "" ? size - 1 : Math.min(Number(m[2]), size - 1);
  if (end < start) return null;                                 // 正しくない 形は 無視(ぜんぶ 返す)
  return { offset: start, length: end - start + 1 };
}

export type Verify =(token: string, projectId: string) => Promise<string | null>;

export function createApp(verify: Verify = (t, p) => verifyFirebaseToken(t, p)) {
  const app = new Hono<AppEnv>();

  // 時刻:production では 必ず 本物。dev / test だけ X-Debug-Now で 上書きできる
  app.use("*", async (c, next) => {
    let now = new Date();
    const dbg = c.req.header("x-debug-now");
    if (dbg && (c.env.ENV === "dev" || c.env.ENV === "test")) { const d = new Date(dbg); if (!isNaN(d.getTime())) now = d; }
    c.set("now", now);
    await next();
  });

  app.get("/health", (c) => c.text("ok"));

  // 写真(署名つき URL。ログイン なし)
  app.get("/m/:key", async (c) => {
    const key = await verifyMedia(c.env.MEDIA_SIGNING_SECRET, c.req.param("key"), c.req.query("e"), c.req.query("s"), c.get("now"));
    if (!key) return c.json({ error: "forbidden" }, 403);
    // 中身の 種類は R2 に 置いた 時の httpMetadata(写真 = image/jpeg ・ 動画 = video/mp4)。動画の 再生は Range(206)で 少しずつ 読む
    const head = await c.env.MEDIA.head(key);
    if (!head) return c.json({ error: "not_found" }, 404);
    const base: Record<string, string> = { "content-type": head.httpMetadata?.contentType ?? "image/jpeg", "cache-control": "private, max-age=600", "accept-ranges": "bytes" };
    const range = parseRange(c.req.header("range"), head.size);
    if (range === "unsatisfiable") return new Response(null, { status: 416, headers: { ...base, "content-range": `bytes */${head.size}` } });
    if (range) {
      const o = await c.env.MEDIA.get(key, { range: { offset: range.offset, length: range.length } });
      if (!o) return c.json({ error: "not_found" }, 404);
      return new Response(o.body, { status: 206, headers: { ...base, "content-length": String(range.length), "content-range": `bytes ${range.offset}-${range.offset + range.length - 1}/${head.size}` } });
    }
    const o = await c.env.MEDIA.get(key);
    if (!o) return c.json({ error: "not_found" }, 404);
    return new Response(o.body, { headers: { ...base, "content-length": String(head.size) } });
  });

  // ログインなしの 招待ページ(中身は 名前・@ID・写真・タグだけ)
  app.route("/", inviteWeb);
  // 運営(ADMIN_TOKEN)
  app.route("/admin", adminRoutes);

  // ここから ログイン必須(Firebase の ID トークン)
  app.use("/v1/*", async (c, next) => {
    // dev だけ:Apple サインインなしで テスト用ユーザー(uid が sim_ か bot_ で はじまる)として 動く(X-Admin-Token + X-Dev-Uid)。
    // 本物の ユーザーの uid では 403。production では この 道は 無い(ヘッダーは 無視して ふつうの 認証)
    const devUid = c.req.header("x-dev-uid");
    let uid: string | null = null;
    if (devUid && (c.env.ENV === "dev" || c.env.ENV === "test")) {
      const adm = c.req.header("x-admin-token") ?? "";
      if (!c.env.ADMIN_TOKEN || !safeEqual(new TextEncoder().encode(adm), new TextEncoder().encode(c.env.ADMIN_TOKEN))) return c.json({ error: "unauthorized" }, 401);
      if (!/^(sim|bot)_[a-z0-9_]{1,40}$/.test(devUid)) return c.json({ error: "forbidden" }, 403);
      uid = devUid;
    } else {
      const h = c.req.header("authorization") ?? "";
      const token = h.startsWith("Bearer ") ? h.slice(7) : "";
      uid = token ? await verify(token, c.env.FIREBASE_PROJECT_ID) : null;
    }
    if (!uid) return c.json({ error: "unauthorized" }, 401);
    c.set("uid", uid);
    const path = new URL(c.req.url).pathname;
    // はじめての 設定(POST /v1/me)と ID の 空き確認だけは users に 無くても 通る
    const open = (path === "/v1/me" && c.req.method === "POST") || path.startsWith("/v1/handles/");
    if (!open) {
      const u = await c.env.DB.prepare("SELECT banned_at, deleted_at FROM users WHERE uid = ?1").bind(uid).first<{ banned_at: string | null; deleted_at: string | null }>();
      if (!u || u.banned_at || u.deleted_at) return c.json({ error: "forbidden" }, 403);
    }
    await next();
  });

  app.route("/v1", searchRoutes);                           // 名前 か @ID で さがす(0014)。/users/:uid より 先
  app.route("/v1", discoverRoutes);                         // S116:Lattag に いる 人(0022)。/users/:uid より 先
  app.route("/v1", meRoutes);
  app.route("/v1", socialRoutes);
  app.route("/v1", dmRoutes);
  app.route("/v1", shotRoutes);
  app.route("/v1", postSocialRoutes);                       // 段階91:投稿の コメント ・ シール
  app.route("/v1", postDecoRoutes);                         // 段階109:デコる
  app.route("/v1", todayPreviewRoutes);                     // 段階93:プロフィールの 今日の ぼかし(友だちで ない 人にも)
  app.route("/v1", teaserRoutes);                           // 段階95:予告(Lattag の ストーリー ・ 友だち だけ ・ 通知なし)
  app.route("/v1", tripRoutes);
  app.route("/v1", followRoutes);
  app.route("/v1", supportRoutes);                          // 段階52:問い合わせ
  app.route("/v1", suggestRoutes);                          // おすすめの 友だち(0011)

  app.notFound((c) => c.json({ error: "not_found" }, 404));
  app.onError((e, c) => {
    console.log(JSON.stringify({ r: "error", uid: c.get("uid") ?? null, msg: String(e?.message ?? e).slice(0, 120) }));   // ログに 本文・URL を 出さない
    return c.json({ error: "server_error" }, 500);
  });
  return app;
}

export type { Env };
