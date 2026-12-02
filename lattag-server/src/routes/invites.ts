import { Hono } from "hono";
import type { AppEnv } from "../types.ts";
import { iso } from "../types.ts";
import { userCard, userRow } from "../profile.ts";
import { hit } from "../limits.ts";

// ログインなしで 見られる 招待:名前・@ID・写真の URL・タグ だけ(検索エンジンには 出さない)
export const inviteWeb = new Hono<AppEnv>();

const CODE_RE = /^[A-Za-z0-9]{12}$/;
export const APP_ID = "G79GN2S2U5.com.tatsukikitagawa.laternew2";

async function invitePayload(c: any) {
  const code = c.req.param("code");
  if (!CODE_RE.test(code)) return null;
  const inv = await c.env.DB.prepare("SELECT owner_uid FROM invites WHERE code = ?1 AND revoked_at IS NULL AND expires_at > ?2 AND used_count < max_uses").bind(code, iso(c.get("now"))).first();
  if (!inv) return null;
  const u = await userRow(c.env, inv.owner_uid);
  if (!u) return null;
  const card = await userCard(c.env, u, c.get("now"));
  return { name: card.name, handle: card.handle, avatarUrl: card.avatarUrl, tags: card.tags };
}

inviteWeb.get("/v1/invites/:code", async (c) => {
  const p = await invitePayload(c);
  return p ? c.json(p, 200, { "x-robots-tag": "noindex, nofollow", "cache-control": "no-store" }) : c.json({ error: "not_found" }, 404);
});

// Universal Links:/i/* を この アプリで ひらく(リダイレクト なし・application/json)
inviteWeb.get("/.well-known/apple-app-site-association", (c) =>
  c.body(JSON.stringify({ applinks: { details: [{ appIDs: [APP_ID], components: [{ "/": "/i/*", comment: "Lattag の 招待リンク" }] }] } }), 200, { "content-type": "application/json", "cache-control": "public, max-age=3600" }));
inviteWeb.get("/apple-app-site-association", (c) => c.redirect("/.well-known/apple-app-site-association", 301));

const esc = (s: string) => s.replace(/[&<>"']/g, (ch) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[ch]!));

function page(opts: { title: string; desc: string; body: string; noindex?: boolean }) {
  return `<!doctype html><html lang="ja"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>${esc(opts.title)}</title><meta name="description" content="${esc(opts.desc)}"><meta name="robots" content="noindex,nofollow"><meta name="referrer" content="no-referrer">
<meta property="og:title" content="${esc(opts.title)}"><meta property="og:description" content="${esc(opts.desc)}"><meta property="og:type" content="website"><meta name="theme-color" content="#000000">
<style>:root{color-scheme:dark}*{box-sizing:border-box}body{margin:0;background:#000;color:#f5f5f7;font:16px/1.6 -apple-system,BlinkMacSystemFont,"Hiragino Sans",sans-serif;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px}
main{width:100%;max-width:380px;text-align:center}.logo{font-weight:900;font-size:30px;letter-spacing:-.5px;margin-bottom:28px}.card{background:#0e0e10;border:1px solid rgba(255,255,255,.08);border-radius:24px;padding:28px 20px}
.av{width:88px;height:88px;border-radius:50%;background:#26262a;margin:0 auto 14px;object-fit:cover;display:flex;align-items:center;justify-content:center;font-size:34px;font-weight:800}
h1{font-size:20px;margin:0 0 4px}.sub{color:#a3a3ab;font-size:14px;margin:0 0 18px}.tags{display:flex;gap:6px;justify-content:center;flex-wrap:wrap;margin-bottom:18px}.tag{background:#151517;border-radius:999px;padding:3px 10px;font-size:12px;color:#a3a3ab}
.btn{display:block;width:100%;border-radius:18px;padding:16px;font-weight:800;font-size:16px;text-decoration:none;margin-top:10px}.p{background:#c8f25a;color:#14180a}.g{background:#151517;color:#f5f5f7}.d{background:#151517;color:#66666e}
small{display:block;color:#66666e;margin-top:16px;font-size:12px}</style></head><body><main><div class="logo">Lattag</div>${opts.body}</main></body></html>`;
}

// 招待ページ(アプリが 入っていれば Universal Links で アプリが ひらく。入って いなければ この ページ)
inviteWeb.get("/i/:code", async (c) => {
  const ip = c.req.header("cf-connecting-ip") ?? "unknown";
  const h = { "content-type": "text/html; charset=utf-8", "x-robots-tag": "noindex, nofollow", "cache-control": "no-store" };
  if (!(await hit(c.env, "invitePage", ip, c.get("now")))) return c.body("しばらく してから もう一度", 429, h);
  const code = c.req.param("code");
  const p = await invitePayload(c);
  if (!p) return c.html(page({ title: "Lattag の 招待", desc: "この リンクは 使えません", body: `<div class="card"><h1>リンクの 期限が 切れました</h1><p class="sub">もう一度 送って もらって ください</p></div>` }), 404, h);
  const store = c.env.APP_STORE_URL ? `<a class="btn g" href="${esc(c.env.APP_STORE_URL)}">App Store で 入手</a>` : `<span class="btn d">App Store で 入手(準備中)</span>`;
  const av = p.avatarUrl ? `<img class="av" src="${esc(p.avatarUrl)}" alt="">` : `<div class="av">${esc(Array.from(p.name)[0] ?? "L")}</div>`;
  const tags = p.tags?.length ? `<div class="tags">${p.tags.map((t: any) => `<span class="tag">#${esc(String(t.t ?? t))}</span>`).join("")}</div>` : "";
  const body = `<div class="card">${av}<h1>${esc(p.name)}</h1><p class="sub">@${esc(p.handle)} から Friend の 招待</p>${tags}
<a class="btn p" href="lattag://i/${esc(code)}">アプリで 開く</a>${store}<small>Lattag は 撮った 次の 日の 9:00 に ひらく 写真の SNS です</small></div>`;
  return c.html(page({ title: `${p.name} から Lattag の 招待`, desc: `@${p.handle} と Friend に なろう`, body }), 200, h);
});
