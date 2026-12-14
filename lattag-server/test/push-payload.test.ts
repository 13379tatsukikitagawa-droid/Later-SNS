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

// 段階91:人から 来る 通知は ぜんぶ 同じ 形(題 = 相手の 名前 ・ 本文 ・ mutable-content ・ 拡張が 読む lt.*)
import { befriend, jst, shoot } from "./harness.ts";
import { sendFriendPush, friendPushExtra, FRIEND_PUSH_BODY, friendThreadId, type PushKind as PK } from "../src/push.ts";
import type { PushNote } from "../src/apns.ts";

function grab() {
  const got: { to: string; kind: string; from?: string; note?: PushNote }[] = [];
  setPushSink((to, kind, _n, from, note) => got.push({ to, kind, from, note }));
  return got;
}

test("段階91:人の 通知(9種)は 題 = 名前 ・ mutable-content ・ thread-id ・ lt.kind / lt.from / lt.name / lt.thread、content-available なし", async () => {
  const h = makeEnv(); await signup(h, "a", "a_user", "あおい"); await signup(h, "b");
  h.db.prepare("UPDATE users SET avatar_key = 'avatars/a/1.jpg' WHERE uid = 'a'").run();
  const now = new Date("2026-09-02T03:00:00.000Z");
  const kinds: PK[] = ["request", "accepted", "invite_accepted", "dm", "follow", "trip_invite", "post", "comment"];
  for (const kind of kinds) {
    const from = { uid: "a", display_name: "あおい", avatar_key: "avatars/a/1.jpg" } as any;
    const ex = await friendPushExtra(h.env, from, { kind, fromUid: "a", ...(kind === "comment" ? { body: "いいね", data: { shotId: "S1" } } : {}) }, now);
    const p: any = apnsPayload({ ...ex.text!, kind, fromUid: "a", threadId: ex.threadId, mutable: ex.mutable, data: ex.data });
    assert.equal(p.aps.alert.title, "あおい", kind);
    assert.equal(p.aps.alert.body, kind === "comment" ? "いいね" : FRIEND_PUSH_BODY[kind](), kind);
    assert.equal(p.aps["mutable-content"], 1, kind);
    assert.equal(p.aps["content-available"], undefined, kind);
    assert.equal(p.aps["thread-id"], friendThreadId(kind, "a"), kind);
    assert.equal(p["lt.kind"], kind); assert.equal(p["lt.from"], "a"); assert.equal(p["lt.name"], "あおい"); assert.equal(p["lt.thread"], p.aps["thread-id"]);
    assert.match(p["lt.avatar"], /^http.*\/m\/.+\?e=\d+&s=/, kind);
    assert.ok(Number(new URL(p["lt.avatar"]).searchParams.get("e")) * 1000 - now.getTime() <= 3_600_000, "顔の URL は 1時間まで");
    assert.equal(p.kind, kind); assert.equal(p.fromUid, "a");
    if (kind === "dm") { assert.equal(p.senderName, "あおい"); assert.equal(p.senderAvatar, p["lt.avatar"]); }     // 古い アプリ(段階82)
    else assert.equal(p.senderName, undefined);
    if (kind === "comment") assert.equal(p.shotId, "S1");
  }
  assert.equal(friendThreadId("dm", "a"), "dm.a");
  const noFace = await friendPushExtra(h.env, { uid: "b", display_name: "B", avatar_key: null } as any, { kind: "post", fromUid: "b", group: "  夏の旅  " }, now);
  assert.equal(noFace.data!["lt.avatar"], undefined, "アイコンが 無い 人は 顔の URL なし(端末が 頭文字を 描く)");
  assert.equal(noFace.data!["lt.group"], "夏の旅");
  const long = await friendPushExtra(h.env, null, { kind: "comment", fromUid: "x", body: "あ".repeat(500) }, now);
  assert.equal(Array.from(long.text!.body).length, 200);
});

test("段階91:sendFriendPush は ブロック ・ ミュート(投稿 系)・ 自分 ・ 設定オフ では 送らない", async () => {
  const h = makeEnv(); await signup(h, "a"); await signup(h, "b"); befriend(h, "a", "b");
  const got = grab();
  const c: any = { env: h.env, get: () => new Date("2026-09-02T03:00:00.000Z") };
  await sendFriendPush(c, "b", { kind: "comment", fromUid: "a", body: "すてき", data: { shotId: "S" } });
  assert.equal(got.length, 1); assert.equal(got[0].note?.title, "a"); assert.equal(got[0].note?.body, "すてき"); assert.equal(got[0].note?.data?.shotId, "S");
  await sendFriendPush(c, "a", { kind: "comment", fromUid: "a" });
  assert.equal(got.length, 1, "自分には 送らない");
  h.db.prepare("INSERT INTO mutes (muter, muted, created_at) VALUES ('b','a','x')").run();
  await sendFriendPush(c, "b", { kind: "comment", fromUid: "a" });
  assert.equal(got.length, 1, "ミュートした 相手の コメントは 送らない");
  await sendFriendPush(c, "b", { kind: "dm", fromUid: "a", body: "やあ" });
  assert.equal(got.length, 2, "DM は ミュートで 止めない");
  h.db.prepare("DELETE FROM mutes").run();
  h.db.prepare("INSERT INTO blocks (blocker, blocked, created_at) VALUES ('b','a','x')").run();
  await sendFriendPush(c, "b", { kind: "comment", fromUid: "a" });
  assert.equal(got.length, 2, "ブロック");
  h.db.prepare("DELETE FROM blocks").run();
  await call(h, "PUT", "/v1/prefs", { uid: "b", json: { friend_post: false } });
  await sendFriendPush(c, "b", { kind: "comment", fromUid: "a" });
  assert.equal(got.length, 2, "設定の「友だちの投稿」オフ");
});

test("段階91 ・ S117F:友だちが のせた → 友だちに「First Takeを投稿しました」(1回目 だけ ・ 写真の URL は 入れない ・ 夜の 人には 送らない)", async () => {
  const h = makeEnv(); await signup(h, "a", "a_user", "あおい"); await signup(h, "b"); await signup(h, "c"); await signup(h, "d");
  befriend(h, "a", "b"); befriend(h, "a", "c");
  h.db.prepare("UPDATE users SET tz = 'Europe/London' WHERE uid = 'c'").run();          // c は 夜(JST 10:05 = ロンドン 2:05)
  const s = await shoot(h, "a", 1, jst("2026-09-01", "12:00"));
  assert.equal(s.status, 201);
  assert.equal((await shoot(h, "a", 2, jst("2026-09-02", "09:30"))).status, 201);              // きょう 1枚 撮ると きのうの 1枚が ひらく
  const open = await J(await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst("2026-09-02", "10:00"), json: {} }));
  assert.equal(open.opened?.id, s.id);
  const got = grab();
  const r = await call(h, "POST", `/v1/shots/${s.id}/post`, { uid: "a", now: jst("2026-09-02", "10:05"), json: {} });
  assert.equal(r.status, 200);
  assert.deepEqual(got.map((g) => g.to), ["b"], "友だち だけ ・ 夜の 人には 送らない");
  const n = got[0].note!;
  assert.equal(n.kind, "post"); assert.equal(n.title, "あおい"); assert.equal(n.body, "First Takeを投稿しました"); assert.equal(n.mutable, true);
  assert.equal(n.data?.shotId, s.id); assert.equal(n.data?.["lt.kind"], "post");
  assert.ok(!JSON.stringify(n).includes("shots/"), "写真の キー ・ URL を 入れない");
  await call(h, "POST", `/v1/shots/${s.id}/unpost`, { uid: "a", now: jst("2026-09-02", "10:06"), json: {} });
  await call(h, "POST", `/v1/shots/${s.id}/post`, { uid: "a", now: jst("2026-09-02", "10:07"), json: {} });
  assert.equal(got.length, 1, "のせ直しでは 鳴らさない");
});
