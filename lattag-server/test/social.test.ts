import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, jst, makeEnv, signup } from "./harness.ts";
import { runCron } from "../src/cron.ts";
import { LIMITS } from "../src/limits.ts";

const D1 = "2026-12-01";
const msg = (n: number) => ({ client_msg_id: `msg-${n}-aaaaaaaa`, body: `こんにちは${n}` });

test("requests: double request is one; mutual requests become friends at once; decline is silent", async () => {
  const h = makeEnv(); for (const u of ["a", "b", "c"]) await signup(h, u);
  assert.equal((await call(h, "POST", "/v1/friend-requests", { uid: "a", json: { to_uid: "b" } })).status, 201);
  await call(h, "POST", "/v1/friend-requests", { uid: "a", json: { to_uid: "b" } });
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM friend_requests").get() as any).n, 1);
  assert.deepEqual(h.pushes.map((p) => p.kind), ["request"]);
  // おたがいに 申請 → その 場で Friend
  const r = await J(await call(h, "POST", "/v1/friend-requests", { uid: "b", json: { to_uid: "a" } }));
  assert.equal(r.status, "friends");
  assert.equal((await J(await call(h, "GET", "/v1/users/a", { uid: "b" }))).relation, "friend");
  // けす:相手には 知らせない
  await call(h, "POST", "/v1/friend-requests", { uid: "c", json: { to_uid: "a" } });
  const before = h.pushes.length;
  const list = await J(await call(h, "GET", "/v1/friend-requests?box=in", { uid: "a" }));
  assert.equal(list.requests.length, 1);
  assert.equal((await call(h, "POST", `/v1/friend-requests/${list.requests[0].id}/decline`, { uid: "a" })).status, 200);
  assert.equal(h.pushes.length, before);
  // けされたあと もう一度 申請は できる
  assert.equal((await call(h, "POST", "/v1/friend-requests", { uid: "c", json: { to_uid: "a" } })).status, 201);
});

test("requests: accept makes friends and notifies the requester; friends list has no total; unfriend is silent", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  await call(h, "POST", "/v1/friend-requests", { uid: "a", json: { to_uid: "b" } });
  const id = (await J(await call(h, "GET", "/v1/friend-requests?box=in", { uid: "b" }))).requests[0].id;
  await call(h, "POST", `/v1/friend-requests/${id}/accept`, { uid: "b" });
  assert.deepEqual(h.pushes.at(-1), { to: "a", kind: "accepted", name: "b" });
  const fr = await J(await call(h, "GET", "/v1/friends", { uid: "a" }));
  assert.equal(fr.friends.length, 1); assert.equal("total" in fr || "count" in fr, false);
  const n = h.pushes.length;
  assert.equal((await call(h, "DELETE", "/v1/friends/b", { uid: "a" })).status, 204);
  assert.equal(h.pushes.length, n);
});

test("by-handle is exact match only", async () => {
  const h = makeEnv(); await signup(h, "a"); await signup(h, "b", "yoko_1118");
  assert.equal((await call(h, "GET", "/v1/users/by-handle/yoko_1118", { uid: "a" })).status, 200);
  assert.equal((await call(h, "GET", "/v1/users/by-handle/yoko", { uid: "a" })).status, 404);
  assert.equal((await call(h, "GET", "/v1/users/by-handle/yoko_111", { uid: "a" })).status, 404);
});

test("invites: link works without login (name, handle, avatar, kind only), accepting sends a request (stage 79); expired/revoked/self fail", async () => {
  const h = makeEnv(); await signup(h, "a"); await signup(h, "b");
  const inv = await J(await call(h, "POST", "/v1/invites", { uid: "a", now: jst(D1, "10:00") }));
  assert.match(inv.url, /^https:\/\/lattag\.test\/i\/[A-Za-z0-9]{12}$/);
  const page = await J(await call(h, "GET", `/v1/invites/${inv.code}`, { now: jst(D1, "10:01") }));
  assert.deepEqual(Object.keys(page).sort(), ["avatarUrl", "handle", "kind", "name"]);                                  // タグは 友だち前に 見せない
  assert.equal((await call(h, "POST", `/v1/invites/${inv.code}/accept`, { uid: "a", now: jst(D1, "10:02") })).status, 404);     // 自分自身
  assert.deepEqual(await J(await call(h, "POST", `/v1/invites/${inv.code}/accept`, { uid: "b", now: jst(D1, "10:02") })), { status: "requested" });
  assert.equal(h.pushes.at(-1)?.kind, "request");                                                                         // 段階79:リンクも 申請(招待した 人が 承認)
  assert.equal((await call(h, "GET", `/v1/invites/${inv.code}`, { now: jst("2026-12-09", "10:00") })).status, 404);         // 7日で 切れる
});

test("dm: only friends; sender cannot be sent by the client; third parties read nothing; limits on body", async () => {
  const h = makeEnv(); for (const u of ["a", "b", "c"]) await signup(h, u);
  befriend(h, "a", "b");
  assert.equal((await call(h, "POST", "/v1/dm/c", { uid: "a", json: msg(1) })).status, 404);                            // Friend でない
  assert.equal((await call(h, "POST", "/v1/dm/b", { uid: "a", json: { ...msg(2), sender: "c" } })).status, 400);        // なりすまし
  assert.equal((await call(h, "POST", "/v1/dm/b", { uid: "a", json: { ...msg(2), sender_uid: "c" } })).status, 400);
  assert.equal((await call(h, "POST", "/v1/dm/b", { uid: "a", json: { client_msg_id: "msg-3-aaaaaaaa", body: "   " } })).status, 400);
  assert.equal((await call(h, "POST", "/v1/dm/b", { uid: "a", json: { client_msg_id: "msg-4-aaaaaaaa", body: "あ".repeat(501) } })).status, 400);
  assert.equal((await call(h, "POST", "/v1/dm/b", { uid: "a", json: { client_msg_id: "msg-5-aaaaaaaa", body: "あ".repeat(500) } })).status, 201);
  const ok = await call(h, "POST", "/v1/dm/b", { uid: "a", json: msg(6) });
  assert.equal(ok.status, 201);
  const dup = await call(h, "POST", "/v1/dm/b", { uid: "a", json: msg(6) });                                              // 二重送信
  assert.equal((await J(dup)).id, (await J(ok)).id);
  // b は 読める。送り主は サーバーが 決めた uid(a) → b から見て "them"
  const read = await J(await call(h, "GET", "/v1/dm/a", { uid: "b" }));
  assert.equal(read.messages.length, 2); assert.equal(read.messages[0].from, "them");
  // 3台目 c は a-b の 会話を どうやっても 読めない
  assert.equal((await call(h, "GET", "/v1/dm/a", { uid: "c" })).status, 404);                                            // c は a と Friend でなくても プロフィールは 見える → 空
  assert.equal((await call(h, "GET", "/v1/dm/b", { uid: "c" })).status === 404 || (await J(await call(h, "GET", "/v1/dm/b", { uid: "c" }))).messages.length === 0, true);
  const list = await J(await call(h, "GET", "/v1/dm", { uid: "c" }));
  assert.equal(list.conversations.length, 0);
  // 通知に 本文は 入らない
  assert.ok(h.pushes.every((p) => p.kind === "dm" ? p.name === "a" : true));
});

test("dm: push text never contains the message body", async () => {
  const { PUSH_TEXT } = await import("../src/push.ts");
  const t = PUSH_TEXT.dm("れな");
  assert.equal(t.body, "れなからメッセージ");                                                                    // 文字列表(copy.ja.json)・つめて書く(F-Z-05)
});

test("dm: 7 days + 1 minute later cron deletes it and reads no longer show it; unfriend/block remove both sides", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  befriend(h, "a", "b");
  await call(h, "POST", "/v1/dm/b", { uid: "a", now: jst(D1, "10:00"), json: msg(1) });
  const later = new Date(jst(D1, "10:00").getTime() + 7 * 86_400_000 + 60_000);
  assert.equal((await J(await call(h, "GET", "/v1/dm/a", { uid: "b", now: later }))).messages.length, 0);
  const out = await runCron(h.env, later);
  assert.equal(out.messages, 1);
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM messages").get() as any).n, 0);
  await call(h, "POST", "/v1/dm/b", { uid: "a", now: jst(D1, "11:00"), json: msg(2) });
  await call(h, "DELETE", "/v1/friends/b", { uid: "a" });
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM messages").get() as any).n, 0);                                    // Friend を やめたら 両方から 消える
  befriend(h, "a", "b");
  await call(h, "POST", "/v1/dm/b", { uid: "b", now: jst(D1, "12:00"), json: msg(3) });
  await call(h, "POST", "/v1/dm/a", { uid: "b", now: jst(D1, "12:00"), json: msg(3) });
  await call(h, "POST", "/v1/blocks", { uid: "b", json: { uid: "a" } });
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM messages").get() as any).n, 0);
  assert.equal((await call(h, "POST", "/v1/dm/a", { uid: "b", json: msg(9) })).status, 404);                            // ブロック関係は 送れない
});

test("dm: sender can delete own message; others cannot", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  befriend(h, "a", "b");
  const id = (await J(await call(h, "POST", "/v1/dm/b", { uid: "a", json: msg(1) }))).id;
  assert.equal((await call(h, "DELETE", `/v1/dm/messages/${id}`, { uid: "b" })).status, 404);
  assert.equal((await call(h, "DELETE", `/v1/dm/messages/${id}`, { uid: "a" })).status, 204);
});

test("rate limits: friend requests 30/day; dm 20/minute", async () => {
  const h = makeEnv(); await signup(h, "a");
  for (let i = 0; i < LIMITS.request.max + 1; i++) await signup(h, `u${i}`);
  let last = 0;
  for (let i = 0; i < LIMITS.request.max + 1; i++) last = (await call(h, "POST", "/v1/friend-requests", { uid: "a", now: jst(D1, "10:00"), json: { to_uid: `u${i}` } })).status;
  assert.equal(last, 429);
  const h2 = makeEnv(); await signup(h2, "a"); await signup(h2, "b"); befriend(h2, "a", "b");
  let st = 0;
  for (let i = 0; i < LIMITS.dmMinute.max + 1; i++) st = (await call(h2, "POST", "/v1/dm/b", { uid: "a", now: jst(D1, "10:00"), json: msg(i) })).status;
  assert.equal(st, 429);
});

test("reports: valid reason only; reporter stops seeing the user; admin API needs the token", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  assert.equal((await call(h, "POST", "/v1/reports", { uid: "a", json: { target_type: "user", target_id: "b", reason: "whatever" } })).status, 400);
  assert.equal((await call(h, "POST", "/v1/reports", { uid: "a", json: { target_type: "user", target_id: "b", reason: "spam", note: "x".repeat(201) } })).status, 400);
  assert.equal((await call(h, "POST", "/v1/reports", { uid: "a", json: { target_type: "user", target_id: "b", reason: "bullying" } })).status, 201);
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM mutes WHERE muter = 'a' AND muted = 'b'").get() as any).n, 1);
  assert.equal((await call(h, "GET", "/admin/reports")).status, 403);
  const list = await J(await call(h, "GET", "/admin/reports?status=open", { headers: { "x-admin-token": "adm" } }));
  assert.equal(list.reports.length, 1);
  assert.equal((await call(h, "POST", "/admin/users/b/ban", { headers: { "x-admin-token": "adm" } })).status, 200);
  assert.equal((await call(h, "GET", "/v1/me", { uid: "b" })).status, 403);
});

test("migration: only mutual claims become friends; one ck id cannot belong to two accounts", async () => {
  const h = makeEnv(); for (const u of ["a", "b", "c"]) await signup(h, u);
  assert.equal((await call(h, "POST", "/v1/migrate/ck-link", { uid: "a", json: { ck_user_id: "_ckA" } })).status, 200);
  assert.equal((await call(h, "POST", "/v1/migrate/ck-link", { uid: "b", json: { ck_user_id: "_ckA" } })).status, 409);
  await call(h, "POST", "/v1/migrate/ck-link", { uid: "b", json: { ck_user_id: "_ckB" } });
  await call(h, "POST", "/v1/migrate/ck-link", { uid: "c", json: { ck_user_id: "_ckC" } });
  await call(h, "POST", "/v1/migrate/ck-friends", { uid: "a", json: { other_ck_user_ids: ["_ckB", "_ckC"] } });      // 片方だけ
  const fr = async (u: string) => (await J(await call(h, "GET", "/v1/friends", { uid: u }))).friends.length;
  assert.equal(await fr("a"), 0);
  await call(h, "POST", "/v1/migrate/ck-friends", { uid: "b", json: { other_ck_user_ids: ["_ckA"] } });              // おたがい → 成立
  assert.equal(await fr("a"), 1); assert.equal(await fr("b"), 1); assert.equal(await fr("c"), 0);
  assert.equal((await call(h, "POST", "/v1/migrate/ck-friends", { uid: "a", json: { other_ck_user_ids: Array.from({ length: 501 }, (_, i) => `_ck${i}`) } })).status, 400);
});

test("profile card exposes only name, handle, avatar, tags, relation (no email / contact)", async () => {
  const h = makeEnv(); await signup(h, "a"); await signup(h, "b");
  const u = await J(await call(h, "GET", "/v1/users/b", { uid: "a" }));
  for (const k of Object.keys(u)) assert.ok(["uid", "handle", "name", "avatarUrl", "tags", "relation", "since", "mutual", "pins", "nameEmoji", "coverUrl", "coverTakenAt", "stats", "avatarDate"].includes(k), k);   // v161:カバー・名前の 絵文字(見せて よい 項目)。stats は Friend だけ
});

test("security: logs contain no tokens or message bodies", async () => {
  const lines: string[] = []; const orig = console.log; console.log = (...a: any[]) => lines.push(a.join(" "));
  try {
    const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u); befriend(h, "a", "b");
    await call(h, "POST", "/v1/dm/b", { uid: "a", json: msg(1) });
    await call(h, "DELETE", "/v1/me", { uid: "a" });
  } finally { console.log = orig; }
  assert.ok(lines.every((l) => !l.includes("こんにちは") && !l.includes("tok_") && !l.includes("Bearer")));
});
