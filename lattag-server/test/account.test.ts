import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup } from "./harness.ts";

const patch = (h: any, uid: string, json: any, now?: Date) => call(h, "PATCH", "/v1/me", { uid, json, now });

test("@ID を かえる:かぶると 409 handle_taken・14日に 1回・形が わるいと 400", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user"); await signup(h, "B", "b_user");
  assert.equal((await patch(h, "A", { handle: "b_user" })).status, 409);                        // かぶる
  assert.equal((await J(await patch(h, "A", { handle: "b_user" }))).error, "handle_taken");
  assert.equal((await patch(h, "A", { handle: "X" })).status, 400);                             // 形
  assert.equal((await patch(h, "A", { handle: "admin" })).status, 400);                         // よやく
  const t0 = new Date("2026-12-03T10:00:00+09:00");
  assert.equal((await patch(h, "A", { handle: "a_new" }, t0)).status, 200);
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).handle, "a_new");
  const r = await patch(h, "A", { handle: "a_new2" }, new Date(t0.getTime() + 3 * 86_400_000));
  assert.equal(r.status, 409); assert.equal((await J(r)).error, "too_soon");                    // 14日 たって いない
  assert.equal((await patch(h, "A", { handle: "a_new2" }, new Date(t0.getTime() + 15 * 86_400_000))).status, 200);
  assert.equal((await patch(h, "A", { handle: "a_new2" }, new Date(t0.getTime() + 16 * 86_400_000))).status, 200);   // 同じ ID は なにも 変わらない
});

test("@ID が かぶる 人の 登録は 409 handle_taken(はじめての 登録)", async () => {
  const h = makeEnv(); await signup(h, "A", "same_id");
  const r = await call(h, "POST", "/v1/me", { uid: "B", json: { handle: "same_id", display_name: "b", tags: [], terms_version: "2026-12-01" } });
  assert.equal(r.status, 409); assert.equal((await J(r)).error, "handle_taken");
  assert.equal((await call(h, "POST", "/v1/me", { uid: "B", json: { handle: "other_id", display_name: "b", tags: [], terms_version: "2026-12-01" } })).status, 201);
});

test("端末の 登録と 解除(ログアウト)", async () => {
  const h = makeEnv(); await signup(h, "A");
  const tok = "a".repeat(64);
  assert.equal((await call(h, "POST", "/v1/devices", { uid: "A", json: { token: tok, env: "production" } })).status, 200);
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM devices WHERE uid = 'A'").get() as any).n, 1);
  assert.equal((await call(h, "DELETE", "/v1/devices", { uid: "A", json: { token: tok } })).status, 200);
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM devices WHERE uid = 'A'").get() as any).n, 0);
  assert.equal((await call(h, "DELETE", "/v1/devices", { uid: "A", json: {} })).status, 400);
});

test("退会:招待・合言葉・使った 記録も 消える・@ID は あく", async () => {
  const h = makeEnv(); await signup(h, "A", "gone_user"); await signup(h, "B");
  const inv = await J(await call(h, "POST", "/v1/invites", { uid: "A", json: {} }));
  await call(h, "POST", `/v1/invites/${inv.code}/accept`, { uid: "B" });
  await call(h, "PUT", "/v1/trip-invites/11111111-1111-4111-8111-111111111111", { uid: "A", json: { code: "peach-meadow-river-3827", shareURL: "https://www.icloud.com/share/x" } });
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "A" })).status, 204);
  const n = (sql: string) => (h.db.prepare(sql).get() as any).n;
  assert.equal(n("SELECT COUNT(*) n FROM invites"), 0); assert.equal(n("SELECT COUNT(*) n FROM trip_invites"), 0);
  assert.equal(n("SELECT COUNT(*) n FROM friendships"), 0); assert.equal(n("SELECT COUNT(*) n FROM users WHERE handle = 'gone_user'"), 0);
  assert.equal((await call(h, "POST", "/v1/me", { uid: "C", json: { handle: "gone_user", display_name: "c", tags: [], terms_version: "2026-12-01" } })).status, 201);
});
