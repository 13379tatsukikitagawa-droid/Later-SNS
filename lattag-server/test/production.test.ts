import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup } from "./harness.ts";

// dev の 道具が 本番に 入らない ことを 固定する。ENV が "production" でも、未設定(まちがい)でも 同じ。
const ADM = { "x-admin-token": "adm" };
for (const mode of ["production", "unset"] as const) {
  test(`[${mode}] X-Debug-Now(時計の 上書き)は 無視される`, async () => {
    const h = makeEnv(mode); await signup(h, "A"); await signup(h, "B");
    const inv = await J(await call(h, "POST", "/v1/invites", { uid: "A", json: {} }));
    // 8日後の 時刻を 送っても 本物の 時刻で 判定される → まだ 期限内 → 受けられる(dev / test なら 期限切れで 404)
    const r = await call(h, "POST", `/v1/invites/${inv.code}/accept`, { uid: "B", now: new Date(Date.now() + 8 * 86_400_000) });
    assert.equal(r.status, 200);
  });

  test(`[${mode}] X-Dev-Uid(dev ログイン)は 効かない`, async () => {
    const h = makeEnv(mode);
    for (const uid of ["sim_user", "bot_testbot", "realFirebaseUid"]) {
      assert.equal((await call(h, "GET", "/v1/me", { headers: { ...ADM, "x-dev-uid": uid } })).status, 401, uid);
      assert.equal((await call(h, "POST", "/v1/me", { headers: { ...ADM, "x-dev-uid": uid }, json: { handle: "x_user", display_name: "x", tags: [], terms_version: "2026-12-01" } })).status, 401, uid);
    }
  });

  test(`[${mode}] /admin/dev/*(testbot)と push-test は 404`, async () => {
    const h = makeEnv(mode); await signup(h, "A");
    for (const path of ["/admin/dev/bot", "/admin/dev/bot/befriend", "/admin/dev/bot/request", "/admin/dev/bot/shoot"]) {
      assert.equal((await call(h, "POST", path, { headers: ADM, json: { to_uid: "A" } })).status, 404, path);
    }
    assert.equal((await call(h, "POST", "/admin/push-test", { headers: ADM, json: { token: "x".repeat(40) } })).status, 404);
    assert.equal((await call(h, "POST", "/v1/dev/push-test", { uid: "A", json: {} })).status, 404);
  });

  test(`[${mode}] 運営の 本物の API(通報の 一覧など)は ADMIN_TOKEN で 使える・ないと 403`, async () => {
    const h = makeEnv(mode);
    assert.equal((await call(h, "GET", "/admin/reports", { headers: ADM })).status, 200);
    assert.equal((await call(h, "GET", "/admin/reports")).status, 403);
    assert.equal((await call(h, "GET", "/admin/reports", { headers: { "x-admin-token": "wrong" } })).status, 403);
  });
}
