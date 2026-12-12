import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J } from "./harness.ts";

const dev = (uid: string, token = "adm") => ({ "x-admin-token": token, "x-dev-uid": uid });
const me = (h: any, headers: any) => call(h, "POST", "/v1/me", { json: { handle: "sim_user", display_name: "シム", tags: [], terms_version: "2026-12-01" }, headers });

test("sim_ / bot_ の テスト用ユーザーは admin トークンで 入れる", async () => {
  const h = makeEnv();
  assert.equal((await me(h, dev("sim_user"))).status, 201);
  const r = await call(h, "GET", "/v1/me", { headers: dev("sim_user") });
  assert.equal(r.status, 200); assert.equal((await J(r)).handle, "sim_user");
});

test("本物の ユーザーの uid(sim_ / bot_ で ない)は 403", async () => {
  const h = makeEnv();
  for (const uid of ["abc123realFirebaseUid", "SIM_user", "xsim_user", "sim_", "sim-user", "real_sim_user"]) {
    assert.equal((await call(h, "GET", "/v1/me", { headers: dev(uid) })).status, 403, uid);
  }
});

test("admin トークンが ちがう / ない と 401", async () => {
  const h = makeEnv();
  assert.equal((await call(h, "GET", "/v1/me", { headers: dev("sim_user", "wrong") })).status, 401);
  assert.equal((await call(h, "GET", "/v1/me", { headers: { "x-dev-uid": "sim_user" } })).status, 401);
});

test("production では X-Dev-Uid は 効かない(ふつうの 認証 → 401)", async () => {
  const p = makeEnv("production");
  assert.equal((await call(p, "GET", "/v1/me", { headers: dev("sim_user") })).status, 401);
  assert.equal((await call(p, "GET", "/v1/me", { headers: dev("realuid") })).status, 401);
});

test("dev ログインの ユーザーも Friend の 規則は 同じ(Friend でない 人の 写真は feed に 出ない)", async () => {
  const h = makeEnv();
  await me(h, dev("sim_user"));
  await call(h, "POST", "/admin/dev/bot", { headers: { "x-admin-token": "adm" } });
  const day = new Date("2026-12-04T10:00:00+09:00");
  await call(h, "POST", "/admin/dev/bot/shoot", { headers: { "x-admin-token": "adm" }, json: { mode: "posted" }, now: day });
  assert.equal((await J(await call(h, "GET", "/v1/feed", { headers: dev("sim_user"), now: day }))).posted.length, 0);
  await call(h, "POST", "/admin/dev/bot/befriend", { headers: { "x-admin-token": "adm" }, json: { to_uid: "sim_user" } });
  assert.equal((await J(await call(h, "GET", "/v1/feed", { headers: dev("sim_user"), now: day }))).posted.length, 1);
});
