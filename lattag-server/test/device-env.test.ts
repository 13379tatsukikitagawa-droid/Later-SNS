import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, signup } from "./harness.ts";
import { healDeviceEnv } from "../src/push.ts";

test("申告と ちがう 宛先で 通ったら 端末の env を 直す・同じなら 何もしない", async () => {
  const h = makeEnv(); await signup(h, "A");
  const tok = "d".repeat(64);
  await call(h, "POST", "/v1/devices", { uid: "A", json: { token: tok, env: "production" } });
  const env = () => (h.db.prepare("SELECT env FROM devices WHERE uid = 'A' AND token = ?").get(tok) as any).env;
  assert.equal(await healDeviceEnv(h.env, "A", tok, "production", "production"), false); assert.equal(env(), "production");
  assert.equal(await healDeviceEnv(h.env, "A", tok, "production", "development"), true); assert.equal(env(), "development");   // Xcode の Release(開発用の トークン)
});

test("端末の env は development / production だけ", async () => {
  const h = makeEnv(); await signup(h, "A");
  assert.equal((await call(h, "POST", "/v1/devices", { uid: "A", json: { token: "e".repeat(64), env: "sandbox" } })).status, 400);
});
