import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, JPEG, jst, makeEnv, signup, type H } from "./harness.ts";
import { setSyncFeatures, syncPairs } from "../src/sync.ts";

// S118L:みんなの お題(prompt_key)・ Sync(3分 以内に 撮った 友だち)

// ---- フィード ----
const D = "2026-12-14", D1 = "2026-12-15";
let seq = 0;
function putShot(h: H, owner: string, takenAt: Date, o: { state?: string; prompt?: string | null } = {}) {
  const id = `00000000-0000-4000-9118-${String(++seq).padStart(12, "0")}`;
  const full = `shots/${owner}/${id}/full.jpg`;
  h.store.set(full, JPEG);
  const state = o.state ?? "posted";
  h.db.prepare(`INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, tags_json, state, full_key, opened_at, posted_at, audience, kind, prompt_key)
    VALUES (?,?,?,?,?,?,?,?,'[]',?,?,?,?,'friends','photo',?)`).run(id, owner, `c-${id}`, takenAt.toISOString(), D, jst(D1, "09:00").toISOString(), jst(D1, "24:00").toISOString(),
    new Date(takenAt.getTime() + 7 * 86_400_000).toISOString(), state, full, state === "sealed" ? null : jst(D1, "09:30").toISOString(), state === "posted" ? jst(D1, "10:00").toISOString() : null, o.prompt ?? null);
  return id;
}
async function world() {
  const h = makeEnv(); setSyncFeatures(true);
  for (const u of ["A", "B", "C", "E"]) await signup(h, u);
  befriend(h, "A", "B"); befriend(h, "A", "C"); befriend(h, "A", "E");
  return h;
}
const NOON = jst(D1, "12:00");

test("Sync:自分の ひらいた 1枚と 3分 以内の 友だちの 1枚 ・ 1人 1枚 ・ 2人まで ・ 近い 順", async () => {
  const h = await world();
  const t0 = jst(D, "18:00");
  const mineOpen = putShot(h, "A", t0, { state: "opened" });
  putShot(h, "A", jst(D, "13:00"), { state: "sealed" });                                       // まだ ひらいて いない 1枚とは 組まない
  const b1 = putShot(h, "B", new Date(t0.getTime() + 170_000));                              // 2分50秒
  const b2 = putShot(h, "B", new Date(t0.getTime() + 30_000));                               // 30秒(B は こちら)
  const c1 = putShot(h, "C", new Date(t0.getTime() - 60_000));                               // 1分
  const e1 = putShot(h, "E", new Date(t0.getTime() + 150_000));                              // 2分30秒(3人目 → 出さない)
  const late = putShot(h, "C", jst(D, "13:01"));                                             // sealed とは 組まない
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }));
  const byId = Object.fromEntries(f.posted.map((p: any) => [p.id, p]));
  assert.equal(byId[b2].syncWith, mineOpen);
  assert.equal(byId[b2].syncAt, t0.toISOString());
  assert.equal(byId[c1].syncWith, mineOpen);
  for (const id of [b1, e1, late]) assert.equal("syncWith" in byId[id], false, id);
});

test("Sync の 組みあわせ(純粋):3分 ちょうどは 入る ・ こえたら 入らない", () => {
  const m = [{ id: "m", taken_at: "2026-12-14T09:00:00.000Z" }];
  assert.equal(syncPairs(m, [{ id: "x", owner_uid: "B", taken_at: "2026-12-14T09:03:00.000Z" }]).get("x")?.id, "m");
  assert.equal(syncPairs(m, [{ id: "x", owner_uid: "B", taken_at: "2026-12-14T09:03:00.001Z" }]).size, 0);
});

test("お題:撮った 日と 同じ promptKey だけ のこす ・ 自分の /shots/mine と 友だちの フィードに 出る", async () => {
  const h = await world();
  const now = jst(D, "17:00");
  const ok = await J(await call(h, "POST", "/v1/shots", { uid: "B", now, json: { client_shot_id: "b-prompt-0001", tags: [], promptKey: D } }));
  const ng = await J(await call(h, "POST", "/v1/shots", { uid: "B", now, json: { client_shot_id: "b-prompt-0002", tags: [], promptKey: "2026-12-13" } }));
  assert.equal((await call(h, "POST", "/v1/shots", { uid: "B", now, json: { client_shot_id: "b-prompt-0003", tags: [], promptKey: "きょう" } })).status, 400);
  const row = (id: string) => h.db.prepare("SELECT prompt_key FROM shots WHERE id = ?").get(id) as any;
  assert.equal(row(ok.shot_id).prompt_key, D);
  assert.equal(row(ng.shot_id).prompt_key, null);
  const mine = await J(await call(h, "GET", "/v1/shots/mine", { uid: "B", now }));
  assert.equal(mine.shots.find((s: any) => s.id === ok.shot_id).promptKey, D);
  assert.equal("promptKey" in mine.shots.find((s: any) => s.id === ng.shot_id), false);
  // 次の 日:B が のせる → A の フィードで お題つき
  h.db.prepare("UPDATE shots SET state = 'posted', full_key = 'k', opened_at = ?, posted_at = ? WHERE id = ?").run(jst(D1, "09:30").toISOString(), jst(D1, "10:00").toISOString(), ok.shot_id);
  h.store.set("k", JPEG);
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }));
  assert.equal(f.posted.find((p: any) => p.id === ok.shot_id).promptKey, D);
});
