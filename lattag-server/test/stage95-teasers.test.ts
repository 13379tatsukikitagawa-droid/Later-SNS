import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, jst, makeEnv, shoot, signup, type H } from "./harness.ts";
import { runCron } from "../src/cron.ts";

// 段階95:予告(Lattag の ストーリー)。POST / DELETE /v1/teasers と フィードの teasers ・ myTeaser。
// 友だち だけ ・ ブロック / ミュートは 出さない ・ 写真は 32px の ぼかし だけ ・ 9:00 で 切れる ・ 消した 写真 ・ 退会でも 消える ・ 通知は 送らない

const D = "2026-12-10", D1 = "2026-12-11";
const SHOT = jst(D, "12:00"), LATER = jst(D, "20:00");

async function world() {
  const h = makeEnv();
  for (const u of ["A", "B", "X"]) await signup(h, u, `${u.toLowerCase()}_user`, `${u}さん`);
  befriend(h, "A", "B");
  const s = await shoot(h, "A", 1, SHOT, ["ひみつ"]);
  return { h, shot: s.id as string, client: `A-shot-1-${SHOT.getTime()}` };
}
const post = (h: H, uid: string, json: any, now = SHOT) => call(h, "POST", "/v1/teasers", { uid, now, json });
const count = (h: H) => (h.db.prepare("SELECT COUNT(*) n FROM teasers").get() as any).n as number;
const feed = async (h: H, uid: string, now = LATER) => J(await call(h, "GET", "/v1/feed", { uid, now }));

test("のせる(端末の ID でも)→ 友だちの フィードに 出る。写真は ぼかし だけ ・ 自分には myTeaser", async () => {
  const { h, shot, client } = await world();
  const r = await post(h, "A", { client_shot_id: client, kind: "guess" });
  assert.equal(r.status, 201);
  const b = await J(r);
  assert.equal(b.teaser.shotId, shot); assert.equal(b.teaser.opensAt, jst(D1, "09:00").toISOString());
  const f = await feed(h, "B");
  assert.equal(f.teasers.length, 1);
  const t = f.teasers[0];
  assert.equal(t.id, shot); assert.equal(t.kind, "guess"); assert.equal(t.owner.uid, "A");
  assert.equal(t.opensAt, jst(D1, "09:00").toISOString()); assert.equal(t.takenAt, SHOT.toISOString());
  const key = Buffer.from(new URL(t.blurUrl).pathname.split("/").pop()!, "base64url").toString();
  assert.equal(key, `shots/A/${shot}/blur.jpg`);
  assert.ok(!JSON.stringify(f.teasers).includes("full.jpg"));
  assert.equal(f.myTeaser, undefined);
  const mine = await feed(h, "A");
  assert.equal(mine.myTeaser.shotId, shot); assert.equal(mine.myTeaser.clientShotId, client); assert.equal(mine.myTeaser.kind, "guess");
  assert.equal(mine.teasers, undefined);
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM push_queue").get() as any).n, 0);           // 通知は 送らない(夜の 列にも ためない)
});

test("友だちで ない ・ ブロック(どちら向き)・ ミュートは 出さない", async () => {
  const { h, shot } = await world();
  assert.equal((await post(h, "A", { shot_id: shot })).status, 201);
  assert.equal((await feed(h, "X")).teasers, undefined);
  h.db.prepare("INSERT INTO blocks (blocker, blocked, created_at) VALUES ('A', 'B', ?)").run(SHOT.toISOString());
  assert.equal((await feed(h, "B")).teasers, undefined);
  h.db.prepare("DELETE FROM blocks").run();
  h.db.prepare("INSERT INTO blocks (blocker, blocked, created_at) VALUES ('B', 'A', ?)").run(SHOT.toISOString());
  assert.equal((await feed(h, "B")).teasers, undefined);
  h.db.prepare("DELETE FROM blocks").run();
  h.db.prepare("INSERT INTO mutes (muter, muted, created_at) VALUES ('B', 'A', ?)").run(SHOT.toISOString());
  assert.equal((await feed(h, "B")).teasers, undefined);
});

test("人の 写真 ・ ひらいた 1枚は のせられない ・ 1人 1つ(のせなおすと 置きかえ)・ 取り消せる", async () => {
  const { h, shot } = await world();
  assert.equal((await post(h, "B", { shot_id: shot })).status, 404);
  assert.equal((await post(h, "A", {})).status, 400);
  const s2 = await shoot(h, "A", 2, jst(D, "13:00"));
  assert.equal((await post(h, "A", { shot_id: shot })).status, 201);
  assert.equal((await post(h, "A", { shot_id: s2.id, kind: "sealed" }, jst(D, "13:30"))).status, 201);
  const f = await feed(h, "B");
  assert.equal(f.teasers.length, 1); assert.equal(f.teasers[0].id, s2.id);
  assert.equal((await call(h, "DELETE", "/v1/teasers", { uid: "A", now: LATER })).status, 204);
  assert.equal((await feed(h, "B")).teasers, undefined);
  h.db.prepare("UPDATE shots SET state = 'opened' WHERE id = ?").run(shot);
  assert.equal((await post(h, "A", { shot_id: shot })).status, 404);
});

test("9:00 で 切れる ・ 写真を 消すと 消える ・ cron が 片づける ・ 退会で 消える", async () => {
  const { h, shot } = await world();
  await post(h, "A", { shot_id: shot });
  // 次の 日の 9:00 すぎ(本物の 写真が ひらく)には 出ない
  assert.equal((await feed(h, "B", jst(D1, "09:01"))).teasers, undefined);
  await runCron(h.env, jst(D1, "09:05"));
  assert.equal(count(h), 0);
  // 消した 写真
  const s2 = await shoot(h, "A", 2, jst(D, "14:00"));
  await post(h, "A", { shot_id: s2.id }, jst(D, "14:10"));
  assert.equal((await call(h, "DELETE", `/v1/shots/${s2.id}`, { uid: "A", now: LATER })).status, 204);
  assert.equal(count(h), 0);
  // 退会
  const s3 = await shoot(h, "A", 3, jst(D, "15:00"));
  await post(h, "A", { shot_id: s3.id }, jst(D, "15:10"));
  assert.equal(count(h), 1);
  await call(h, "DELETE", "/v1/me", { uid: "A", now: LATER });
  assert.equal(count(h), 0);
});
