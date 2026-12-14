import { test } from "node:test";
import assert from "node:assert/strict";
import { call, J, makeEnv } from "./harness.ts";
import { isSetupChange, SETUP_WINDOW_HOURS } from "../src/routes/me.ts";

// 段階29:はじめての 設定の とちゅうで @ID を 何回 変えても 14日の 数に 入れない(アプリの HandleService.claim(initialSetup:)と 同じ)
const t0 = new Date("2026-12-03T10:00:00+09:00");
const H = 3_600_000, D = 24 * H;
const create = (h: any, uid: string, handle: string, now = t0) =>
  call(h, "POST", "/v1/me", { uid, now, json: { handle, display_name: uid, tags: [], terms_version: "2026-12-01" } });
const patch = (h: any, uid: string, json: any, now: Date) => call(h, "PATCH", "/v1/me", { uid, json, now });
const changedAt = (h: any, uid: string) => (h.db.prepare("SELECT handle_changed_at x FROM users WHERE uid = ?").get(uid) as any).x;

test("設定の とちゅう(setup: true)は 2回 変えても too_soon に ならず、14日の 数も 始めない", async () => {
  const h = makeEnv(); assert.equal((await create(h, "A", "a_first")).status, 201);
  assert.equal((await patch(h, "A", { handle: "a_second", setup: true }, new Date(t0.getTime() + 5 * 60_000))).status, 200);
  assert.equal((await patch(h, "A", { handle: "a_third", setup: true }, new Date(t0.getTime() + 10 * 60_000))).status, 200);
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).handle, "a_third");
  assert.equal(changedAt(h, "A"), null);
  // 設定の あと すぐ 変えられる(1回目の ふつうの 変更)→ そこから 14日
  const after = new Date(t0.getTime() + 2 * H);
  assert.equal((await patch(h, "A", { handle: "a_fourth" }, after)).status, 200);
  assert.ok(changedAt(h, "A"));
  const r = await patch(h, "A", { handle: "a_fifth" }, new Date(after.getTime() + 3 * D));
  assert.equal(r.status, 409); assert.equal((await J(r)).error, "too_soon");
});

test("setup: true でも かぶりは handle_taken ・ 形が わるいと 400(前の @ID は のこる)", async () => {
  const h = makeEnv(); await create(h, "A", "a_first"); await create(h, "B", "b_user");
  const r = await patch(h, "A", { handle: "b_user", setup: true }, new Date(t0.getTime() + 60_000));
  assert.equal(r.status, 409); assert.equal((await J(r)).error, "handle_taken");
  assert.equal((await patch(h, "A", { handle: "X", setup: true }, new Date(t0.getTime() + 60_000))).status, 400);
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).handle, "a_first");
});

test("setup: true を 送っても 抜け道に しない:登録から 24時間 あと ・ もう 変えた 人 は ふつうの 14日", async () => {
  const h = makeEnv(); await create(h, "A", "a_first");
  const late = new Date(t0.getTime() + SETUP_WINDOW_HOURS * H + 60_000);
  assert.equal((await patch(h, "A", { handle: "a_second", setup: true }, late)).status, 200);
  assert.ok(changedAt(h, "A"));                                                  // 24時間 あとは ふつうの 変更として 数える
  const r = await patch(h, "A", { handle: "a_third", setup: true }, new Date(late.getTime() + H));
  assert.equal(r.status, 409); assert.equal((await J(r)).error, "too_soon");    // もう 変えた 人は setup でも 14日
});

test("setup を 送らない 古い アプリは 今までと 同じ(設定の とちゅうでも 2回目は too_soon)", async () => {
  const h = makeEnv(); await create(h, "A", "a_first");
  assert.equal((await patch(h, "A", { handle: "a_second" }, new Date(t0.getTime() + 60_000))).status, 200);
  const r = await patch(h, "A", { handle: "a_third" }, new Date(t0.getTime() + 2 * 60_000));
  assert.equal(r.status, 409); assert.equal((await J(r)).error, "too_soon");
});

test("isSetupChange:setup ・ handle_changed_at ・ 登録からの 時間 で きめる", () => {
  const u = { handle_changed_at: null, created_at: t0.toISOString() };
  assert.equal(isSetupChange(true, u, new Date(t0.getTime() + H)), true);
  assert.equal(isSetupChange(undefined, u, new Date(t0.getTime() + H)), false);
  assert.equal(isSetupChange(false, u, new Date(t0.getTime() + H)), false);
  assert.equal(isSetupChange(true, u, new Date(t0.getTime() + SETUP_WINDOW_HOURS * H)), false);
  assert.equal(isSetupChange(true, u, new Date(t0.getTime() - H)), false);      // 時計が もどった 時も 認めない
  assert.equal(isSetupChange(true, { ...u, handle_changed_at: t0.toISOString() }, new Date(t0.getTime() + H)), false);
  assert.equal(isSetupChange(true, { ...u, created_at: "bad" }, new Date(t0.getTime() + H)), false);
});
