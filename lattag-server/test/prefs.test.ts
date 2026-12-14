import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, befriend } from "./harness.ts";

const getP = async (h: any, uid: string) => J(await call(h, "GET", "/v1/prefs", { uid }));

test("通知の 設定:行が ない 人は 今までどおり(lastcall だけ オフ)・アプリの 6つ + dm + new_follower(公開垢)+ moment(S118L)を 返す", async () => {
  const h = makeEnv(); await signup(h, "A");
  assert.deepEqual(await getP(h, "A"), { friend_request: true, friend_accepted: true, dm: true, trip_invite: true, trip_chat: true, opened: true, lastcall: false, new_follower: true, friend_post: true, moment: true, updatedAt: null });   // 一度も 保存して いない = updatedAt null
  assert.equal((await call(h, "GET", "/v1/prefs")).status, 401);                                  // ログイン なしは だめ
});

test("通知の 設定:PUT と POST は 来た キーだけ 上書き・ほかの 人には 効かない・まちがった 型は 400", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  const now = new Date("2026-12-05T03:00:00.000Z");
  const r = await call(h, "PUT", "/v1/prefs", { uid: "A", json: { friend_request: false }, now });
  assert.equal(r.status, 200); const rj = await J(r);
  assert.equal(rj.friend_request, false); assert.equal(rj.updatedAt, now.toISOString());
  assert.equal((await getP(h, "A")).updatedAt, now.toISOString());
  assert.equal((await getP(h, "B")).updatedAt, null);
  assert.equal((await call(h, "POST", "/v1/prefs", { uid: "A", json: { dm: false, lastcall: true, unknown_key: true } })).status, 200);   // アプリは POST(知らない キーは すてる)
  const a = await getP(h, "A");
  assert.equal(a.friend_request, false); assert.equal(a.dm, false); assert.equal(a.lastcall, true); assert.equal(a.friend_accepted, true);
  assert.equal("unknown_key" in a, false);
  assert.equal((await getP(h, "B")).friend_request, true);
  assert.equal((await call(h, "PUT", "/v1/prefs", { uid: "A", json: { dm: "no" } })).status, 400);
  assert.equal((await getP(h, "A")).dm, false);                                                     // 400 の 時は 変わらない
});

test("通知の 設定:オフの 種類は notify しない(request・accepted・invite_accepted・dm)・オンに もどせば 届く", async () => {
  const h = makeEnv(); for (const u of ["A", "B", "C", "D"]) await signup(h, u);
  await call(h, "PUT", "/v1/prefs", { uid: "A", json: { friend_request: false, friend_accepted: false, dm: false } });

  await call(h, "POST", "/v1/friend-requests", { uid: "B", json: { to_uid: "A" } });             // request → A は オフ
  assert.equal(h.pushes.filter((p) => p.to === "A").length, 0);
  const inv = await J(await call(h, "POST", "/v1/invites", { uid: "A", json: {} }));
  await call(h, "POST", `/v1/invites/${inv.code}/accept`, { uid: "C" });                          // invite_accepted → friend_accepted で 止まる
  await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "D" } });
  const req = (await J(await call(h, "GET", "/v1/friend-requests?box=in", { uid: "D" }))).requests[0];
  await call(h, "POST", `/v1/friend-requests/${req.id}/accept`, { uid: "D" });                   // accepted → A は オフ
  befriend(h, "A", "B");
  await call(h, "POST", "/v1/dm/A", { uid: "B", json: { client_msg_id: "msg-1-aaaaaaaa", body: "やあ" } }); // dm → A は オフ
  assert.equal(h.pushes.filter((p) => p.to === "A").length, 0, JSON.stringify(h.pushes));
  assert.ok(h.pushes.some((p) => p.to === "D" && p.kind === "request"));                          // ほかの 人の 通知は 今までどおり

  await call(h, "PUT", "/v1/prefs", { uid: "A", json: { dm: true } });
  await call(h, "POST", "/v1/dm/A", { uid: "B", json: { client_msg_id: "msg-2-aaaaaaaa", body: "もう一度" } });
  assert.deepEqual(h.pushes.filter((p) => p.to === "A").map((p) => p.kind), ["dm"]);
});

test("通知の 設定:退会で 消える", async () => {
  const h = makeEnv(); await signup(h, "A");
  await call(h, "PUT", "/v1/prefs", { uid: "A", json: { dm: false } });
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "A" })).status, 204);
  assert.equal(h.db.prepare("SELECT COUNT(*) n FROM notif_prefs WHERE uid = 'A'").get()!.n, 0);
});
