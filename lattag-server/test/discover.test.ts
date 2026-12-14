// S116:Lattag に いる 人(0022):GET /v1/users/discover?cursor=
import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, jst, makeEnv, signup, type H } from "./harness.ts";
import { ACTIVE_WINDOW_DAYS, DISCOVER_PAGE, decodeCursor, encodeCursor } from "../src/routes/discover.ts";
import { LIMITS } from "../src/limits.ts";

const now = jst("2026-12-13", "12:00");
type U = { uid: string; handle: string; name: string; avatarUrl: string | null };
const page = async (h: H, uid: string, cursor?: string) => {
  const r = await call(h, "GET", "/v1/users/discover" + (cursor ? `?cursor=${cursor}` : ""), { uid, now });
  assert.equal(r.status, 200);
  return (await J(r)) as { users: U[]; next: string | null };
};
const uids = async (h: H, uid: string) => (await page(h, uid)).users.map((u) => u.uid);
/** 設定を 終えて Home に 来た 日(active_day)を 入れる */
const active = (h: H, uid: string, day = "2026-12-13") => h.db.prepare("UPDATE users SET active_day = ? WHERE uid = ?").run(day, uid);
async function world(names: string[], day = "2026-12-13") {
  const h = makeEnv();
  for (const u of names) { await signup(h, u); active(h, u, day); }
  return h;
}

test("ログインなしは 401", async () => {
  const h = await world(["A"]);
  assert.equal((await call(h, "GET", "/v1/users/discover", { now })).status, 401);
});

test("ほかに だれも いない 時は 空 ・ 自分は 出さない", async () => {
  const h = await world(["A"]);
  assert.deepEqual(await page(h, "A"), { users: [], next: null });
});

test("返すのは uid ・ @ID ・ 名前 ・ アイコン だけ(人数 ・ 合計 ・ タグ ・ 時刻は 返さない)", async () => {
  const h = await world(["A", "B"]);
  const r = await page(h, "A");
  assert.deepEqual(Object.keys(r).sort(), ["next", "users"]);
  assert.deepEqual(r.users.map((u) => Object.keys(u).sort()), [["avatarUrl", "handle", "name", "uid"]]);
  assert.equal(r.users[0].handle, "b_user");
  assert.equal(r.users[0].name, "B");
});

test("設定の とちゅう(Home に まだ 来て いない)・ 名前で 見つからない ・ 長く 来て いない 人は 出さない", async () => {
  const h = await world(["A", "B", "C", "D"]);
  await signup(h, "N");                                                        // active_day なし = 設定の とちゅう
  h.db.prepare("UPDATE users SET discoverable = 0 WHERE uid = 'C'").run();
  const old = new Date(now.getTime() - (ACTIVE_WINDOW_DAYS + 1) * 86_400_000).toISOString().slice(0, 10);
  active(h, "D", old);
  assert.deepEqual(await uids(h, "A"), ["B"]);
});

test("Home を ひらく(GET /v1/feed)と 一覧に 出る。日 だけ 書く", async () => {
  const h = makeEnv();
  await signup(h, "A"); await signup(h, "B");
  active(h, "A");
  assert.deepEqual(await uids(h, "A"), []);
  assert.equal((await call(h, "GET", "/v1/feed", { uid: "B", now })).status, 200);
  const row = h.db.prepare("SELECT active_day FROM users WHERE uid = 'B'").get() as { active_day: string };
  assert.equal(row.active_day, now.toISOString().slice(0, 10));
  assert.deepEqual(await uids(h, "A"), ["B"]);
});

test("一覧を 見た 人も 使って いる 人(見た 日を 書く)", async () => {
  const h = makeEnv();
  await signup(h, "A"); await signup(h, "B");
  active(h, "B");
  await page(h, "A");
  assert.deepEqual(await uids(h, "B"), ["A"]);
});

test("もう 友だち ・ 申請中(どちら向きも)・ 断った / 断られた ・ ×で 消した 人は 出さない。取り消した 申請は また 出る", async () => {
  const h = await world(["A", "F", "P", "Q", "R", "S", "X", "OK"]);
  befriend(h, "A", "F");
  assert.equal((await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "P" }, now })).status, 201);   // A → P
  assert.equal((await call(h, "POST", "/v1/friend-requests", { uid: "Q", json: { to_uid: "A" }, now })).status, 201);   // Q → A
  const r = await J(await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "R" }, now }));
  assert.equal((await call(h, "POST", `/v1/friend-requests/${r.id}/decline`, { uid: "R", now })).status, 200);         // R が 断った
  const s = await J(await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "S" }, now }));
  assert.equal((await call(h, "DELETE", `/v1/friend-requests/${s.id}`, { uid: "A", now })).status, 200);               // 取り消した
  assert.equal((await call(h, "POST", "/v1/friends/suggestions/X/dismiss", { uid: "A", now })).status, 200);           // ×
  assert.deepEqual((await uids(h, "A")).sort(), ["OK", "S"]);
  assert.ok(!(await uids(h, "P")).includes("A") && !(await uids(h, "Q")).includes("A") && !(await uids(h, "R")).includes("A"), "相手の 側にも 出さない");
});

test("ブロック ・ ミュート(どちら向きも)・ 退会 ・ BAN の 人は 出さない", async () => {
  const h = await world(["A", "P", "Q", "R", "S", "BAN", "DEL", "OK"]);
  await call(h, "POST", "/v1/blocks", { uid: "A", json: { uid: "P" }, now });
  await call(h, "POST", "/v1/blocks", { uid: "Q", json: { uid: "A" }, now });
  await call(h, "POST", "/v1/mutes", { uid: "A", json: { uid: "R" }, now });
  await call(h, "POST", "/v1/mutes", { uid: "S", json: { uid: "A" }, now });
  h.db.prepare("UPDATE users SET banned_at = ? WHERE uid = 'BAN'").run(now.toISOString());
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "DEL", now })).status, 204);
  assert.deepEqual(await uids(h, "A"), ["OK"]);
});

test("最近 来た 日 → 新しく 入った 順", async () => {
  const h = makeEnv();
  for (const u of ["A", "OLD", "MID", "NEW1", "NEW2"]) await signup(h, u);
  active(h, "A");
  active(h, "OLD", "2026-12-01"); active(h, "MID", "2026-12-10"); active(h, "NEW1", "2026-12-13"); active(h, "NEW2", "2026-12-13");
  h.db.prepare("UPDATE users SET created_at = ? WHERE uid = 'NEW1'").run("2026-11-01T00:00:00.000Z");
  h.db.prepare("UPDATE users SET created_at = ? WHERE uid = 'NEW2'").run("2026-12-12T00:00:00.000Z");
  assert.deepEqual(await uids(h, "A"), ["NEW2", "NEW1", "MID", "OLD"]);
});

test("ページ:cursor で 続きを 読む(とぎれ ・ かさなり なし)。おわりは next = null", async () => {
  const names = Array.from({ length: DISCOVER_PAGE + 5 }, (_, i) => `P${String(i).padStart(2, "0")}`);
  const h = await world(["A", ...names]);
  for (const [i, u] of names.entries()) h.db.prepare("UPDATE users SET active_day = ? WHERE uid = ?").run(i % 2 ? "2026-12-12" : "2026-12-13", u);
  const one = await page(h, "A");
  assert.equal(one.users.length, DISCOVER_PAGE);
  assert.ok(one.next);
  const two = await page(h, "A", one.next!);
  assert.equal(two.users.length, 5);
  assert.equal(two.next, null);
  const all = [...one.users, ...two.users].map((u) => u.uid);
  assert.equal(new Set(all).size, names.length);
  assert.deepEqual([...all].sort(), [...names].sort());
});

test("こわれた cursor は 400", async () => {
  const h = await world(["A"]);
  for (const bad of ["%%%", "abc", encodeCursor({ d: "x", c: "y", u: "z" })]) {
    assert.equal((await call(h, "GET", `/v1/users/discover?cursor=${bad}`, { uid: "A", now })).status, 400, bad);
  }
  assert.deepEqual(decodeCursor(encodeCursor({ d: "2026-12-13", c: "2026-12-01T00:00:00.000Z", u: "B" })), { d: "2026-12-13", c: "2026-12-01T00:00:00.000Z", u: "B" });
});

test("回数の 制限:1時間に 60回 まで", async () => {
  const h = await world(["A"]);
  for (let i = 0; i < LIMITS.discover.max; i++) assert.equal((await call(h, "GET", "/v1/users/discover", { uid: "A", now })).status, 200);
  assert.equal((await call(h, "GET", "/v1/users/discover", { uid: "A", now })).status, 429);
});

test("/users/:uid より 先に つながって いる(discover が uid と して 読まれない)", async () => {
  const h = await world(["A", "B"]);
  const r = await call(h, "GET", "/v1/users/discover", { uid: "A", now });
  assert.ok(Array.isArray((await J(r)).users));
});
