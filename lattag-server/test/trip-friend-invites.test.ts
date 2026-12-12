import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, befriend } from "./harness.ts";
import { flushNightQueue, setNightHold } from "../src/push.ts";
import { jst } from "./harness.ts";

// 段階80:Trip を つくる 時に えらんだ 友だち へ の 招待(お知らせの Trip の 行 + 通知)
const T1 = "11111111-1111-4111-8111-111111111111", T2 = "22222222-2222-4222-8222-222222222222";
const URL1 = "https://www.icloud.com/share/0abcDEF#Trip";
const put = (h: any, uid: string, trip: string, code: string) => call(h, "PUT", `/v1/trip-invites/${trip}`, { uid, json: { code, shareURL: URL1, groupName: "大阪", memberCount: 1 } });
const send = (h: any, uid: string, trip: string, to: string[]) => call(h, "POST", `/v1/trip-invites/${trip}/friends`, { uid, json: { to } });
const inbox = async (h: any, uid: string) => (await J(await call(h, "GET", "/v1/trip-invites/inbox", { uid }))).invites as any[];

async function setup() {
  const h = makeEnv();
  for (const u of ["A", "B", "C", "D"]) await signup(h, u);
  befriend(h, "A", "B"); befriend(h, "A", "C");
  return h;
}

test("持ち主が 友だちに 送る → 相手の お知らせに 共有リンクつきで 出る ・ 通知は trip_invite", async () => {
  const h = await setup();
  assert.equal((await put(h, "A", T1, "peach-meadow-river-3827")).status, 200);
  const r = await send(h, "A", T1, ["B", "C"]);
  assert.equal(r.status, 200);
  assert.deepEqual((await J(r)).sent.sort(), ["B", "C"]);
  const b = await inbox(h, "B");
  assert.equal(b.length, 1);
  assert.equal(b[0].shareURL, URL1); assert.equal(b[0].groupName, "大阪"); assert.equal(b[0].fromUid, "A"); assert.equal(b[0].fromName, "A"); assert.equal(b[0].tripId, T1);
  assert.deepEqual(h.pushes.filter((p) => p.kind === "trip_invite").map((p) => p.to).sort(), ["B", "C"]);
  assert.equal((await inbox(h, "A")).length, 0);
});

test("友だちで ない 人 ・ ブロック ・ 自分は だまって 外す(お知らせにも 通知にも 出ない)", async () => {
  const h = await setup();
  await put(h, "A", T1, "peach-meadow-river-3827");
  h.db.prepare("INSERT INTO blocks (blocker, blocked, created_at) VALUES (?, ?, ?)").run("C", "A", "2026-09-01T00:00:00.000Z");
  const r = await send(h, "A", T1, ["B", "C", "D", "A"]);
  assert.deepEqual((await J(r)).sent, ["B"]);
  assert.equal((await inbox(h, "C")).length, 0);
  assert.equal((await inbox(h, "D")).length, 0);
  assert.deepEqual(h.pushes.filter((p) => p.kind === "trip_invite").map((p) => p.to), ["B"]);
});

test("KEY が まだ ない Trip ・ 持ち主で ない 人は 404 ・ 形の ちがう ID は 400", async () => {
  const h = await setup();
  befriend(h, "B", "C");
  assert.equal((await send(h, "A", T1, ["B"])).status, 404);
  await put(h, "A", T1, "peach-meadow-river-3827");
  assert.equal((await send(h, "B", T1, ["C"])).status, 404);
  assert.equal((await send(h, "A", "nope", ["B"])).status, 400);
  assert.equal((await send(h, "A", T1, [])).status, 400);
  assert.equal((await call(h, "POST", `/v1/trip-invites/${T1}/friends`, { json: { to: ["B"] } })).status, 401);
});

test("同じ 人に 2回 送っても 1行 ・ 通知は 1回", async () => {
  const h = await setup();
  await put(h, "A", T1, "peach-meadow-river-3827");
  await send(h, "A", T1, ["B"]); await send(h, "A", T1, ["B", "B"]);
  assert.equal((await inbox(h, "B")).length, 1);
  assert.equal(h.pushes.filter((p) => p.kind === "trip_invite").length, 1);
});

test("KEY を 作りなおしても 同じ 行で 入れる ・ KEY を 止めたら 消える ・ 友だちを やめたら 消える", async () => {
  const h = await setup();
  await put(h, "A", T1, "peach-meadow-river-3827"); await put(h, "A", T2, "stone-maple-ocean-2222");
  await send(h, "A", T1, ["B"]); await send(h, "A", T2, ["B", "C"]);
  assert.equal((await put(h, "A", T1, "amber-cloud-forest-4567")).status, 200);
  assert.equal((await inbox(h, "B")).length, 2);
  await call(h, "DELETE", `/v1/trip-invites/${T1}`, { uid: "A" });
  assert.deepEqual((await inbox(h, "B")).map((i) => i.tripId), [T2]);
  h.db.prepare("DELETE FROM friendships WHERE uid_a = ? AND uid_b = ?").run("A", "C");
  assert.equal((await inbox(h, "C")).length, 0);
});

test("受け取った 本人 だけが 消せる", async () => {
  const h = await setup();
  await put(h, "A", T1, "peach-meadow-river-3827");
  await send(h, "A", T1, ["B"]);
  const id = (await inbox(h, "B"))[0].id;
  await call(h, "DELETE", `/v1/trip-invites/inbox/${id}`, { uid: "A" });
  assert.equal((await inbox(h, "B")).length, 1);
  await call(h, "DELETE", `/v1/trip-invites/inbox/${id}`, { uid: "B" });
  assert.equal((await inbox(h, "B")).length, 0);
});

test("通知の 設定で Trip の 招待を オフに した 人には 鳴らさない(お知らせには 出る)", async () => {
  const h = await setup();
  assert.equal((await call(h, "PUT", "/v1/prefs", { uid: "B", json: { trip_invite: false } })).status, 200);
  await put(h, "A", T1, "peach-meadow-river-3827");
  await send(h, "A", T1, ["B"]);
  assert.equal(h.pushes.filter((p) => p.kind === "trip_invite").length, 0);
  assert.equal((await inbox(h, "B")).length, 1);
});

test("夜は ためて 朝に 送る ・ 朝までに 友だちを やめたら 送らない", async () => {
  const h = await setup();
  setNightHold(true);
  try {
    await put(h, "A", T1, "peach-meadow-river-3827");
    const night = jst("2026-12-10", "02:00");
    await call(h, "POST", `/v1/trip-invites/${T1}/friends`, { uid: "A", json: { to: ["B", "C"] }, now: night });
    assert.equal(h.pushes.length, 0);
    h.db.prepare("DELETE FROM friendships WHERE uid_a = ? AND uid_b = ?").run("A", "C");
    await flushNightQueue(h.env, jst("2026-12-10", "09:05"));
    assert.deepEqual(h.pushes.map((p) => [p.to, p.kind]), [["B", "trip_invite"]]);
  } finally { setNightHold(false); }
});

test("退会で 送った 招待 ・ 来た 招待 が 消える", async () => {
  const h = await setup();
  await put(h, "A", T1, "peach-meadow-river-3827");
  await send(h, "A", T1, ["B"]);
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "B" })).status < 300, true);
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM trip_friend_invites").get() as any).n, 0);
});
