// 段階8:招待の 道を つなぐ(F-D-04 ・ F-D-09 ・ F-D-13 ・ F-A-02 の サーバー側)
import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup } from "./harness.ts";
import { copy } from "../src/copy.ts";

const mk = async (h: any, uid: string, json: any = {}) => J(await call(h, "POST", "/v1/invites", { uid, json }));
const page = async (h: any, code: string) => { const r = await call(h, "GET", `/i/${code}`); return { status: r.status, html: await r.text() }; };
/** いちばん 目立つ ボタン(ライム = class "btn p")の 行き先と 字 */
const primary = (html: string) => /<(?:a|span) class="btn p"(?: href="([^"]*)")?[^>]*>([^<]*)</.exec(html);

test("F-D-04:主ボタン(ライム)は「App Storeで入手」・「アプリで開く」は 2番目・入れたら もう一度 押す 1行", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "あい");
  const { code } = await mk(h, "A");
  h.env.APP_STORE_URL = "https://apps.apple.com/app/id1";
  const { status, html } = await page(h, code);
  assert.equal(status, 200);
  const p = primary(html);
  assert.ok(p, "ライムの ボタンが ある");
  assert.equal(p![1], "https://apps.apple.com/app/id1");
  assert.equal(p![2], copy("invite.page.get"));
  assert.equal((html.match(/class="btn p"/g) ?? []).length, 1);                                    // ライムは 1つ
  const open = html.indexOf(`href="lattag://i/${code}"`);
  assert.ok(open > html.indexOf('class="btn p"'), "アプリで開く は 入手の あと");
  assert.ok(html.includes(`class="btn g" href="lattag://i/${code}">${copy("invite.page.open")}`));
  assert.ok(html.includes(copy("invite.page.storeHint")));
  assert.ok(!html.includes('class="btn p" href="lattag://'));                                     // lattag:// を 主ボタンに しない(アプリが ないと エラー)
});

test("F-D-04:APP_STORE_URL が ない 間は 押せない「準備中」(本番の 値は 入れない)・lattag:// を ライムに しない", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "あい");
  const { code } = await mk(h, "A");
  const { html } = await page(h, code);
  assert.equal(primary(html), null);
  assert.ok(html.includes(`<span class="btn d">${copy("invite.page.getSoon")}</span>`));
  assert.ok(!html.includes(copy("invite.page.storeHint")));                                        // 入手 できない 時は「入れたら」と 言わない
  assert.ok(html.includes(`lattag://i/${code}`));
});

test("F-D-09:story の ページは 申請の 文・direct の ページは すぐ友だちの 文・どちらも タグを 出さない", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "あい");
  h.db.prepare("UPDATE users SET tags_json = ? WHERE uid = ?").run(JSON.stringify([{ t: "ひみつ" }, { t: "カフェ" }]), "A");
  const d = await mk(h, "A"), s = await mk(h, "A", { kind: "story" });
  assert.notEqual(d.code, s.code);
  const sh = (await page(h, s.code)).html, dh = (await page(h, d.code)).html;
  assert.ok(sh.includes("申請すると、あいに届きます。<br>あいが承認したら友だちです"));
  assert.ok(!sh.includes(copy("invite.page.direct", { name: "あい" })) && !sh.includes("すぐ友だち"));
  assert.ok(dh.includes(copy("invite.page.direct", { name: "あい" })));
  assert.ok(!dh.includes("申請すると"));
  for (const html of [sh, dh]) { assert.ok(!html.includes("ひみつ") && !html.includes("カフェ") && !html.includes('class="tag"')); assert.ok(html.includes("@a_user")); }
});

test("direct と 申請(story)の リンクは べつ:direct は 受けると 友だち・story は 申請", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B"); await signup(h, "C");
  const d = await mk(h, "A"), s = await mk(h, "A", { kind: "story" });
  assert.equal(d.kind, "direct"); assert.equal(s.kind, "story");
  assert.equal((await J(await call(h, "GET", `/v1/invites/${d.code}`))).kind, "direct");
  assert.equal((await J(await call(h, "GET", `/v1/invites/${s.code}`))).kind, "story");
  assert.equal((await J(await call(h, "POST", `/v1/invites/${d.code}/accept`, { uid: "B" }))).status, "friends");
  assert.equal((await J(await call(h, "POST", `/v1/invites/${s.code}/accept`, { uid: "C" }))).status, "requested");
});

test("F-D-13:使えない リンクは「このリンクは使えません」と @ID で さがす 道(アプリの シートへ)・期限の 文は 出さない", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "あい");
  const { code } = await mk(h, "A");
  await call(h, "POST", "/v1/invites", { uid: "A", json: { regenerate: true } });                   // 作りなおして 止める
  const { status, html } = await page(h, code);
  assert.equal(status, 404);
  assert.ok(html.includes(`<h1>${copy("invite.link.unusable")}</h1>`));
  assert.ok(html.includes(copy("invite.page.unusable.sub")) && html.includes("@ID"));
  assert.ok(html.includes(`href="lattag://i/${code}">${copy("invite.page.searchInApp")}`));
  assert.ok(!html.includes("期限"));
  const bad = await page(h, "zzz");                                                                 // 形が ちがう コードは アプリに わたさない
  assert.equal(bad.status, 404); assert.ok(!bad.html.includes("lattag://i/"));
  h.env.APP_STORE_URL = "https://apps.apple.com/app/id1";
  assert.ok((await page(h, code)).html.includes('href="https://apps.apple.com/app/id1"'));          // アプリが ない 人も 入手できる
});
