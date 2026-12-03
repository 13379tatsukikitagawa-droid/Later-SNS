import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, befriend } from "./harness.ts";
import { runCron } from "../src/cron.ts";

const patch = (h: any, uid: string, json: any) => call(h, "PATCH", "/v1/me", { uid, json });
function shot(h: any, id: string, owner: string, o: { state?: string; key?: string | null; client?: string; expires?: string } = {}) {
  h.db.prepare("INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, full_key, tags_json, state) VALUES (?,?,?,?,?,?,?,?,?,?,?)")
    .run(id, owner, o.client ?? `client-${id}`, "2026-12-01T03:00:00.000Z", "2026-12-01", "2026-12-02T00:00:00.000Z", "2026-12-02T15:00:00.000Z", o.expires ?? "2026-12-08T03:00:00.000Z", o.key === undefined ? `full/${id}.jpg` : o.key, "[]", o.state ?? "posted");
}

test("カバー:自分が のせた 写真だけ 受けつける(ほかの 人・ない・のせて いない・消した 写真は 400)", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  shot(h, "sa", "A"); shot(h, "sb", "B"); shot(h, "ss", "A", { state: "sealed" }); shot(h, "sd", "A", { state: "deleted" }); shot(h, "sn", "A", { key: null });
  for (const bad of ["sb", "nope", "ss", "sd", "sn"]) {
    const r = await patch(h, "A", { coverPhotoId: bad });
    assert.equal(r.status, 400, bad); assert.equal((await J(r)).error, "bad_cover");
  }
  assert.equal((await patch(h, "A", { coverPhotoId: "sa" })).status, 200);
  const me = await J(await call(h, "GET", "/v1/me", { uid: "A" }));
  assert.equal(me.coverPhotoId, "sa"); assert.match(me.coverUrl, /^https:\/\/api\.test\//);
  assert.equal((await patch(h, "A", { coverPhotoId: "client-sa" })).status, 200);            // アプリの 写真の ID(client_shot_id)でも
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).coverPhotoId, "sa");
  assert.equal((await patch(h, "A", { coverPhotoId: null })).status, 200);                    // はずす
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).coverUrl, null);
});

test("名前の 絵文字:決まった 6つ と 空だけ", async () => {
  const h = makeEnv(); await signup(h, "A");
  for (const e of ["🌙", "🫧", "🍋", "📷", "🎧", "🌷", ""]) assert.equal((await patch(h, "A", { nameEmoji: e })).status, 200, e);
  for (const e of ["🔥", "abc", "🌙🌙", "<b>"]) { const r = await patch(h, "A", { nameEmoji: e }); assert.equal(r.status, 400, e); assert.equal((await J(r)).error, "bad_emoji"); }
  await patch(h, "A", { nameEmoji: "🍋" });
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).nameEmoji, "🍋");
});

test("相手の プロフィールに カバーと 絵文字が 出る・Friend だけ stats", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B"); await signup(h, "C");
  shot(h, "sa", "A"); shot(h, "sa2", "A", { state: "private" }); h.db.prepare("UPDATE shots SET kept_at = '2026-12-02T00:00:00.000Z' WHERE id = 'sa2'").run();
  await patch(h, "A", { coverPhotoId: "sa", nameEmoji: "🌷" });
  befriend(h, "A", "B");
  const asFriend = await J(await call(h, "GET", "/v1/users/A", { uid: "B" }));
  assert.equal(asFriend.nameEmoji, "🌷"); assert.ok(asFriend.coverUrl); assert.deepEqual(asFriend.stats, { shots: 2, kept: 1 });
  assert.equal(asFriend.coverPhotoId, undefined);                                              // 自分の ID は 返さない
  const asOther = await call(h, "GET", "/v1/users/A", { uid: "C" });
  if (asOther.status === 200) { const j = await J(asOther); assert.equal(j.stats, undefined); }  // Friend でない 人には 数を 出さない
});

test("カバーに して いる 写真は 7日たっても 消さない", async () => {
  const h = makeEnv(); await signup(h, "A");
  shot(h, "old", "A", { expires: "2026-12-01T00:00:00.000Z" }); shot(h, "cov", "A", { expires: "2026-12-01T00:00:00.000Z" });
  await patch(h, "A", { coverPhotoId: "cov" });
  await runCron(h.env, new Date("2026-12-10T00:00:00.000Z"));
  assert.equal((h.db.prepare("SELECT state FROM shots WHERE id = 'old'").get() as any).state, "deleted");
  assert.equal((h.db.prepare("SELECT state FROM shots WHERE id = 'cov'").get() as any).state, "posted");
});
