import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { befriend, call, J, JPEG, jst, makeEnv, signup, type H } from "./harness.ts";

// S118M:First Take = その 人の その 日に いちばん 早く 撮った 1枚(印は 持たず 撮った 時刻から 出す ・ migration なし)
// ・feed:のせた / まだの 友だちの 1枚 ・ 自分の きのう に firstTake(First Take の 時 だけ キーが 付く)
// ・/shots/open:きのうの First Take が まだ なら それが 先(のこりは ランダム ・ 今日 1枚 撮ったら 1枚 は 今の まま)
// ・のせた 通知:First Take の 時 だけ「First Takeを投稿しました」

const D = "2026-12-14", D1 = "2026-12-15";
let seq = 0;
function putShot(h: H, owner: string, takenAt: Date, o: { state?: string; day?: string } = {}) {
  const id = `00000000-0000-4000-9119-${String(++seq).padStart(12, "0")}`;
  const full = `shots/${owner}/${id}/full.jpg`;
  h.store.set(full, JPEG);
  const state = o.state ?? "posted", day = o.day ?? D;
  h.db.prepare(`INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, tags_json, state, full_key, opened_at, posted_at, audience, kind)
    VALUES (?,?,?,?,?,?,?,?,'[]',?,?,?,?,'friends','photo')`).run(id, owner, `c-${id}`, takenAt.toISOString(), day, jst(D1, "09:00").toISOString(), jst(D1, "24:00").toISOString(),
    new Date(takenAt.getTime() + 7 * 86_400_000).toISOString(), state, full, ["sealed"].includes(state) ? null : jst(D1, "09:30").toISOString(),
    state === "posted" ? jst(D1, "10:00").toISOString() : null);
  return id;
}
async function world() {
  const h = makeEnv();
  for (const u of ["A", "B", "C"]) await signup(h, u);
  befriend(h, "A", "B"); befriend(h, "A", "C");
  return h;
}
const NOON = jst(D1, "12:00");

test("feed:その 日の いちばん 早い 1枚 だけ firstTake(のせた ・ まだ ・ 自分)", async () => {
  const h = await world();
  const bFirst = putShot(h, "B", jst(D, "07:42"));                       // 7:42 の First Take(のせた)
  const bSecond = putShot(h, "B", jst(D, "18:00"));                      // 2枚目(のせた)
  const cSecond = putShot(h, "C", jst(D, "20:00"));                      // C は 2枚目 だけ のせた
  putShot(h, "C", jst(D, "10:00"), { state: "private" });                // C の First Take は 自分だけ(feed には 出ない)
  const aFirst = putShot(h, "A", jst(D, "09:15"), { state: "sealed" });
  const aSecond = putShot(h, "A", jst(D, "12:00"), { state: "sealed" });
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }));
  const byId = Object.fromEntries(f.posted.map((p: any) => [p.id, p]));
  assert.equal(byId[bFirst].firstTake, true);
  assert.equal("firstTake" in byId[bSecond], false);
  assert.equal("firstTake" in byId[cSecond], false);                    // のせた 1枚が First Take で ない 人には 印なし
  const me = Object.fromEntries(f.me.map((p: any) => [p.id, p]));
  assert.equal(me[aFirst].firstTake, true);
  assert.equal("firstTake" in me[aSecond], false);
});

test("feed:1枚目を 消しても 2枚目は First Take に くり上がらない", async () => {
  const h = await world();
  putShot(h, "B", jst(D, "09:05"), { state: "deleted" });
  const second = putShot(h, "B", jst(D, "11:00"));
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }));
  assert.equal("firstTake" in f.posted.find((p: any) => p.id === second), false);
});

test("feed:まだの 友だちの First Take にも 印(写真は ぼかしの まま)", async () => {
  const h = await world();
  const b1 = putShot(h, "B", jst(D, "08:59"), { state: "sealed", day: "2026-12-13" });     // 前の 日(9:00 前 = 前の 日の つづき)は 数えない
  void b1;
  const first = putShot(h, "B", jst(D, "09:30"), { state: "sealed" });
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }));
  const p = f.pending.find((x: any) => x.id === first);
  assert.equal(p.firstTake, true);
  assert.equal("url" in p, false);
});

test("/shots/open:きのうの First Take が 先 ・ 2回目 から ランダム ・ 今日 撮った 枚数を こえない", async () => {
  const h = await world();
  const ft = putShot(h, "A", jst(D, "09:10"), { state: "sealed" });
  const s2 = putShot(h, "A", jst(D, "13:00"), { state: "sealed" });
  const s3 = putShot(h, "A", jst(D, "21:00"), { state: "sealed" });
  const t1 = jst(D1, "10:00");
  // 今日 0枚:ひらかない(今の きまり)
  assert.equal((await J(await call(h, "POST", "/v1/shots/open", { uid: "A", now: t1 }))).opened, null);
  await call(h, "POST", "/v1/shots", { uid: "A", now: t1, json: { client_shot_id: "a-today-0001", tags: [] } });
  const o1 = await J(await call(h, "POST", "/v1/shots/open", { uid: "A", now: t1 }));
  assert.equal(o1.opened.id, ft);                                         // 1枚目は かならず First Take
  assert.equal((await J(await call(h, "POST", "/v1/shots/open", { uid: "A", now: t1 }))).opened, null);   // 1枚 撮って 1枚
  await call(h, "POST", "/v1/shots", { uid: "A", now: jst(D1, "11:00"), json: { client_shot_id: "a-today-0002", tags: [] } });
  const o2 = await J(await call(h, "POST", "/v1/shots/open", { uid: "A", now: jst(D1, "11:00") }));
  assert.ok([s2, s3].includes(o2.opened.id));
});

test("のせた 通知:First Take は「First Takeを投稿しました」・ 2枚目は「写真を投稿しました」", async () => {
  const { copy } = await import("../src/copy.ts");
  assert.equal(copy("push.f.postFirstTake"), "First Takeを投稿しました");
  assert.equal(copy("push.f.post"), "写真を投稿しました");
  assert.equal(copy("push.f.postFirstTakeVideo"), "First Takeの動画を投稿しました");
  const src = readFileSync(join(dirname(fileURLToPath(import.meta.url)), "../src/push.ts"), "utf8");
  assert.match(src, /ft\?\.ft \? "push\.f\.postFirstTake" : "push\.f\.post"/);
});
