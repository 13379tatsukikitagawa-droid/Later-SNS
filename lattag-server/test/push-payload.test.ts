import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, signup, J } from "./harness.ts";
import { apnsPayload, APNS_TIMEOUT_MS } from "../src/apns.ts";
import { setPushSink, notifyLater, pushErrorLine } from "../src/push.ts";

test("F-F-09:申請・承認・招待・DM の 通知は 相手の uid と thread-id を 持ち、content-available が ない", () => {
  for (const kind of ["request", "accepted", "invite_accepted", "dm", "follow"]) {
    const p: any = apnsPayload({ title: "Lattag", body: "x", kind, fromUid: "U1" });
    assert.equal(p.fromUid, "U1");
    assert.equal(p.kind, kind);
    assert.equal(p.aps["content-available"], undefined, kind);
    assert.equal(typeof p.aps["thread-id"], "string", kind);
  }
  assert.equal((apnsPayload({ title: "t", body: "b", kind: "invite_accepted", fromUid: "U" }) as any).aps["thread-id"], "accepted");   // 友だちに なった は 1つに まとめる
  assert.equal((apnsPayload({ title: "t", body: "b", kind: "test" }) as any).fromUid, undefined);
  assert.ok(APNS_TIMEOUT_MS > 0 && APNS_TIMEOUT_MS <= 10_000);
});

test("F-F-09:申請・承認・招待の 通知に 送った 人の uid が 入る", async () => {
  const h = makeEnv(); await signup(h, "a"); await signup(h, "b");
  const got: { to: string; kind: string; from?: string }[] = [];
  setPushSink((to, kind, _n, from) => got.push({ to, kind, from }));
  await call(h, "POST", "/v1/friend-requests", { uid: "a", json: { to_uid: "b" } });
  assert.deepEqual(got.at(-1), { to: "b", kind: "request", from: "a" });
  const list = await J(await call(h, "GET", "/v1/friend-requests", { uid: "b" }));
  await call(h, "POST", `/v1/friend-requests/${list.requests[0].id}/accept`, { uid: "b" });
  assert.deepEqual(got.at(-1), { to: "a", kind: "accepted", from: "b" });
});

test("F-D-17:Worker では 通知を waitUntil に 回し、返事を 待たせない", async () => {
  const h = makeEnv(); await signup(h, "a");
  let release!: () => void;
  const gate = new Promise<void>((r) => { release = r; });
  setPushSink(() => {});
  const waited: Promise<unknown>[] = [];
  const c: any = { env: h.env, executionCtx: { waitUntil: (p: Promise<unknown>) => waited.push(p) } };
  // 名前を 読む DB を 止めて、通知が 終わらない ように する
  const slowEnv: any = { ...h.env, DB: { prepare: () => { const o: any = { bind: () => o, first: async () => { await gate; return null; }, all: async () => { await gate; return { results: [] }; }, run: async () => ({}) }; return o; } } };
  c.env = slowEnv;
  await notifyLater(c, "b", "request", "a");                             // 通知が 終わって いなくても すぐ 返る
  assert.equal(waited.length, 1);
  release(); await Promise.all(waited);
});

test("通知の しっぱいは 1行 のこし(種類と 短い 理由 だけ)、notifyLater は 落ちない", async () => {
  const h = makeEnv(); await signup(h, "a");
  setPushSink(() => { throw new Error("boom device=abc"); });
  const lines: string[] = [];
  const orig = console.error;
  console.error = (s: string) => { lines.push(String(s)); };
  try { await notifyLater({ env: h.env } as any, "b", "request", "a"); }
  finally { console.error = orig; }
  assert.equal(lines.length, 1);
  const j = JSON.parse(lines[0]);
  assert.deepEqual(Object.keys(j).sort(), ["err", "kind", "msg", "r"]);
  assert.equal(j.r, "push_err"); assert.equal(j.kind, "request"); assert.equal(j.err, "Error");
  assert.ok(!lines[0].includes("\"to\"") && !lines[0].includes("token"));
  const long = JSON.parse(pushErrorLine("dm", new Error("x".repeat(500))));
  assert.equal(long.msg.length, 120);
  const t = JSON.parse(pushErrorLine("dm", Object.assign(new Error("t"), { name: "TimeoutError" })));
  assert.equal(t.err, "TimeoutError");
});
