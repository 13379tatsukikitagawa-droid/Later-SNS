// おすすめの 友だち(知り合いかも ・ 0011):GET /v1/friends/suggestions ・ POST /v1/friends/suggestions/:uid/dismiss
import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, jst, makeEnv, signup, type H } from "./harness.ts";

const now = jst("2026-12-09", "12:00");
const list = async (h: H, uid: string) => {
  const r = await call(h, "GET", "/v1/friends/suggestions", { uid, now });
  assert.equal(r.status, 200);
  return (await J(r)).suggestions as { uid: string; handle: string; name: string; avatarUrl: string | null; mutualCount: number; mutualNames: string[] }[];
};
const uids = async (h: H, uid: string) => (await list(h, uid)).map((s) => s.uid);
async function world(names: string[]) { const h = makeEnv(); for (const u of names) await signup(h, u); return h; }

test("ログインなしは 401", async () => {
  const h = await world(["A"]);
  assert.equal((await call(h, "GET", "/v1/friends/suggestions", { now })).status, 401);
  assert.equal((await call(h, "POST", "/v1/friends/suggestions/B/dismiss", { now })).status, 401);
});

test("友だちが いない ・ 友だちの 友だちが いない 時は 空(何も 出さない)", async () => {
  const h = await world(["A", "B"]);
  assert.deepEqual(await list(h, "A"), []);
  befriend(h, "A", "B");
  assert.deepEqual(await list(h, "A"), []);
});

test("友だちの 友だちを 共通の 友だちが 多い 順に。返すのは 名前 ・ @ID ・ アイコン ・ 数 だけ", async () => {
  const h = await world(["A", "B", "C", "D", "X", "Y", "Z"]);
  for (const f of ["B", "C", "D"]) befriend(h, "A", f);
  befriend(h, "B", "X"); befriend(h, "C", "X"); befriend(h, "D", "X");
  befriend(h, "B", "Y"); befriend(h, "C", "Y");
  befriend(h, "D", "Z");
  const s = await list(h, "A");
  assert.deepEqual(s.map((x) => [x.uid, x.mutualCount]), [["X", 3], ["Y", 2], ["Z", 1]]);
  assert.deepEqual(Object.keys(s[0]).sort(), ["avatarUrl", "handle", "mutualCount", "mutualNames", "name", "uid"]);
  assert.equal(s[0].handle, "x_user");
  assert.equal(s[0].name, "X");
});

test("自分 ・ もう 友だちの 人は 出さない", async () => {
  const h = await world(["A", "B", "C", "X"]);
  befriend(h, "A", "B"); befriend(h, "A", "C"); befriend(h, "B", "C");       // B と C は おたがいに 友だち(A の 友だち どうし)
  befriend(h, "B", "X");
  assert.deepEqual(await uids(h, "A"), ["X"]);
});

test("申請中(どちら向きも)・ 断った / 断られた 人は 出さない。取り消した 申請は また 出る", async () => {
  const h = await world(["A", "B", "P", "Q", "R", "S"]);
  befriend(h, "A", "B");
  for (const x of ["P", "Q", "R", "S"]) befriend(h, "B", x);
  assert.deepEqual((await uids(h, "A")).sort(), ["P", "Q", "R", "S"]);
  assert.equal((await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "P" }, now })).status, 201);   // A → P 申請中
  assert.equal((await call(h, "POST", "/v1/friend-requests", { uid: "Q", json: { to_uid: "A" }, now })).status, 201);   // Q → A 申請中
  const r = await J(await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "R" }, now }));
  assert.equal((await call(h, "POST", `/v1/friend-requests/${r.id}/decline`, { uid: "R", now })).status, 200);         // R が 断った
  const s = await J(await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "S" }, now }));
  assert.equal((await call(h, "DELETE", `/v1/friend-requests/${s.id}`, { uid: "A", now })).status, 200);               // A が 取り消した
  assert.deepEqual(await uids(h, "A"), ["S"]);
  assert.ok(!(await uids(h, "R")).includes("A"), "断った 側にも 出さない");
  assert.ok(!(await uids(h, "P")).includes("A") && !(await uids(h, "Q")).includes("A"), "申請中は 相手の 側にも 出さない");
});

test("ブロック(どちら向きも)・ ミュート(どちら向きも)の 人は 出さない", async () => {
  const h = await world(["A", "B", "P", "Q", "R", "S", "T"]);
  befriend(h, "A", "B");
  for (const x of ["P", "Q", "R", "S", "T"]) befriend(h, "B", x);
  await call(h, "POST", "/v1/blocks", { uid: "A", json: { uid: "P" }, now });
  await call(h, "POST", "/v1/blocks", { uid: "Q", json: { uid: "A" }, now });
  await call(h, "POST", "/v1/mutes", { uid: "A", json: { uid: "R" }, now });
  await call(h, "POST", "/v1/mutes", { uid: "S", json: { uid: "A" }, now });
  assert.deepEqual(await uids(h, "A"), ["T"]);
});

test("退会 ・ BAN の 人は 出さない。BAN された 友だち 経由の 共通は 数えない", async () => {
  const h = await world(["A", "B", "C", "X", "Y", "Z"]);
  befriend(h, "A", "B"); befriend(h, "A", "C");
  befriend(h, "B", "X"); befriend(h, "C", "X"); befriend(h, "B", "Y"); befriend(h, "B", "Z");
  h.db.prepare("UPDATE users SET banned_at = ? WHERE uid = 'Y'").run(now.toISOString());
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "Z", now })).status, 204);
  assert.deepEqual((await list(h, "A")).map((s) => [s.uid, s.mutualCount]), [["X", 2]]);
  h.db.prepare("UPDATE users SET banned_at = ? WHERE uid = 'C'").run(now.toISOString());       // 友だちの C が BAN
  assert.deepEqual((await list(h, "A")).map((s) => [s.uid, s.mutualCount]), [["X", 1]]);
  h.db.prepare("UPDATE users SET deleted_at = ? WHERE uid = 'X'").run(now.toISOString());
  assert.deepEqual(await list(h, "A"), []);
});

test("×で 消すと もう 出さない(本人だけ ・ 2回 押しても 同じ ・ 自分は 400)", async () => {
  const h = await world(["A", "B", "C", "X", "Y"]);
  befriend(h, "A", "B"); befriend(h, "C", "B");
  befriend(h, "B", "X"); befriend(h, "B", "Y");
  assert.deepEqual((await uids(h, "A")).sort(), ["C", "X", "Y"]);
  for (let i = 0; i < 2; i++) {
    const r = await call(h, "POST", "/v1/friends/suggestions/X/dismiss", { uid: "A", now });
    assert.equal(r.status, 200);
    assert.deepEqual(await J(r), { ok: true });
  }
  assert.deepEqual((await uids(h, "A")).sort(), ["C", "Y"]);
  assert.ok((await uids(h, "C")).includes("X"), "ほかの 人の おすすめは 変わらない");
  assert.equal((await call(h, "POST", "/v1/friends/suggestions/A/dismiss", { uid: "A", now })).status, 400);
  assert.equal((await call(h, "POST", "/v1/friends/suggestions/nobody_here/dismiss", { uid: "A", now })).status, 200, "いない 人でも 同じ 返事(いるかを 教えない)");
});

test("10人まで ・ 同じ 数なら 新しく 来た 人から", async () => {
  const names = Array.from({ length: 14 }, (_, i) => `P${i}`);
  const h = await world(["A", "B", ...names]);
  befriend(h, "A", "B");
  names.forEach((n, i) => {
    befriend(h, "B", n);
    h.db.prepare("UPDATE users SET created_at = ? WHERE uid = ?").run(new Date(Date.UTC(2026, 10, 1 + i)).toISOString(), n);
  });
  const s = await uids(h, "A");
  assert.equal(s.length, 10);
  assert.deepEqual(s.slice(0, 2), ["P13", "P12"]);
});

test("退会で ×の 記録も 両方向 消える", async () => {
  const h = await world(["A", "B", "X"]);
  befriend(h, "A", "B"); befriend(h, "B", "X");
  await call(h, "POST", "/v1/friends/suggestions/X/dismiss", { uid: "A", now });
  await call(h, "POST", "/v1/friends/suggestions/A/dismiss", { uid: "X", now });
  const n = (uid: string) => (h.db.prepare("SELECT COUNT(*) n FROM suggestion_dismissals WHERE uid = ? OR other = ?").get(uid, uid) as any).n;
  assert.equal(n("A"), 2);
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "A", now })).status, 204);
  assert.equal(n("A"), 0);
});

test("読む 回数の 上限(60回/時)", async () => {
  const h = await world(["A"]);
  for (let i = 0; i < 60; i++) assert.equal((await call(h, "GET", "/v1/friends/suggestions", { uid: "A", now })).status, 200);
  assert.equal((await call(h, "GET", "/v1/friends/suggestions", { uid: "A", now })).status, 429);
});

test("S110:共通の 友だちの 名前は 2人まで(自分と 新しく 友だちに なった 順)・ 自分の 友だち だけ", async () => {
  const h = await world(["A", "B", "C", "D", "X", "Y"]);
  for (const [i, f] of ["B", "C", "D"].entries()) {
    befriend(h, "A", f);
    h.db.prepare("UPDATE friendships SET created_at = ? WHERE (uid_a = 'A' AND uid_b = ?1) OR (uid_a = ?1 AND uid_b = 'A')".replace(/\?1/g, "?")).run(new Date(Date.UTC(2026, 10, 1 + i)).toISOString(), f, f);
  }
  befriend(h, "B", "X"); befriend(h, "C", "X"); befriend(h, "D", "X");
  befriend(h, "B", "Y"); befriend(h, "Y", "X");                        // Y は A の 友だちでは ない → X の 共通に 入らない
  const s = await list(h, "A");
  assert.deepEqual(s.find((x) => x.uid === "X")?.mutualNames, ["D", "C"], "新しい 順に 2人");
  assert.deepEqual(s.find((x) => x.uid === "Y")?.mutualNames, ["B"]);
  for (const x of s) assert.ok(x.mutualNames.length <= 2);
});

test("S110:「名前で 見つかる」オフの 人は 候補に 出さず、共通の 友だちの 名前にも 出さない", async () => {
  const h = await world(["A", "B", "C", "X", "Y"]);
  befriend(h, "A", "B"); befriend(h, "A", "C");
  befriend(h, "B", "X"); befriend(h, "C", "X"); befriend(h, "B", "Y");
  h.db.prepare("UPDATE users SET discoverable = 0 WHERE uid IN ('Y', 'B')").run();
  const s = await list(h, "A");
  assert.deepEqual(s.map((x) => x.uid), ["X"], "Y は 出ない");
  assert.equal(s[0].mutualCount, 2, "数は かわらない(出すのは アプリでは ない)");
  assert.deepEqual(s[0].mutualNames, ["C"], "B の 名前は 出さない");
});

test("S110:名前が 空の 共通の 友だちは 飛ばす ・ 候補が いない 時は 名前の 読みこみも しない", async () => {
  const h = await world(["A", "B", "X", "L"]);
  befriend(h, "A", "B"); befriend(h, "B", "X");
  h.db.prepare("UPDATE users SET display_name = '  ' WHERE uid = 'B'").run();
  assert.deepEqual((await list(h, "A"))[0].mutualNames, []);
  assert.deepEqual(await list(h, "L"), [], "友だち 0人");
});
