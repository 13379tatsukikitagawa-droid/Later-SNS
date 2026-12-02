import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, jst } from "./harness.ts";

const T1 = "11111111-1111-4111-8111-111111111111", T2 = "22222222-2222-4222-8222-222222222222";
const URL1 = "https://www.icloud.com/share/0abcDEF#Trip";
const put = (h: any, uid: string, trip: string, code: string, extra: any = {}) => call(h, "PUT", `/v1/trip-invites/${trip}`, { uid, json: { code, shareURL: URL1, groupName: "沖縄", memberCount: 3, ...extra } });
const res = (h: any, uid: string, code: string) => call(h, "POST", "/v1/trip-invites/resolve", { uid, json: { code } });

test("ログインなしは 401・登録した 人以外は 引けても リンクだけ(合言葉が 合った 時だけ)", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  assert.equal((await call(h, "POST", "/v1/trip-invites/resolve", { json: { code: "x" } })).status, 401);
  assert.equal((await put(h, "A", T1, "peach-meadow-river-3827")).status, 200);
  const r = await res(h, "B", "peach-meadow-river-3827");
  assert.equal(r.status, 200); assert.equal((await J(r)).shareURL, URL1);
  assert.equal((await res(h, "B", "peach-meadow-river-3828")).status, 404);
});

test("入力のゆれ(大文字・空白・#)をそろえる/ 前の形も使える", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  await put(h, "A", T1, "peach-meadow-river-3827"); await put(h, "A", T2, "hikari-2741");
  assert.equal((await res(h, "B", "  #Peach Meadow River 3827 ")).status, 200);
  assert.equal((await res(h, "B", "hikari-2741")).status, 200);
});

test("まちがいを 10回 すると 429(正しい 合言葉も しばらく 引けない)・あしたには もどる", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  await put(h, "A", T1, "peach-meadow-river-3827");
  for (let i = 0; i < 10; i++) assert.equal((await res(h, "B", `wrong-word-here-${2222 + i}`)).status, 404);
  assert.equal((await res(h, "B", "peach-meadow-river-3827")).status, 429);
  assert.equal((await call(h, "POST", "/v1/trip-invites/resolve", { uid: "B", json: { code: "peach-meadow-river-3827" }, now: new Date(Date.now() + 2 * 3600_000) })).status, 200);
});

test("正しい 合言葉は 回数に 数えない", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  await put(h, "A", T1, "peach-meadow-river-3827");
  for (let i = 0; i < 30; i++) assert.equal((await res(h, "B", "peach-meadow-river-3827")).status, 200);
});

test("作りなおすと 前の 合言葉は 使えない・持ち主以外は 作れない・止められる", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  await put(h, "A", T1, "peach-meadow-river-3827");
  assert.equal((await put(h, "B", T1, "stone-maple-ocean-2222")).status, 403);
  assert.equal((await put(h, "A", T1, "stone-maple-ocean-2222")).status, 200);
  assert.equal((await res(h, "B", "peach-meadow-river-3827")).status, 404);
  assert.equal((await res(h, "B", "stone-maple-ocean-2222")).status, 200);
  assert.equal((await call(h, "DELETE", `/v1/trip-invites/${T1}`, { uid: "B" })).status, 200);       // 持ち主でないので 消えない
  assert.equal((await res(h, "B", "stone-maple-ocean-2222")).status, 200);
  assert.equal((await call(h, "DELETE", `/v1/trip-invites/${T1}`, { uid: "A" })).status, 200);
  assert.equal((await res(h, "B", "stone-maple-ocean-2222")).status, 404);
});

test("ほかの Trip の 合言葉は とれない・期限が 切れたら 404・icloud 以外の URL は 400", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  await put(h, "A", T1, "peach-meadow-river-3827");
  assert.equal((await put(h, "B", T2, "peach-meadow-river-3827")).status, 409);
  assert.equal((await put(h, "A", T2, "stone-maple-ocean-2222", { shareURL: "https://evil.example/x" })).status, 400);
  assert.equal((await call(h, "POST", "/v1/trip-invites/resolve", { uid: "B", json: { code: "peach-meadow-river-3827" }, now: new Date(Date.now() + 130 * 86400_000) })).status, 404);
  void jst;
});
