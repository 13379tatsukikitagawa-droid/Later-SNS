import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, JPEG } from "./harness.ts";

test("撮る → full と blur を 送る → mine に 届いた しるしが 出る(feed の 自分は あしたから)", async () => {
  const h = makeEnv(); await signup(h, "A");
  const now = new Date("2026-12-04T10:00:00+09:00");
  const r = await call(h, "POST", "/v1/shots", { uid: "A", json: { client_shot_id: "ls-1733274000000", tags: ["雨"], place_label: "目黒区" }, now });
  assert.equal(r.status, 201); const { shot_id } = await J(r);
  let mine = (await J(await call(h, "GET", "/v1/shots/mine", { uid: "A", now }))).shots;
  assert.equal(mine.length, 1); assert.equal(mine[0].hasFull, false); assert.equal(mine[0].hasBlur, false);
  assert.equal((await call(h, "PUT", `/v1/shots/${shot_id}/full`, { uid: "A", raw: JPEG, now })).status, 200);
  assert.equal((await call(h, "PUT", `/v1/shots/${shot_id}/blur`, { uid: "A", raw: JPEG, now })).status, 200);
  mine = (await J(await call(h, "GET", "/v1/shots/mine", { uid: "A", now }))).shots;
  assert.equal(mine[0].hasFull, true); assert.equal(mine[0].hasBlur, true); assert.equal(mine[0].state, "sealed"); assert.equal(mine[0].url, null);   // ひらくまで 見せない
  // 二重送信(同じ client_shot_id)は 同じ shot
  assert.equal((await J(await call(h, "POST", "/v1/shots", { uid: "A", json: { client_shot_id: "ls-1733274000000" }, now }))).shot_id, shot_id);
  // feed の「自分」は きのうの 分。あしたの 9:30 には 出る
  const next = new Date("2026-12-05T09:30:00+09:00");
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: next }));
  assert.equal(f.me.length, 1);
});
