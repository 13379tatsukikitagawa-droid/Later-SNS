import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, JPEG, jst, makeEnv, signup, type H } from "./harness.ts";
import { setPushSink } from "../src/push.ts";
import { runCron } from "../src/cron.ts";
import type { PushNote } from "../src/apns.ts";
import { decoPayload } from "../src/routes/post_decos.ts";

// 段階109:デコる(友だちの のせた 写真に スタンプ ・ ひとこと ・ ペン)。見える 決まりは コメントと 同じ。
// 1人 3つ / 写真 ・ 写真ごと 30。消せるのは 貼った 人 と 持ち主。投稿が 消えたら デコも 消える。

const D = "2026-12-09", D1 = "2026-12-10";
const NOON = jst(D1, "12:00");
let seq = 0;

function postedShot(h: H, owner: string, o: { expiresAt?: Date } = {}) {
  const id = `00000000-0000-4000-9109-${String(++seq).padStart(12, "0")}`;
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
  befriend(h, "A", "B"); befriend(h, "A", "C"); befriend(h, "B", "X");
  return h;
}

const stamp = (id = "heart", o: Record<string, number> = {}) => ({ kind: "stamp", payload: { id, color: "pink" }, x: 0.5, y: 0.4, scale: 1, rot: -6, ...o });
let cid = 0;
const deco = (h: H, uid: string, shot: string, decos: unknown[], now = NOON, client = `deco-${uid}-${++cid}-aaaa`) =>
  call(h, "POST", `/v1/shots/${shot}/decos`, { uid, now, json: { client_id: client, decos } });

test("デコ:友だちが 貼れる ・ 見える 人 みんなと フィードに のる ・ 持ち主に 通知(題 = 名前 ・ 本文 = デコりました)", async () => {
  const h = makeEnv(); for (const u of ["A", "B", "C"]) await signup(h, u, `${u.toLowerCase()}_user`, `${u}さん`); befriend(h, "A", "B"); befriend(h, "A", "C");
  const got: { to: string; kind: string; note?: PushNote }[] = [];
  setPushSink((to, kind, _n, _f, note) => got.push({ to, kind, note }));
  const s = postedShot(h, "A");
  const r = await deco(h, "B", s, [stamp("saiko"), { kind: "text", payload: { text: " この空すき ", style: "pen", color: "white" }, x: 0.2, y: 0.8, scale: 1.2, rot: 4 }]);
  assert.equal(r.status, 201);
  const list = (await J(r)).decos;
  assert.equal(list.length, 2);
  assert.equal(list[1].payload.text, "この空すき"); assert.equal(list[0].author.name, "Bさん"); assert.equal(list[0].mine, true); assert.equal(list[0].canDelete, true);
  const n = got.at(-1)!;
  assert.equal(n.to, "A"); assert.equal(n.kind, "deco"); assert.equal(n.note?.title, "Bさん"); assert.equal(n.note?.body, "あなたの写真をデコりました");
  assert.equal(n.note?.threadId, `post.${s}`); assert.equal(n.note?.data?.shotId, s);
  // C の フィードにも のる(mine = false ・ 消せない)
  const p = (await J(await call(h, "GET", "/v1/feed", { uid: "C", now: NOON }))).posted.find((x: any) => x.id === s);
  assert.equal(p.decos.length, 2); assert.equal(p.decos[0].mine, false); assert.equal(p.decos[0].canDelete, false);
  // 持ち主は GET で 見えて 消せる
  const la = await J(await call(h, "GET", `/v1/shots/${s}/decos`, { uid: "A", now: NOON }));
  assert.equal(la.decos[0].canDelete, true);
  // デコの 無い 写真は キーを 付けない(今の 返事を 変えない)
  const s2 = postedShot(h, "A");
  const p2 = (await J(await call(h, "GET", "/v1/feed", { uid: "C", now: NOON }))).posted.find((x: any) => x.id === s2);
  assert.equal("decos" in p2, false);
});

test("デコ:友だちで ない ・ 9:00 前 ・ のせて いない ・ 持ち主 自身 は 貼れない", async () => {
  const h = await world();
  const s = postedShot(h, "A");
  assert.equal((await deco(h, "X", s, [stamp()])).status, 404);
  assert.equal((await deco(h, "B", s, [stamp()], jst(D1, "08:59"))).status, 404);
  assert.equal((await deco(h, "A", s, [stamp()])).status, 403);
  assert.equal((await call(h, "GET", `/v1/shots/${s}/decos`, { uid: "X", now: NOON })).status, 404);
  const s2 = postedShot(h, "A");
  h.db.prepare("UPDATE shots SET state = 'opened' WHERE id = ?").run(s2);
  assert.equal((await deco(h, "B", s2, [stamp()])).status, 404);
});

test("デコ:1人 3つ ・ 写真ごと 30 ・ 二重送信は 1回", async () => {
  const h = makeEnv();
  const people = Array.from({ length: 12 }, (_, i) => `P${i}`);
  await signup(h, "A", "a_user", "Aさん");
  for (const u of people) { await signup(h, u, `${u.toLowerCase()}_user`, `${u}さん`); befriend(h, "A", u); }
  const s = postedShot(h, "A");
  assert.equal((await deco(h, "P0", s, [stamp(), stamp(), stamp(), stamp()])).status, 400);      // 1回に 4つは 形の 時点で だめ
  assert.equal((await deco(h, "P0", s, [stamp(), stamp()], NOON, "same-client-01")).status, 201);
  assert.equal((await deco(h, "P0", s, [stamp(), stamp()], NOON, "same-client-01")).status, 200);   // 二重送信
  const over = await deco(h, "P0", s, [stamp(), stamp()]);
  assert.equal(over.status, 409);
  const ob = await J(over);
  assert.equal(ob.error, "deco_limit"); assert.equal(ob.mineLeft, 1);
  assert.equal((await deco(h, "P0", s, [stamp()])).status, 201);
  for (const u of people.slice(1, 10)) assert.equal((await deco(h, u, s, [stamp(), stamp(), stamp()])).status, 201);   // 3 + 27 = 30
  const full = await deco(h, "P10", s, [stamp()]);
  assert.equal(full.status, 409); assert.equal((await J(full)).totalLeft, 0);
  assert.equal(((h.db.prepare("SELECT COUNT(*) n FROM post_decos WHERE shot_id = ?").get(s)) as any).n, 30);
});

test("デコ:中身は 決まった 形 だけ(スタンプの 名前 ・ 20字 ・ 1行 ・ 数の はんい ・ ペンの 点)", async () => {
  assert.equal(decoPayload("stamp", { id: "heart", color: "pink" }), JSON.stringify({ id: "heart", color: "pink" }));
  assert.equal(decoPayload("stamp", { id: "smile" }), null);                                   // 顔の スタンプは ない
  assert.equal(decoPayload("stamp", { id: "heart", color: "#ff0000" }), null);                 // 決まった 色 だけ
  assert.equal(decoPayload("stamp", { id: "heart", extra: 1 }), null);
  assert.equal(decoPayload("text", { text: "あ".repeat(20), style: "sticker", color: "sun" }) !== null, true);
  assert.equal(decoPayload("text", { text: "あ".repeat(21), style: "sticker", color: "sun" }), null);
  assert.equal(JSON.parse(decoPayload("text", { text: "a\nb\u0007", style: "pen", color: "white" })!).text, "a b");
  assert.equal(decoPayload("text", { text: "   ", style: "pen", color: "white" }), null);
  assert.equal(decoPayload("text", { text: "x", style: "comic", color: "white" }), null);
  assert.equal(JSON.parse(decoPayload("pen", { points: [0, 0, 0.12345, -0.2], width: 2, color: "lime" })!).points[2], 0.123);
  assert.equal(decoPayload("pen", { points: [0, 0, 0.1], width: 2, color: "lime" }), null);   // 奇数
  assert.equal(decoPayload("pen", { points: [0, 0, 2, 0], width: 2, color: "lime" }), null);  // はんいの 外
  assert.equal(decoPayload("pen", { points: Array(162).fill(0), width: 2, color: "lime" }), null);
  assert.equal(decoPayload("pen", { points: [0, 0, 0.1, 0.1], width: 5, color: "lime" }), null);
  assert.equal(decoPayload("emoji", {}), null);
  const h = await world();
  const s = postedShot(h, "A");
  for (const bad of [stamp("heart", { x: 1.2 }), stamp("heart", { scale: 9 }), stamp("heart", { rot: 400 }), { ...stamp(), extra: true }, { ...stamp(), kind: "photo" }]) {
    assert.equal((await deco(h, "B", s, [bad])).status, 400);
  }
  assert.equal((await deco(h, "B", s, [{ kind: "pen", payload: { points: [0, 0, 0.1, 0.05, 0.2, 0.0], width: 2, color: "pink" }, x: 0.4, y: 0.4, scale: 1, rot: 0 }])).status, 201);
});

test("デコ:消せるのは 貼った 人 と 持ち主 だけ ・ ブロックした 人の デコは 見えない", async () => {
  const h = await world();
  const s = postedShot(h, "A");
  const [d1] = (await J(await deco(h, "B", s, [stamp()]))).decos;
  assert.equal((await call(h, "DELETE", `/v1/shots/${s}/decos/${d1.id}`, { uid: "C", now: NOON })).status, 404);
  assert.equal((await call(h, "DELETE", `/v1/shots/${s}/decos/${d1.id}`, { uid: "A", now: NOON })).status, 204);
  const [d2] = (await J(await deco(h, "B", s, [stamp()]))).decos;
  assert.equal((await call(h, "DELETE", `/v1/shots/${s}/decos/${d2.id}`, { uid: "B", now: NOON })).status, 204);
  await deco(h, "B", s, [stamp()]);
  h.db.prepare("INSERT INTO blocks (blocker, blocked, created_at) VALUES ('C', 'B', ?)").run(NOON.toISOString());
  assert.equal((await J(await call(h, "GET", `/v1/shots/${s}/decos`, { uid: "C", now: NOON }))).decos.length, 0);
});

test("デコ:投稿が 消えたら デコも 消える(本人が 消す ・ 7日の cron ・ 退会)", async () => {
  const h = await world();
  const s = postedShot(h, "A"), s2 = postedShot(h, "A", { expiresAt: jst(D1, "11:00") }), s3 = postedShot(h, "C");
  await deco(h, "B", s, [stamp()]);
  await deco(h, "A", s3, [stamp()]);
  h.db.prepare("INSERT INTO post_decos (id, shot_id, owner_uid, author_uid, client_id, kind, payload, x, y, scale, rot, created_at) VALUES ('old', ?, 'A', 'C', 'old:0', 'stamp', '{\"id\":\"heart\"}', 0.5, 0.5, 1, 0, 'x')").run(s2);
  const count = () => (h.db.prepare("SELECT COUNT(*) n FROM post_decos").get() as any).n;
  assert.equal(count(), 3);
  await runCron(h.env, NOON);                                         // s2 が 期限で 消える
  assert.equal(count(), 2);
  assert.equal((await call(h, "DELETE", `/v1/shots/${s}`, { uid: "A", now: NOON })).status, 204);
  assert.equal(count(), 1);
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "A", now: NOON })).status, 204);   // A が 貼った s3 の デコも
  assert.equal(count(), 0);
});
