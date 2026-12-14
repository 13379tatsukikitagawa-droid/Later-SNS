import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, shoot, jst } from "./harness.ts";
import { runCron } from "../src/cron.ts";

const D1 = "2026-12-04", D2 = "2026-12-05";

test("F-E-06:1年のこす → GET /v1/me の kept に 出る・7日を すぎても 消えない・DELETE で 取り消せる", async () => {
  const h = makeEnv(); await signup(h, "a");
  const s = await shoot(h, "a", 1, jst(D1, "10:00"));
  // ひらく まえ(sealed)は のこせない
  assert.equal((await call(h, "POST", `/v1/shots/${s.id}/keep`, { uid: "a", now: jst(D1, "11:00"), json: {} })).status, 404);
  await shoot(h, "a", 9, jst(D2, "10:00"));                      // きょう 1枚 撮ると きのうの 1枚が ひらく
  const o = await J(await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst(D2, "10:01") }));
  assert.ok(o.opened);
  assert.equal((await call(h, "POST", `/v1/shots/${s.id}/keep`, { uid: "a", now: jst(D2, "10:05"), json: {} })).status, 200);
  let me = await J(await call(h, "GET", "/v1/me", { uid: "a", now: jst(D2, "10:06") }));
  assert.equal(me.kept.length, 1); assert.equal(me.kept[0].id, s.id); assert.ok(me.kept[0].url); assert.ok(me.kept[0].takenAt);
  // 7日を すぎても(cron)のこした 1枚は 消えない
  const later = new Date(jst(D2, "10:00").getTime() + 10 * 86_400_000);
  await runCron(h.env, later);
  me = await J(await call(h, "GET", "/v1/me", { uid: "a", now: later }));
  assert.equal(me.kept.length, 1);
  // 取り消す → kept から 消え、次の cron で 写真も 消える
  assert.equal((await call(h, "DELETE", `/v1/shots/${s.id}/keep`, { uid: "a", now: later })).status, 204);
  me = await J(await call(h, "GET", "/v1/me", { uid: "a", now: later }));
  assert.equal(me.kept.length, 0);
});

test("F-E-06:ほかの 人の 写真は のこせない", async () => {
  const h = makeEnv(); await signup(h, "a"); await signup(h, "b");
  const s = await shoot(h, "a", 1, jst(D1, "10:00"));
  await shoot(h, "a", 9, jst(D2, "10:00"));
  await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst(D2, "10:01") });
  assert.equal((await call(h, "POST", `/v1/shots/${s.id}/keep`, { uid: "b", now: jst(D2, "10:05"), json: {} })).status, 404);
});
