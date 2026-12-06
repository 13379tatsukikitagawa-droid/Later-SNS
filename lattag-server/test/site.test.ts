import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { isReservedPath, shouldServeSite } from "../src/site.ts";
import worker from "../src/index.ts";
import { makeEnv } from "./harness.ts";

const SITE = "https://lattag.app";
const envWith = (assets = true) => ({ INVITE_ORIGIN: SITE, ASSETS: assets ? ({ fetch: async () => new Response("LP") } as any) : undefined });
const req = (path: string, o: { host?: string; method?: string } = {}) => new Request(`https://${o.host ?? "lattag.app"}${path}`, { method: o.method ?? "GET" });

test("lattag.app の トップ・privacy・terms・faq・assets は LP に 回す", () => {
  for (const p of ["/", "/privacy", "/terms", "/faq", "/privacy.html", "/assets/site.css", "/assets/video/hero.mp4", "/whatever", "/404.html"]) assert.equal(shouldServeSite(req(p), envWith()), true, p);
});

test("予約パス(招待・AASA・API・写真・運営)は LP に 回さない(大文字小文字を まぜても)", () => {
  for (const p of ["/i/abc", "/i", "/I/abc", "/t/abc", "/v1/me", "/V1/me", "/v2/x", "/m/key", "/og/invite.jpg", "/admin", "/admin/reports", "/health", "/.well-known/apple-app-site-association", "/.well-known/x", "/apple-app-site-association"])
    assert.equal(shouldServeSite(req(p), envWith()), false, p);
  assert.equal(isReservedPath("/privacy"), false);
  assert.equal(isReservedPath("/invite"), false);                       // /i/ だけ(/invite は LP の 404)
});

test("api.lattag.app・workers.dev・POST・静的ファイルを 持たない 環境(dev)は LP に 回さない", () => {
  assert.equal(shouldServeSite(req("/", { host: "api.lattag.app" }), envWith()), false);
  assert.equal(shouldServeSite(req("/", { host: "lattag-api.aihack-tatsuki.workers.dev" }), envWith()), false);
  assert.equal(shouldServeSite(req("/", { method: "POST" }), envWith()), false);
  assert.equal(shouldServeSite(req("/", { method: "HEAD" }), envWith()), true);
  assert.equal(shouldServeSite(req("/"), envWith(false)), false);
});

test("worker 全体:lattag.app の / は LP・/i/ と AASA と /health と api. は Worker が 返す", async () => {
  const h = makeEnv("production");
  const env: any = { ...h.env, INVITE_ORIGIN: SITE, ASSETS: { fetch: async () => new Response("LP-PAGE") } };
  const ctx: any = { waitUntil() {} };
  const get = (path: string, host = "lattag.app") => (worker as any).fetch(new Request(`https://${host}${path}`), env, ctx) as Promise<Response>;
  assert.equal(await (await get("/")).text(), "LP-PAGE");
  assert.equal(await (await get("/privacy")).text(), "LP-PAGE");
  const inv = await get("/i/zzzzzzzzzzzz");
  assert.equal(inv.status, 404); assert.match(await inv.text(), /このリンクは使えません/);           // ないコード = 404 の 招待ページ(F-D-13)
  const aasa = await get("/.well-known/apple-app-site-association");
  assert.equal(aasa.status, 200); assert.match(await aasa.text(), /G79GN2S2U5\.com\.tatsukikitagawa\.laternew2/);
  assert.equal(await (await get("/health")).text(), "ok");
  assert.equal(await (await get("/health", "api.lattag.app")).text(), "ok");
  assert.notEqual(await (await get("/", "api.lattag.app")).text(), "LP-PAGE");                       // api. の トップは LP に ならない
  assert.equal((await get("/v1/me")).status, 401);
});

test("site/ に LP が そろって いて、予約パスの 名前の ものが ない", () => {
  const dir = join(dirname(fileURLToPath(import.meta.url)), "..", "site");
  for (const f of ["index.html", "privacy.html", "terms.html", "faq.html", "404.html", "assets/site.css", "assets/home.css"]) assert.ok(existsSync(join(dir, f)), f);
  const top = readdirSync(dir);
  for (const bad of ["i", "t", "v1", "v2", "m", "og", "admin", ".well-known", "health", "apple-app-site-association"]) assert.ok(!top.includes(bad), `site/${bad}`);
});
