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

// KEY の 作りなおし(POST /v1/trip-invites/:tripId/rotate)
const rot = (h: any, uid: string, trip: string, code: string, extra: any = {}) => call(h, "POST", `/v1/trip-invites/${trip}/rotate`, { uid, json: { code, shareURL: URL1, groupName: "沖縄", memberCount: 3, ...extra } });

test("rotate:新しい KEY に なり、前の KEY は すぐ 404(/t/<KEY> の リンクも 同じ KEY なので 止まる)", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  assert.equal((await put(h, "A", T1, "peach-meadow-river-3827")).status, 200);
  const r = await rot(h, "A", T1, "stone-maple-ocean-2222");
  assert.equal(r.status, 200); assert.equal((await J(r)).code, "stone-maple-ocean-2222");
  assert.equal((await res(h, "B", "peach-meadow-river-3827")).status, 404);
  assert.equal((await res(h, "B", "stone-maple-ocean-2222")).status, 200);
  const n = h.db.prepare("SELECT COUNT(*) n FROM trip_invites WHERE trip_id = ?").get(T1) as any;
  assert.equal(Number(n.n), 1);                                         // 1つの Trip に 生きて いる KEY は 1つ
});

test("rotate:持ち主 以外は 403・ログインなしは 401・同じ KEY は 409 same_code(期限の 更新で 前の KEY を のこさない)", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  await put(h, "A", T1, "peach-meadow-river-3827");
  assert.equal((await rot(h, "B", T1, "stone-maple-ocean-2222")).status, 403);
  assert.equal((await call(h, "POST", `/v1/trip-invites/${T1}/rotate`, { json: { code: "stone-maple-ocean-2222", shareURL: URL1 } })).status, 401);
  const same = await rot(h, "A", T1, "#Peach Meadow River 3827");
  assert.equal(same.status, 409); assert.equal((await J(same)).error, "same_code");
  assert.equal((await res(h, "B", "peach-meadow-river-3827")).status, 200);   // 失敗した 時は 前の KEY の まま
});

test("rotate:ほかの Trip の KEY と かさなると 409 code_taken で 前の KEY は のこる・形が ちがうと 400", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  await put(h, "A", T1, "peach-meadow-river-3827"); await put(h, "B", T2, "stone-maple-ocean-2222");
  const r = await rot(h, "A", T1, "stone-maple-ocean-2222");
  assert.equal(r.status, 409); assert.equal((await J(r)).error, "code_taken");
  assert.equal((await res(h, "B", "peach-meadow-river-3827")).status, 200);
  assert.equal((await rot(h, "A", T1, "x")).status, 400);
  assert.equal((await call(h, "POST", `/v1/trip-invites/not-a-trip/rotate`, { uid: "A", json: { code: "stone-maple-ocean-2223", shareURL: URL1 } })).status, 400);
});

test("rotate:回数の 制限(tripManage)を こえると 429", async () => {
  const h = makeEnv(); await signup(h, "A");
  await put(h, "A", T1, "peach-meadow-river-3827");
  let last = 0;
  for (let i = 0; i < 61; i++) last = (await rot(h, "A", T1, `stone-maple-ocean-${String(2222 + i).replace(/[01]/g, "2")}`)).status;
  assert.equal(last, 429);
});

test("rotate:とちゅうで 失敗したら 全部 もどす(前の KEY が 消えて 新しいのも ない には ならない)", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  await put(h, "A", T1, "peach-meadow-river-3827");
  h.db.exec("CREATE TRIGGER fail_ins BEFORE INSERT ON trip_invites BEGIN SELECT RAISE(ABORT, 'boom'); END;");
  assert.equal((await rot(h, "A", T1, "stone-maple-ocean-2222")).status, 500);
  h.db.exec("DROP TRIGGER fail_ins");
  assert.equal((await res(h, "B", "peach-meadow-river-3827")).status, 200);
});
