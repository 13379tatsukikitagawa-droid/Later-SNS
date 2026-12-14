import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup } from "./harness.ts";
import { runCron } from "../src/cron.ts";
import { jpegSize, cardKey } from "../src/invite_card.ts";

/** 幅×高さを SOF0 に 持つ 最小の JPEG(中身は ダミー。サーバーは ヘッダーしか 見ない) */
function jpeg(w: number, h: number, pad = 0): Uint8Array {
  const sof = [0xff, 0xc0, 0x00, 0x11, 0x08, h >> 8, h & 255, w >> 8, w & 255, 0x03, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1];
  const app0 = [0xff, 0xe0, 0x00, 0x04, 0x00, 0x00];
  const out = new Uint8Array(2 + app0.length + sof.length + pad + 2);
  out.set([0xff, 0xd8, ...app0, ...sof], 0); out[out.length - 2] = 0xff; out[out.length - 1] = 0xd9;
  return out;
}
const CARD = jpeg(1200, 630, 3000);
const put = (h: any, uid: string | undefined, code: string, raw: Uint8Array, type = "image/jpeg") => call(h, "PUT", `/v1/invites/${code}/card`, { uid, raw, type });
async function setup() {
  const h = makeEnv(); await signup(h, "A", "a_user", "あかり"); await signup(h, "B");
  const code = (await J(await call(h, "POST", "/v1/invites", { uid: "A", json: {} }))).code as string;
  return { h, code };
}

test("jpegSize:幅と高さを 読む・JPEG でなければ null", () => {
  assert.deepEqual(jpegSize(jpeg(1200, 630)), { w: 1200, h: 630 });
  assert.equal(jpegSize(new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0, 0, 0, 0])), null);
  assert.equal(jpegSize(new Uint8Array([0xff, 0xd8, 0xff, 0xd9])), null);
});

test("カード:本人だけ・JPEG・1200×630・400KB 以下。ほかは 400/404/401", async () => {
  const { h, code } = await setup();
  assert.equal((await put(h, "A", code, CARD)).status, 200);
  assert.ok(h.store.has(cardKey(code)));
  assert.equal((await put(h, "B", code, CARD)).status, 404);                                  // 他人の 招待
  assert.equal((await put(h, undefined, code, CARD)).status, 401);
  assert.equal((await put(h, "A", "zzzzzzzzzzzz", CARD)).status, 404);
  assert.equal((await put(h, "A", code, CARD, "image/png")).status, 400);                     // JPEG だけ
  assert.equal((await put(h, "A", code, new Uint8Array([0x89, 0x50, 0x4e, 0x47, 1, 2, 3, 4, 5]))).status, 400);   // 中身が JPEG でない
  assert.equal((await put(h, "A", code, jpeg(1200, 631))).status, 400);                       // 大きさが ちがう
  assert.equal((await put(h, "A", code, jpeg(600, 315))).status, 400);
  assert.equal((await put(h, "A", code, jpeg(1200, 630, 400 * 1024))).status, 400);           // 400KB を こえる
  assert.equal((await put(h, "A", code, jpeg(1200, 630, 400 * 1024 - 100))).status, 200);     // ちょうど 内
});

test("カードが あれば /i/<コード> の og:image は そのカード・og:title/description は 仕様どおり。なければ 固定の絵", async () => {
  const { h, code } = await setup();
  let t = await (await call(h, "GET", `/i/${code}`)).text();
  assert.match(t, /og:image" content="https:\/\/lattag\.test\/og\/invite\.jpg"/);               // カードなし
  assert.match(t, /og:title" content="あかりからLattagの招待"/);
  assert.match(t, /og:description" content="First Take. その日の最初の1枚は、見ずに撮る。明日の9:00、みんなと一緒に開く。"/);
  await put(h, "A", code, CARD);
  t = await (await call(h, "GET", `/i/${code}`)).text();
  assert.match(t, new RegExp(`og:image" content="https://lattag\\.test/og/i/${code}\\.jpg"`));
  assert.match(t, new RegExp(`twitter:image" content="https://lattag\\.test/og/i/${code}\\.jpg"`));
  assert.match(t, /og:image:width" content="1200"/); assert.match(t, /og:image:height" content="630"/); assert.match(t, /summary_large_image/);
  const img = await call(h, "GET", `/og/i/${code}.jpg`);                                       // ログインなしで 見られる
  assert.equal(img.status, 200); assert.equal(img.headers.get("content-type"), "image/jpeg");
  assert.deepEqual(new Uint8Array(await img.arrayBuffer()), CARD);
  assert.equal((await call(h, "GET", "/og/i/zzzzzzzzzzzz.jpg")).status, 404);
  assert.equal((await call(h, "GET", "/og/i/bad.jpg")).status, 404);
});

test("LINE の 中で ひらいた 時は ページの JavaScript が ?openExternalBrowser=1 を つけて ひらきなおす(302 は しない)", async () => {
  const { h, code } = await setup();
  const r = await call(h, "GET", `/i/${code}`, { headers: { "user-agent": "Mozilla/5.0 (iPhone) AppleWebKit Line/14.1.0" } });
  assert.equal(r.status, 200);                                                                // サーバーは そのまま ページを 返す
  const t = await r.text();
  assert.match(t, /<script>\(function\(\)\{try\{var l=location;if\(\/ Line\\\/\/\.test\(navigator\.userAgent\)&&!\/\[\?&\]openExternalBrowser=\/\.test\(l\.search\)\)\{l\.replace\(/);
  assert.match(t, /openExternalBrowser=1/);
  // 実際に スクリプトを 動かして 確かめる
  const js = /<script>(.*?)<\/script>/s.exec(t)![1];
  const run = (ua: string, search: string) => { let to = ""; const loc = { search, pathname: `/i/${code}`, hash: "", replace: (u: string) => { to = u; } };
    new Function("location", "navigator", js)(loc, { userAgent: ua }); return to; };
  assert.equal(run("Mozilla/5.0 Line/14.1.0", ""), `/i/${code}?openExternalBrowser=1`);
  assert.equal(run("Mozilla/5.0 Line/14.1.0", "?a=1"), `/i/${code}?a=1&openExternalBrowser=1`);
  assert.equal(run("Mozilla/5.0 Line/14.1.0", "?openExternalBrowser=1"), "");                  // すでに 付いていたら 何もしない
  assert.equal(run("Mozilla/5.0 (iPhone) Safari/605.1", ""), "");                             // LINE 以外は 何もしない
});

test("止める・作りなおす・期限切れ・退会・管理画面で カードが 消える(消えたら 固定の絵)", async () => {
  const { h, code } = await setup();
  await put(h, "A", code, CARD);
  // 管理画面
  assert.equal((await call(h, "DELETE", `/admin/invites/${code}/card`)).status, 403);
  assert.ok(h.store.has(cardKey(code)));
  assert.equal((await call(h, "DELETE", `/admin/invites/${code}/card`, { headers: { "x-admin-token": "adm" } })).status, 200);
  assert.ok(!h.store.has(cardKey(code)));
  assert.match(await (await call(h, "GET", `/i/${code}`)).text(), /og:image" content="https:\/\/lattag\.test\/og\/invite\.jpg"/);
  // 止める
  await put(h, "A", code, CARD); await call(h, "DELETE", `/v1/invites/${code}`, { uid: "A" });
  assert.ok(!h.store.has(cardKey(code)));
  // 作りなおす
  const c2 = (await J(await call(h, "POST", "/v1/invites", { uid: "A", json: {} }))).code; await put(h, "A", c2, CARD);
  const c3 = (await J(await call(h, "POST", "/v1/invites", { uid: "A", json: { regenerate: true } }))).code;
  assert.ok(!h.store.has(cardKey(c2))); assert.notEqual(c2, c3);
  assert.equal((await put(h, "A", c2, CARD)).status, 404);                                    // 止めた リンクには 上げられない
  // 期限切れ(7日)
  await put(h, "A", c3, CARD); assert.ok(h.store.has(cardKey(c3)));
  await runCron(h.env, new Date(Date.now() + 8 * 86_400_000));
  assert.ok(!h.store.has(cardKey(c3)));
  // 退会
  const c4 = (await J(await call(h, "POST", "/v1/invites", { uid: "B", json: {} }))).code; await put(h, "B", c4, CARD);
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "B" })).status, 204);
  assert.ok(!h.store.has(cardKey(c4)));
});
