import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, makeEnv, signup } from "./harness.ts";
import { LIMITS } from "../src/limits.ts";

const setTags = (h: any, uid: string) => h.db.prepare("UPDATE users SET tags_json = ? WHERE uid = ?").run(JSON.stringify([{ t: "ひみつ" }]), uid);
const mk = async (h: any, uid: string, kind = "story") => J(await call(h, "POST", "/v1/invites", { uid, json: { kind } }));
const acc = (h: any, uid: string, code: string, ip = "1.1.1.1") => call(h, "POST", `/v1/invites/${code}/accept`, { uid, headers: { "cf-connecting-ip": ip } });
const areF = (h: any, a: string, b: string) => !!h.db.prepare("SELECT 1 FROM friendships WHERE (uid_a=? AND uid_b=?) OR (uid_a=? AND uid_b=?)").get(a, b, b, a);
const pending = (h: any, from: string, to: string) => (h.db.prepare("SELECT COUNT(*) n FROM friend_requests WHERE from_uid=? AND to_uid=? AND status='pending'").get(from, to) as any).n;

test("1:ログインなしの GET /v1/invites/:code は タグを 返さない・IP ごとの 回数制限(invitePage)", async () => {
  const h = makeEnv(); await signup(h, "A"); setTags(h, "A");
  const { code } = await mk(h, "A");
  const r = await call(h, "GET", `/v1/invites/${code}`, { headers: { "cf-connecting-ip": "9.9.9.9" } });
  const p = await J(r);
  assert.equal(r.status, 200); assert.equal("tags" in p, false);
  assert.deepEqual(Object.keys(p).sort(), ["avatarUrl", "handle", "kind", "name"]);
  for (let i = 1; i < LIMITS.invitePage.max; i++) await call(h, "GET", `/v1/invites/${code}`, { headers: { "cf-connecting-ip": "9.9.9.9" } });
  assert.equal((await call(h, "GET", `/v1/invites/${code}`, { headers: { "cf-connecting-ip": "9.9.9.9" } })).status, 429);
  assert.equal((await call(h, "GET", `/v1/invites/${code}`, { headers: { "cf-connecting-ip": "8.8.8.8" } })).status, 200);   // ほかの IP は べつ
});

test("1:友だち前の 人には by-handle・申請の 一覧・プロフィール・ブロック一覧で タグを 空に(Friend と 自分には 出す)", async () => {
  const h = makeEnv(); for (const u of ["A", "B", "C"]) await signup(h, u); setTags(h, "A"); setTags(h, "B");
  const byH = await J(await call(h, "GET", "/v1/users/by-handle/a_user", { uid: "B" }));
  assert.deepEqual(byH.tags, []); assert.equal(byH.relation, "none");
  await call(h, "POST", "/v1/friend-requests", { uid: "B", json: { to_uid: "A" } });
  const inc = (await J(await call(h, "GET", "/v1/friend-requests?box=in", { uid: "A" }))).requests;
  assert.deepEqual(inc[0].user.tags, []);
  const out = (await J(await call(h, "GET", "/v1/friend-requests?box=out", { uid: "B" }))).requests;
  assert.deepEqual(out[0].user.tags, []);
  assert.deepEqual((await J(await call(h, "GET", "/v1/users/A", { uid: "B" }))).tags, []);
  await call(h, "POST", "/v1/blocks", { uid: "C", json: { uid: "A" } });
  assert.deepEqual((await J(await call(h, "GET", "/v1/blocks", { uid: "C" }))).blocked[0].tags, []);
  // Friend と 自分には 出す
  befriend(h, "A", "C"); await call(h, "DELETE", "/v1/blocks/A", { uid: "C" });
  assert.deepEqual((await J(await call(h, "GET", "/v1/users/by-handle/a_user", { uid: "C" }))).tags, [{ t: "ひみつ" }]);
  assert.deepEqual((await J(await call(h, "GET", "/v1/users/A", { uid: "C" }))).tags, [{ t: "ひみつ" }]);
  assert.deepEqual((await J(await call(h, "GET", "/v1/users/A", { uid: "A" }))).tags, [{ t: "ひみつ" }]);
  assert.deepEqual((await J(await call(h, "GET", "/v1/friends", { uid: "C" }))).friends[0].tags, [{ t: "ひみつ" }]);
});

test("2:承認は 待って いる 申請だけ:取り消し・断った・2重の 承認の あとは 404 で Friend にも 通知にも 進まない", async () => {
  const h = makeEnv(); for (const u of ["A", "B"]) await signup(h, u);
  const { id } = await J(await call(h, "POST", "/v1/friend-requests", { uid: "B", json: { to_uid: "A" } }));
  assert.equal((await call(h, "POST", `/v1/friend-requests/${id}/accept`, { uid: "A" })).status, 200);
  const n = h.pushes.length;
  assert.equal((await call(h, "POST", `/v1/friend-requests/${id}/accept`, { uid: "A" })).status, 404);   // 2重の 承認
  assert.equal(h.pushes.length, n);
  // 取り消された 申請を 承認(SELECT の あとに 取り消しが 入った のと 同じ:行は もう pending では ない)
  await call(h, "DELETE", "/v1/friends/B", { uid: "A" });
  const r2 = await J(await call(h, "POST", "/v1/friend-requests", { uid: "B", json: { to_uid: "A" } }));
  assert.equal((await call(h, "DELETE", `/v1/friend-requests/${r2.id}`, { uid: "B" })).status, 200);
  const m = h.pushes.length;
  assert.equal((await call(h, "POST", `/v1/friend-requests/${r2.id}/accept`, { uid: "A" })).status, 404);
  assert.ok(!areF(h, "A", "B")); assert.equal(h.pushes.length, m);
});

test("3:DELETE /v1/friend-requests/to/:uid は 自分が 出した 待って いる 申請だけ 取り消す(ほかは 404)", async () => {
  const h = makeEnv(); for (const u of ["A", "B", "C"]) await signup(h, u);
  await call(h, "POST", "/v1/friend-requests", { uid: "B", json: { to_uid: "A" } });
  assert.equal((await call(h, "DELETE", "/v1/friend-requests/to/B", { uid: "A" })).status, 404);   // 相手が 出した 申請は 消せない
  assert.equal((await call(h, "DELETE", "/v1/friend-requests/to/A", { uid: "C" })).status, 404);   // 出して いない
  assert.equal(pending(h, "B", "A"), 1);
  assert.equal((await call(h, "DELETE", "/v1/friend-requests/to/A", { uid: "B" })).status, 200);
  assert.equal(pending(h, "B", "A"), 0);
  assert.equal((h.db.prepare("SELECT status FROM friend_requests WHERE from_uid='B' AND to_uid='A'").get() as any).status, "cancelled");
  assert.equal((await call(h, "DELETE", "/v1/friend-requests/to/A", { uid: "B" })).status, 404);   // もう 無い
  // 100件を こえて いても 取り消せる(一覧の 上限に かからない)
  for (let i = 0; i < 101; i++) h.db.prepare("INSERT INTO friend_requests (id, from_uid, to_uid, status, created_at) VALUES (?,?,?,'pending',?)").run(`x${i}`, "C", `ghost${i}`, `2026-12-0${i % 9 + 1}T00:00:00.000Z`);
  await call(h, "POST", "/v1/friend-requests", { uid: "C", json: { to_uid: "A" } });
  h.db.prepare("UPDATE friend_requests SET created_at = '2000-01-01T00:00:00.000Z' WHERE from_uid='C' AND to_uid='A'").run();
  assert.equal(pending(h, "C", "A"), 1);
  assert.equal((await call(h, "DELETE", "/v1/friend-requests/to/A", { uid: "C" })).status, 200);
  assert.equal(pending(h, "C", "A"), 0);
});

test("4:story の リンクで 申請 → 取り消し → 同じ リンクで もう一度 申請できる(回数も まちがいも 数えない)・断られた あとは 今まで どおり 使えない", async () => {
  const h = makeEnv(); for (const u of ["A", "B", "C"]) await signup(h, u);
  const s = await mk(h, "A");
  assert.deepEqual(await J(await acc(h, "B", s.code)), { status: "requested" });
  const used = () => (h.db.prepare("SELECT used_count n FROM invites WHERE code = ?").get(s.code) as any).n;
  const usedBefore = used();
  assert.equal((await call(h, "DELETE", "/v1/friend-requests/to/A", { uid: "B" })).status, 200);
  const pushes = h.pushes.length;
  for (let i = 0; i < 3; i++) {
    assert.deepEqual(await J(await acc(h, "B", s.code)), { status: "requested" });
    assert.equal(pending(h, "B", "A"), 1);
    if (i < 2) await call(h, "DELETE", "/v1/friend-requests/to/A", { uid: "B" });
  }
  assert.equal(used(), usedBefore);                                                                 // used_count は 増えない
  assert.equal(h.pushes.length, pushes + 3);
  // 相手が その 間に 申請して いたら すぐ Friend
  await call(h, "DELETE", "/v1/friend-requests/to/A", { uid: "B" });
  await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "B" } });
  // A → B の 申請が ある ので POST /friend-requests(B → A)と 同じく その 場で Friend
  assert.deepEqual(await J(await acc(h, "B", s.code)), { status: "friends" }); assert.ok(areF(h, "A", "B"));
  // 断られた あとは 同じ リンクで もどれない(今まで どおり)
  assert.deepEqual(await J(await acc(h, "C", s.code)), { status: "requested" });
  const inc = (await J(await call(h, "GET", "/v1/friend-requests?box=in", { uid: "A" }))).requests.find((r: any) => r.user.uid === "C");
  await call(h, "POST", `/v1/friend-requests/${inc.id}/decline`, { uid: "A" });
  assert.equal((await acc(h, "C", s.code)).status, 404);
  assert.equal(pending(h, "C", "A"), 0);
});

test("4:取り消し → もう一度 は まちがいの 回数を 増やさない(何度 しても 429 に ならない)", async () => {
  const h = makeEnv(); for (const u of ["A", "B"]) await signup(h, u);
  const s = await mk(h, "A");
  for (let i = 0; i < LIMITS.inviteFailUser.max + 2; i++) {
    assert.equal((await acc(h, "B", s.code)).status, 200);
    await call(h, "DELETE", "/v1/friend-requests/to/A", { uid: "B" });
  }
});

/** 承認の UPDATE の 直前に 申請を 取り消す(SELECT と UPDATE の 間に 取り消し・断るが 入った 競合を つくる) */
function cancelJustBeforeAccept(h: any) {
  const orig = h.env.DB.prepare;
  h.env.DB.prepare = (sql: string) => {
    if (/UPDATE friend_requests SET status = 'accepted'/.test(sql)) h.db.prepare("UPDATE friend_requests SET status = 'cancelled' WHERE status = 'pending'").run();
    return orig(sql);
  };
}

test("2:競合:承認・逆向きの 申請・story の SELECT の あとに 取り消されたら Friend にも 通知にも 進まない", async () => {
  // 承認
  { const h = makeEnv(); for (const u of ["A", "B"]) await signup(h, u);
    const { id } = await J(await call(h, "POST", "/v1/friend-requests", { uid: "B", json: { to_uid: "A" } }));
    cancelJustBeforeAccept(h); const n = h.pushes.length;
    assert.equal((await call(h, "POST", `/v1/friend-requests/${id}/accept`, { uid: "A" })).status, 404);
    assert.ok(!areF(h, "A", "B")); assert.equal(h.pushes.length, n); }
  // 逆向きの 申請(おたがいに 申請 → すぐ Friend の 所)
  { const h = makeEnv(); for (const u of ["A", "B"]) await signup(h, u);
    await call(h, "POST", "/v1/friend-requests", { uid: "B", json: { to_uid: "A" } });
    cancelJustBeforeAccept(h); const n = h.pushes.length;
    assert.equal((await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "B" } })).status, 404);
    assert.ok(!areF(h, "A", "B")); assert.equal(h.pushes.length, n); }
  // story:相手の 申請が 取り消されたら すぐ Friend には しない(ふつうの 申請に なる)
  { const h = makeEnv(); for (const u of ["A", "B"]) await signup(h, u);
    const s = await mk(h, "A");
    await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "B" } });
    cancelJustBeforeAccept(h);
    assert.deepEqual(await J(await acc(h, "B", s.code)), { status: "requested" });
    assert.ok(!areF(h, "A", "B")); assert.equal(h.pushes.at(-1)?.kind, "request"); }
});
