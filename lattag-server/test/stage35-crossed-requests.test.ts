// 段階35:おたがいの 申請が 同時に 来た 時(どちらも 相手の 申請を まだ 見て いない)に、2人とも「申請中」の まま 止まらない こと。
// 通しテスト(e2e-friends)で 見つけた ずれ:申請を 入れる 前に 相手の 申請を 見る だけ だったので、同時だと 申請が 2つ のこり Friend に ならなかった。
import { test } from "node:test";
import assert from "node:assert/strict";
import { call, J, jst, makeEnv, signup } from "./harness.ts";

const now = jst("2026-12-01", "10:00");
const pending = (h: ReturnType<typeof makeEnv>) => (h.db.prepare("SELECT COUNT(*) n FROM friend_requests WHERE status = 'pending'").get() as any).n;
const friendships = (h: ReturnType<typeof makeEnv>) => (h.db.prepare("SELECT COUNT(*) n FROM friendships").get() as any).n;

test("同時に おたがいが 申請 → 2人とも friends ・ 申請は のこらない ・ 申請の 通知は 送らない", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  const [x, y] = await Promise.all([
    call(h, "POST", "/v1/friend-requests", { uid: "a", json: { to_uid: "b" }, now }),
    call(h, "POST", "/v1/friend-requests", { uid: "b", json: { to_uid: "a" }, now }),
  ]);
  assert.deepEqual([(await J(x)).status, (await J(y)).status], ["friends", "friends"]);
  assert.equal(pending(h), 0);
  assert.equal(friendships(h), 1);
  assert.equal((await J(await call(h, "GET", "/v1/users/b", { uid: "a", now }))).relation, "friend");
  assert.equal((await J(await call(h, "GET", "/v1/users/a", { uid: "b", now }))).relation, "friend");
  assert.deepEqual(h.pushes.map((p) => p.kind), ["accepted"], "申請の 通知は 出さず、友だちに なった 1つ だけ");
});

test("順に 来た おたがいの 申請は 今までどおり(あとの 人が friends ・ 先の 人に 通知)", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  const first = await call(h, "POST", "/v1/friend-requests", { uid: "a", json: { to_uid: "b" }, now });
  assert.equal(first.status, 201);
  assert.equal((await J(first)).status, "requested");
  assert.deepEqual(await J(await call(h, "POST", "/v1/friend-requests", { uid: "b", json: { to_uid: "a" }, now })), { status: "friends" });
  assert.deepEqual(h.pushes.map((p) => [p.to, p.kind]), [["b", "request"], ["a", "accepted"]]);
  assert.equal(pending(h), 0);
});

test("ストーリーの リンクと ふつうの 申請が 同時 → friends ・ 申請は のこらない", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  const inv = await J(await call(h, "POST", "/v1/invites", { uid: "a", json: { kind: "story" }, now }));
  assert.equal(inv.kind, "story");
  const [x, y] = await Promise.all([
    call(h, "POST", `/v1/invites/${inv.code}/accept`, { uid: "b", json: {}, now }),
    call(h, "POST", "/v1/friend-requests", { uid: "a", json: { to_uid: "b" }, now }),
  ]);
  assert.deepEqual([(await J(x)).status, (await J(y)).status], ["friends", "friends"]);
  assert.equal(pending(h), 0);
  assert.equal(friendships(h), 1);
});

test("相手が いない 時の ふつうの 申請は 申請中の まま(まとめない)", async () => {
  const h = makeEnv(); for (const u of ["a", "b", "c"]) await signup(h, u);
  const [x, y] = await Promise.all([
    call(h, "POST", "/v1/friend-requests", { uid: "a", json: { to_uid: "b" }, now }),
    call(h, "POST", "/v1/friend-requests", { uid: "c", json: { to_uid: "b" }, now }),
  ]);
  assert.deepEqual([(await J(x)).status, (await J(y)).status], ["requested", "requested"]);
  assert.equal(pending(h), 2);
  assert.equal(friendships(h), 0);
});
