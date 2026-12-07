import { Hono } from "hono";
import type { AppEnv } from "../types.ts";
import { iso } from "../types.ts";
import { userCard, userRow } from "../profile.ts";
import { hit } from "../limits.ts";
import { OG_INVITE_JPEG_BASE64 } from "../og_invite.ts";
import { cardKey } from "../invite_card.ts";
import { validCode as validTripKey } from "./trips.ts";
import { copy } from "../copy.ts";

// ログインなしで 見られる 招待:名前・@ID・アイコンの URL・種類 だけ(タグは 友だち前に 見せない ・ 検索エンジンには 出さない)
export const inviteWeb = new Hono<AppEnv>();

const CODE_RE = /^[A-Za-z0-9]{12}$/;
export const APP_ID = "G79GN2S2U5.com.tatsukikitagawa.laternew2";

async function invitePayload(c: any) {
  const code = c.req.param("code");
  if (!CODE_RE.test(code)) return null;
  const inv = await c.env.DB.prepare("SELECT owner_uid, kind FROM invites WHERE code = ?1 AND revoked_at IS NULL AND expires_at > ?2 AND used_count < max_uses").bind(code, iso(c.get("now"))).first();
  if (!inv) return null;
  const u = await userRow(c.env, inv.owner_uid);
  if (!u) return null;
  const card = await userCard(c.env, u, c.get("now"));
  return { name: card.name, handle: card.handle, avatarUrl: card.avatarUrl, kind: inv.kind === "story" ? "story" : "direct" };
}

inviteWeb.get("/v1/invites/:code", async (c) => {
  const ip = c.req.header("cf-connecting-ip") ?? "unknown";
  if (!(await hit(c.env, "invitePage", ip, c.get("now")))) return c.json({ error: "rate_limited" }, 429, { "cache-control": "no-store" });
  const p = await invitePayload(c);
  return p ? c.json(p, 200, { "x-robots-tag": "noindex, nofollow", "cache-control": "no-store" }) : c.json({ error: "not_found" }, 404);
});

// Universal Links:/i/*(友だちの 招待)だけを この アプリで ひらく(リダイレクト なし・application/json)。
// /t/*(Trip の 招待・F-F-11)は わざと 入れない:今 App Store に ある 版は lattag.app の applinks を 持つが /t/ を 読めない ので、
// 入れると その 版の 人は アプリが ひらいて 何も 起きない。/t/ は 下の ページに 着き、「アプリで開く」(lattag://t/<KEY>)は 古い 版も 新しい 版も 読める。
// 古い 版が いなくなるか、最低バージョンを 強制 してから /t/* を 足す
inviteWeb.get("/.well-known/apple-app-site-association", (c) =>
  c.body(JSON.stringify({ applinks: { details: [{ appIDs: [APP_ID], components: [{ "/": "/i/*", comment: "Lattag の 招待リンク" }] }] } }), 200, { "content-type": "application/json", "cache-control": "public, max-age=3600" }));
inviteWeb.get("/apple-app-site-association", (c) => c.redirect("/.well-known/apple-app-site-association", 301));

// LINE などの プレビューカードの 絵(1200×630・黒地・ライム・チェキ2枚)。Worker が 返す(静的ファイルの ない dev でも 同じ)
export const OG_INVITE_PATH = "/og/invite.jpg";
let ogBytes: Uint8Array | null = null;
inviteWeb.get(OG_INVITE_PATH, (c) => {
  ogBytes ??= Uint8Array.from(atob(OG_INVITE_JPEG_BASE64), (ch) => ch.charCodeAt(0));
  return new Response(ogBytes, { status: 200, headers: { "content-type": "image/jpeg", "cache-control": "public, max-age=86400" } });
});

// 招待ごとの カード(アプリが 描いて 上げた 絵)。なければ 404(ページは 固定の 絵を 出す)
inviteWeb.get("/og/i/:file", async (c) => {
  const m = /^([A-Za-z0-9]{12})\.jpg$/.exec(c.req.param("file"));
  if (!m) return c.body("not found", 404);
  const o = await c.env.MEDIA.get(cardKey(m[1]));
  if (!o) return c.body("not found", 404, { "cache-control": "no-store" });
  return new Response(o.body, { status: 200, headers: { "content-type": "image/jpeg", "cache-control": "public, max-age=300" } });
});

const esc = (s: string) => s.replace(/[&<>"']/g, (ch) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[ch]!));

// LINE の 中の ブラウザ(userAgent に " Line/")では、外の ブラウザで ひらきなおす(?openExternalBrowser=1)。ページの JS で やる(サーバーの 302 だと LINE が カードを 作る 時に og タグを 読めない)
export const LINE_JS = `(function(){try{var l=location;if(/ Line\\//.test(navigator.userAgent)&&!/[?&]openExternalBrowser=/.test(l.search)){l.replace(l.pathname+(l.search?l.search+"&":"?")+"openExternalBrowser=1"+l.hash)}}catch(e){}})();`;

// F-Z-13:リンクを コピーしてから App Store へ(コピーできない 時も そのまま 進む ・ 待つのは 最大 0.6秒)
export const COPY_THEN_GO_JS = `function lattagCopyThenGo(a){var u=a.getAttribute("data-copy"),h=a.href,done=false;function go(){if(!done){done=true;location.href=h}}
try{if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(u).then(go,go);setTimeout(go,600);return false}
var t=document.createElement("textarea");t.value=u;t.setAttribute("readonly","");t.style.position="fixed";t.style.opacity="0";document.body.appendChild(t);t.select();document.execCommand("copy");document.body.removeChild(t)}catch(e){}
return true}`;

function page(opts: { title: string; desc: string; body: string; noindex?: boolean; origin: string; path: string; image?: string; alt?: string }) {
  const img = opts.image ?? `${opts.origin}${OG_INVITE_PATH}`, alt = opts.alt ?? "Lattag で友だちに なろう";
  return `<!doctype html><html lang="ja"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>${esc(opts.title)}</title><meta name="description" content="${esc(opts.desc)}"><meta name="robots" content="noindex,nofollow"><meta name="referrer" content="no-referrer">
<meta property="og:title" content="${esc(opts.title)}"><meta property="og:description" content="${esc(opts.desc)}"><meta property="og:type" content="website"><meta property="og:site_name" content="Lattag"><meta property="og:url" content="${esc(opts.origin + opts.path)}">
<meta property="og:image" content="${esc(img)}"><meta property="og:image:type" content="image/jpeg"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta property="og:image:alt" content="${esc(alt)}">
<meta name="twitter:card" content="summary_large_image"><meta name="twitter:image" content="${esc(img)}"><meta name="theme-color" content="#000000">
<script>${LINE_JS}</script>
<style>:root{color-scheme:dark}*{box-sizing:border-box}body{margin:0;background:#000;color:#f5f5f7;font:16px/1.6 -apple-system,BlinkMacSystemFont,"Hiragino Sans",sans-serif;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px}
main{width:100%;max-width:380px;text-align:center}.logo{font-weight:900;font-size:30px;letter-spacing:-.5px;margin-bottom:28px}.card{background:#0e0e10;border:1px solid rgba(255,255,255,.08);border-radius:24px;padding:28px 20px}
.av{width:88px;height:88px;border-radius:50%;background:#26262a;margin:0 auto 14px;object-fit:cover;display:flex;align-items:center;justify-content:center;font-size:34px;font-weight:800}
h1{font-size:20px;margin:0 0 4px}.sub{color:#a3a3ab;font-size:14px;margin:0 0 14px}.how{font-size:15px;margin:0 0 18px;color:#f5f5f7}
.btn{display:block;width:100%;border-radius:18px;padding:16px;font-weight:800;font-size:16px;text-decoration:none;margin-top:10px}.p{background:#c8f25a;color:#14180a}.g{background:#151517;color:#f5f5f7}.d{background:#151517;color:#66666e}
small{display:block;color:#66666e;margin-top:16px;font-size:12px}</style></head><body><main><div class="logo">Lattag</div>${opts.body}</main></body></html>`;
}

// 招待ページ(アプリが 入っていれば Universal Links で アプリが ひらく。入って いなければ この ページ)
// F-D-04:アプリが ない 人の ための ページなので、いちばん 目立つ ボタン(ライム)は「App Storeで入手」。「アプリで開く」(lattag://)は 2番目。
//  APP_STORE_URL は 設定値の まま(空の 間は 押せない「準備中」を 同じ 場所に 出す)。
// F-D-09:story(ストーリーに 貼る・申請制)は v170 の 文「申請すると、〇〇に届きます。〇〇が承認したら友だちです」。タグは 出さない(友だち前に 見せない)。
// F-D-13:使えない リンクは「このリンクは使えません」と @ID で さがす 道(アプリの 招待の シートの［@IDでさがす］へ)。
export function storeButtons(storeUrl: string | undefined, copyUrl: string | null): string {
  if (!storeUrl) return `<span class="btn d">${esc(copy("invite.page.getSoon"))}</span>`;
  const data = copyUrl ? ` data-copy="${esc(copyUrl)}" onclick="return lattagCopyThenGo(this)"` : "";
  return `<a class="btn p" href="${esc(storeUrl)}"${data}>${esc(copy("invite.page.get"))}</a>${copyUrl ? `<script>${COPY_THEN_GO_JS}</script>` : ""}`;
}
const lines = (s: string) => s.split("\n").map(esc).join("<br>");

inviteWeb.get("/i/:code", async (c) => {
  const ip = c.req.header("cf-connecting-ip") ?? "unknown";
  const h = { "content-type": "text/html; charset=utf-8", "x-robots-tag": "noindex, nofollow", "cache-control": "no-store" };
  if (!(await hit(c.env, "invitePage", ip, c.get("now")))) return c.body("しばらくしてから、もう一度", 429, h);
  const code = c.req.param("code");
  const p = await invitePayload(c);
  const origin = c.env.INVITE_ORIGIN, path = `/i/${code}`;
  if (!p) {
    // アプリが あれば 招待の シート(このリンクは使えません ・［@IDでさがす］)へ。形が ちがう コードは アプリに わたさない
    const inApp = CODE_RE.test(code) ? `<a class="btn g" href="lattag://i/${esc(code)}">${esc(copy("invite.page.searchInApp"))}</a>` : "";
    const body = `<div class="card"><h1>${esc(copy("invite.link.unusable"))}</h1><p class="sub">${esc(copy("invite.page.unusable.sub"))}</p>${inApp}${storeButtons(c.env.APP_STORE_URL, null)}</div>`;
    return c.html(page({ title: "Lattagの招待", desc: copy("invite.link.unusable"), origin, path, body }), 404, h);
  }
  // F-Z-13:「App Storeで入手」を 押した 時に この ページの リンクを コピーして おく(入れた あと、アプリの 貼りつけ 1回で 招待が ひらく)
  const store = storeButtons(c.env.APP_STORE_URL, `${origin}${path}`);
  const hint = c.env.APP_STORE_URL ? `<small>${esc(copy("invite.page.storeHint"))}</small>` : "";
  const av = p.avatarUrl ? `<img class="av" src="${esc(p.avatarUrl)}" alt="">` : `<div class="av">${esc(Array.from(p.name)[0] ?? "L")}</div>`;
  const how = p.kind === "story" ? copy("invite.link.how.story", { name: p.name }) : copy("invite.page.direct", { name: p.name });
  const body = `<div class="card">${av}<h1>${esc(p.name)}</h1><p class="sub">@${esc(p.handle)}</p><p class="how">${lines(how)}</p>
${store}<a class="btn g" href="lattag://i/${esc(code)}">${esc(copy("invite.page.open"))}</a>${hint}<small>${esc(copy("invite.page.about"))}</small></div>`;
  const hasCard = !!(await c.env.MEDIA.head(cardKey(code)));
  return c.html(page({ title: `${p.name}から Lattag の招待`, desc: "撮った写真は、あしたの9:00 にいっしょにひらく。", origin, path, body,
    ...(hasCard ? { image: `${origin}/og/i/${code}.jpg`, alt: `${p.name}との写真が ひらきました` } : {}) }), 200, h);
});

// F-F-11:Trip の 招待ページ(/t/<KEY>)。AASA に /t/* は まだ ない ので いつも この ページに 着き、「アプリで開く」(lattag://t/<KEY>)で アプリへ(KEY は ログイン後に アプリが /v1/trip-invites/resolve で 引く)。
// KEY の 有無・Trip の 名前は ここで 引かない(ログインなしで 合言葉を ためせる 道に しない)。形が ちがう KEY だけ 404
inviteWeb.get("/t/:key", async (c) => {
  const ip = c.req.header("cf-connecting-ip") ?? "unknown";
  const h = { "content-type": "text/html; charset=utf-8", "x-robots-tag": "noindex, nofollow", "cache-control": "no-store" };
  if (!(await hit(c.env, "invitePage", ip, c.get("now")))) return c.body("しばらくしてから、もう一度", 429, h);
  const key = String(c.req.param("key")).replace(/^#/, "").toLowerCase();
  const origin = c.env.INVITE_ORIGIN, path = `/t/${encodeURIComponent(key)}`;
  if (!validTripKey(key)) return c.html(page({ title: "LattagのTripの招待", desc: "このリンクは使えません", origin, path, body: `<div class="card"><h1>このリンクは使えません</h1><p class="sub">もう一度送ってもらってください</p></div>` }), 404, h);
  const store = c.env.APP_STORE_URL ? `<a class="btn g" href="${esc(c.env.APP_STORE_URL)}">App Storeで入手</a>` : `<span class="btn d">App Storeで入手(準備中)</span>`;
  const body = `<div class="card"><h1>Tripの招待</h1><p class="sub">#${esc(key)}</p>
<a class="btn p" href="lattag://t/${esc(key)}">アプリで開く</a>${store}<small>Lattagは、撮った次の日の9:00にひらく写真のSNSです</small></div>`;
  return c.html(page({ title: "LattagのTripの招待", desc: "Tripの写真、みんなで撮ろう", origin, path, body, alt: "LattagのTripの招待" }), 200, h);
});
