import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, JPEG, jst, makeEnv, signup, type H } from "./harness.ts";
import { setPushSink } from "../src/push.ts";
import { runCron } from "../src/cron.ts";
import type { PushNote } from "../src/apns.ts";

// 段階91:友だちの 投稿の コメント ・ シール ・ チャットで 送る(postRef)。見える 決まりは フィードと 同じ
// (のせた 1枚 ・ 持ち主の 友だち ・ ブロックなし ・ 見る 人の 9:00〜24:00)。見えない 人には 写真の URL を 出さない。

const D = "2026-12-09", D1 = "2026-12-10";
const NOON = jst(D1, "12:00");
let seq = 0;

/** きのう 20:00 に 撮って 今日 10:00 に のせた 1枚 を 直接 置く */
function postedShot(h: H, owner: string, o: { expiresAt?: Date } = {}) {
  const id = `00000000-0000-4000-9100-${String(++seq).padStart(12, "0")}`;
  const full = `shots/${owner}/${id}/full.jpg`;
  h.store.set(full, JPEG);
  h.db.prepare(`INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, tags_json, place_label, state, full_key, opened_at, posted_at, audience, kind)
    VALUES (?,?,?,?,?,?,?,?,?,?,'posted',?,?,?,'friends','photo')`).run(
    id, owner, `c-${id}`, jst(D, "20:00").toISOString(), D, jst(D1, "09:00").toISOString(), jst(D1, "24:00").toISOString(),
    (o.expiresAt ?? new Date(jst(D, "20:00").getTime() + 7 * 86_400_000)).toISOString(), JSON.stringify(["夕焼け"]), "目黒区", full,
    jst(D1, "10:00").toISOString(), jst(D1, "10:00").toISOString());
  return id;
}

async function world() {
  const h = makeEnv();
  for (const u of ["A", "B", "C", "X"]) await signup(h, u, `${u.toLowerCase()}_user`, `${u}さん`);
  befriend(h, "A", "B"); befriend(h, "A", "C"); befriend(h, "B", "X");   // X は A の 友だち でない(B の 友だち)
  return h;
}

function capture() {
  const got: { to: string; kind: string; from?: string; note?: PushNote }[] = [];
  setPushSink((to, kind, _n, from, note) => got.push({ to, kind, from, note }));
  return got;
}

const comment = (h: H, uid: string, shot: string, text: string, n = 1, now = NOON) =>
  call(h, "POST", `/v1/shots/${shot}/comments`, { uid, now, json: { client_id: `cmt-${uid}-${n}-aaaa`, text } });

test("コメント:友だちが 書ける ・ 見える 人 みんなに 見える ・ 持ち主に 通知(題 = 名前 ・ 本文 = コメント ・ 投稿ごと)", async () => {
  const h = await world(); const got = capture();
  const s = postedShot(h, "A");
  const r = await comment(h, "B", s, "  この空すき  ");
  assert.equal(r.status, 201);
  const c1 = (await J(r)).comment;
  assert.equal(c1.text, "この空すき"); assert.equal(c1.author.uid, "B"); assert.equal(c1.author.name, "Bさん"); assert.equal(c1.mine, true);
  const n = got.at(-1)!;
  assert.equal(n.to, "A"); assert.equal(n.kind, "comment"); assert.equal(n.from, "B");
  assert.equal(n.note?.title, "Bさん"); assert.equal(n.note?.body, "コメント「この空すき」");
  assert.equal(n.note?.threadId, `post.${s}`); assert.equal(n.note?.mutable, true);
  assert.equal(n.note?.data?.["lt.name"], "Bさん"); assert.equal(n.note?.data?.shotId, s); assert.equal(n.note?.data?.["lt.kind"], "comment");
  // C(A の 友だち)にも 見える ・ 持ち主も 見える
  const lc = await J(await call(h, "GET", `/v1/shots/${s}/comments`, { uid: "C", now: NOON }));
  assert.equal(lc.count, 1); assert.equal(lc.comments[0].mine, false); assert.equal(lc.comments[0].canDelete, false);
  const la = await J(await call(h, "GET", `/v1/shots/${s}/comments`, { uid: "A", now: NOON }));
  assert.equal(la.comments[0].canDelete, true);                                            // 持ち主は 消せる
  // 持ち主の コメントは 通知しない
  const before = got.length;
  assert.equal((await comment(h, "A", s, "ありがと", 2)).status, 201);
  assert.equal(got.length, before);
  // 二重送信は 1件
  assert.equal((await comment(h, "B", s, "この空すき")).status, 200);
  assert.equal((await J(await call(h, "GET", `/v1/shots/${s}/comments`, { uid: "B", now: NOON }))).count, 2);
});

test("コメント:友だちで ない ・ ブロック ・ 9:00 前 ・ のせて いない 投稿は 404(中身を 出さない)・ 300字まで", async () => {
  const h = await world();
  const s = postedShot(h, "A");
  assert.equal((await comment(h, "X", s, "見えないはず")).status, 404);
  assert.equal((await call(h, "GET", `/v1/shots/${s}/comments`, { uid: "X", now: NOON })).status, 404);
  assert.equal((await call(h, "GET", `/v1/shots/${s}/comments`, { uid: "B", now: jst(D1, "08:59") })).status, 404);
  assert.equal((await comment(h, "B", s, "あ".repeat(301))).status, 400);
  assert.equal((await comment(h, "B", s, "あ".repeat(300))).status, 201);
  assert.equal((await comment(h, "B", s, "   ", 3)).status, 400);
  // ブロックした 人には 見えない ・ ブロックされた 人の コメントも 見えない
  await comment(h, "C", s, "Cのコメント", 4);
  h.db.prepare("INSERT INTO blocks (blocker, blocked, created_at) VALUES ('B', 'C', ?)").run(NOON.toISOString());
  const lb = await J(await call(h, "GET", `/v1/shots/${s}/comments`, { uid: "B", now: NOON }));
  assert.ok(lb.comments.every((x: any) => x.author.uid !== "C"));
  h.db.prepare("INSERT INTO blocks (blocker, blocked, created_at) VALUES ('A', 'B', ?)").run(NOON.toISOString());
  assert.equal((await call(h, "GET", `/v1/shots/${s}/comments`, { uid: "B", now: NOON })).status, 404);
  // 自分だけ に もどした 投稿は 404
  const s2 = postedShot(h, "A");
  h.db.prepare("UPDATE shots SET state = 'private' WHERE id = ?").run(s2);
  assert.equal((await comment(h, "C", s2, "x", 9)).status, 404);
});

test("コメント:消せるのは 書いた 人 と 持ち主 だけ", async () => {
  const h = await world();
  const s = postedShot(h, "A");
  const id = (await J(await comment(h, "B", s, "けして"))).comment.id;
  assert.equal((await call(h, "DELETE", `/v1/shots/${s}/comments/${id}`, { uid: "C", now: NOON })).status, 404);
  assert.equal((await call(h, "DELETE", `/v1/shots/${s}/comments/${id}`, { uid: "A", now: NOON })).status, 204);
  const id2 = (await J(await comment(h, "B", s, "もう一回", 2))).comment.id;
  assert.equal((await call(h, "DELETE", `/v1/shots/${s}/comments/${id2}`, { uid: "B", now: NOON })).status, 204);
  assert.equal((await J(await call(h, "GET", `/v1/shots/${s}/comments`, { uid: "A", now: NOON }))).count, 0);
});

test("シール:1人 1枚(貼りかえ)・ 位置と 角度の 範囲 ・ はじめて 貼った 時 だけ 持ち主に 通知 ・ はがせる ・ フィードに のる", async () => {
  const h = await world(); const got = capture();
  const s = postedShot(h, "A");
  const put = (uid: string, j: any) => call(h, "PUT", `/v1/shots/${s}/stickers/mine`, { uid, now: NOON, json: j });
  assert.equal((await put("B", { kind: "suki", x: 0.3, y: 0.4, rot: -8 })).status, 201);
  assert.equal(got.at(-1)!.kind, "sticker"); assert.equal(got.at(-1)!.note?.body, "あなたの写真にシールを貼りました");
  const n = got.length;
  assert.equal((await put("B", { kind: "tensai", x: 0.6, y: 0.7, rot: 10 })).status, 200);   // 貼りかえ:通知しない
  assert.equal(got.length, n);
  assert.equal((await put("B", { kind: "smile", x: 0.5, y: 0.5, rot: 0 })).status, 400);       // 顔などの 知らない 種類
  assert.equal((await put("B", { kind: "suki", x: 1.5, y: 0.5, rot: 0 })).status, 400);
  assert.equal((await put("B", { kind: "suki", x: 0.5, y: 0.5, rot: 45 })).status, 400);
  assert.equal((await put("X", { kind: "suki", x: 0.5, y: 0.5, rot: 0 })).status, 404);
  const l = await J(await call(h, "GET", `/v1/shots/${s}/stickers`, { uid: "C", now: NOON }));
  assert.equal(l.stickers.length, 1);
  assert.deepEqual([l.stickers[0].kind, l.stickers[0].x, l.stickers[0].y, l.stickers[0].rot, l.stickers[0].author.uid, l.stickers[0].mine], ["tensai", 0.6, 0.7, 10, "B", false]);
  // フィード:コメントの 数 と シール
  await comment(h, "C", s, "いいね");
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "C", now: NOON }));
  const p = f.posted.find((x: any) => x.id === s);
  assert.equal(p.comments, 1); assert.equal(p.stickers.length, 1); assert.equal(p.stickers[0].kind, "tensai");
  // はがす(自分の 1枚 だけ)
  assert.equal((await call(h, "DELETE", `/v1/shots/${s}/stickers/mine`, { uid: "C", now: NOON })).status, 404);
  assert.equal((await call(h, "DELETE", `/v1/shots/${s}/stickers/mine`, { uid: "B", now: NOON })).status, 204);
  assert.equal((await J(await call(h, "GET", `/v1/shots/${s}/stickers`, { uid: "A", now: NOON }))).stickers.length, 0);
});

test("投稿が 消えたら コメント ・ シールも 消える(本人が 消す ・ 7日の cron ・ 退会)", async () => {
  const h = await world();
  const s = postedShot(h, "A"), s2 = postedShot(h, "A", { expiresAt: jst(D1, "11:00") });
  for (const id of [s, s2]) { await comment(h, "B", id, "x", id === s ? 1 : 2); await call(h, "PUT", `/v1/shots/${id}/stickers/mine`, { uid: "B", now: jst(D1, "10:30"), json: { kind: "emoi", x: 0.5, y: 0.5, rot: 0 } }); }
  const count = (t: string) => (h.db.prepare(`SELECT COUNT(*) n FROM ${t}`).get() as any).n;
  assert.equal(count("post_comments"), 1);                // s2 は 10:30 の コメントの 前(12:00)に 期限 → コメントは 404
  assert.equal(count("post_stickers"), 2);
  await runCron(h.env, NOON);                              // s2(期限 11:00)が 消える
  assert.equal(count("post_stickers"), 1);
  assert.equal((await call(h, "DELETE", `/v1/shots/${s}`, { uid: "A", now: NOON })).status, 204);
  assert.equal(count("post_comments"), 0); assert.equal(count("post_stickers"), 0);
  const s3 = postedShot(h, "A");
  await comment(h, "B", s3, "y", 5);
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "B", now: NOON })).status < 300, true);
  assert.equal(count("post_comments"), 0);
});

test("チャットで 送る:両方に 見える 投稿 だけ ・ 受けた 人が 見られなく なったら URL を 出さない(unavailable)", async () => {
  const h = await world(); const got = capture();
  befriend(h, "B", "C");
  const s = postedShot(h, "A");
  const send = (from: string, to: string, n: number, shotId = s) => call(h, "POST", `/v1/dm/${to}`, { uid: from, now: NOON, json: { client_msg_id: `post-${from}-${to}-${n}-aaaa`, body: "", post: { shotId } } });
  // X は A の 友だち でない → B から X へは 送れない(409)
  assert.equal((await send("B", "X", 1)).status, 409);
  // B → C(どちらも A の 友だち)
  const r = await send("B", "C", 2);
  assert.equal(r.status, 201);
  assert.equal((await J(r)).post.ownerUid, "A");
  assert.equal(got.at(-1)!.kind, "dm"); assert.equal(got.at(-1)!.note?.body, "投稿を送りました");
  const m = (await J(await call(h, "GET", "/v1/dm/B", { uid: "C", now: NOON }))).messages[0];
  assert.equal(m.post.shotId, s); assert.equal(m.post.ownerName, "Aさん"); assert.ok(m.post.url.startsWith("https://api.test/m/"));
  assert.equal((await J(await call(h, "GET", "/v1/dm", { uid: "C", now: NOON }))).conversations[0].post, true);
  // C が A と 友だちを やめた → C には 見られない 投稿(URL ・ 持ち主 なし)
  h.db.prepare("DELETE FROM friendships WHERE (uid_a = 'A' AND uid_b = 'C')").run();
  const m2 = (await J(await call(h, "GET", "/v1/dm/B", { uid: "C", now: NOON }))).messages[0];
  assert.deepEqual(m2.post, { shotId: s, unavailable: true });
  // 送る 人に 見えない 投稿は 送れない ・ 本文も 投稿も 無いのは 400
  assert.equal((await send("C", "B", 3)).status, 404);
  assert.equal((await call(h, "POST", "/v1/dm/C", { uid: "B", now: NOON, json: { client_msg_id: "empty-0000-aaaa", body: " " } })).status, 400);
  assert.equal((await call(h, "POST", "/v1/dm/C", { uid: "B", now: NOON, json: { client_msg_id: "extra-0000-aaaa", body: "", post: { shotId: s, ownerUid: "A" } } })).status, 400);   // strict
});

test("送信取り消し:送った 人 だけ ・ 本文 ・ 写真 ・ 投稿を 消して 印を のこす ・ 前に 読んだ 端末にも unsent で 伝わる ・ 一覧は 取り消しの 行", async () => {
  const h = await world();
  const m1 = (await J(await call(h, "POST", "/v1/dm/B", { uid: "A", now: NOON, json: { client_msg_id: "uns-0001-aaaa", body: "まちがえた" } }))).id;
  const first = await J(await call(h, "GET", "/v1/dm/A", { uid: "B", now: NOON }));
  assert.equal(first.messages[0].body, "まちがえた");
  const cursor = first.messages.at(-1).createdAt;
  assert.equal((await call(h, "DELETE", `/v1/dm/messages/${m1}`, { uid: "B", now: NOON })).status, 404);      // 受けた 人は 取り消せない
  assert.equal((await call(h, "DELETE", `/v1/dm/messages/${m1}`, { uid: "A", now: NOON })).status, 204);
  assert.equal((await call(h, "DELETE", `/v1/dm/messages/${m1}`, { uid: "A", now: NOON })).status, 404);      // 2回目
  const row = h.db.prepare("SELECT body, unsent_at FROM messages WHERE id = ?").get(m1) as any;
  assert.equal(row.body, ""); assert.ok(row.unsent_at);
  // 前に 読んだ 所から(after)でも 取り消しが 来る
  const inc = await J(await call(h, "GET", "/v1/dm/A", { uid: "B", now: NOON, }).then(async (r) => r) );
  assert.deepEqual(inc.unsent.map((u: any) => [u.id, u.from]), [[m1, "them"]]);
  const inc2 = await J(await call(h, "GET", `/v1/dm/A?after=${encodeURIComponent(cursor)}`, { uid: "B", now: NOON }));
  assert.equal(inc2.messages.length, 0); assert.equal(inc2.unsent[0].id, m1);
  const full = await J(await call(h, "GET", "/v1/dm/B", { uid: "A", now: NOON }));
  assert.deepEqual([full.messages[0].unsent, full.messages[0].body, full.messages[0].from], [true, "", "me"]);
  const list = await J(await call(h, "GET", "/v1/dm", { uid: "B", now: NOON }));
  assert.equal(list.conversations[0].unsent, true); assert.equal(list.conversations[0].preview, "");
});
