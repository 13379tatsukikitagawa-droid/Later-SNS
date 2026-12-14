import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, JPEG, jst, makeEnv, signup, type H } from "./harness.ts";

// 段階93:プロフィールの 今日の ぼかし(GET /v1/users/:uid/today-preview)。
// 返すのは ぼかし(32px 以下 ・ 署名つき)・ 撮った 時刻 ・ 枚数 だけ。本物の 写真 ・ ひとこと ・ タグ ・ 場所は 出さない。

const D = "2026-12-09", D1 = "2026-12-10";
const NOON = jst(D1, "12:00");
let seq = 0;

function shot(h: H, owner: string, hhmm: string, o: { state?: string; blur?: boolean; day?: string } = {}) {
  const id = `00000000-0000-4000-9300-${String(++seq).padStart(12, "0")}`;
  const day = o.day ?? D;
  const full = `shots/${owner}/${id}/full.jpg`, blur = `shots/${owner}/${id}/blur.jpg`;
  h.store.set(full, JPEG); if (o.blur !== false) h.store.set(blur, JPEG);
  h.db.prepare(`INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, tags_json, place_label, state, full_key, blur_key, audience, kind)
    VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,'friends','photo')`).run(
    id, owner, `c-${id}`, jst(day, hhmm).toISOString(), day, jst(D1, "09:00").toISOString(), jst(D1, "24:00").toISOString(),
    new Date(jst(day, hhmm).getTime() + 7 * 86_400_000).toISOString(), JSON.stringify(["ひみつ"]), "目黒区", o.state ?? "sealed", full, o.blur === false ? null : blur);
  return id;
}

async function world() {
  const h = makeEnv();
  for (const u of ["A", "B", "X"]) await signup(h, u, `${u.toLowerCase()}_user`, `${u}さん`);
  befriend(h, "A", "B");
  return h;
}
const get = (h: H, viewer: string, owner: string, now = NOON) => call(h, "GET", `/v1/users/${owner}/today-preview`, { uid: viewer, now });

test("友だちで ない 人にも:いちばん 新しい 1枚の ぼかし ・ 時刻 ・ 枚数 だけ(本物の 写真 ・ タグ ・ 場所は 出さない)", async () => {
  const h = await world();
  shot(h, "A", "12:00"); const last = shot(h, "A", "21:30"); shot(h, "A", "18:00", { state: "posted" });
  const r = await get(h, "X", "A");
  assert.equal(r.status, 200);
  const b = await J(r);
  assert.equal(b.preview.count, 3);
  assert.equal(b.preview.takenAt, jst(D, "21:30").toISOString());
  const key = Buffer.from(new URL(b.preview.blurUrl).pathname.split("/").pop()!, "base64url").toString();
  assert.equal(key, `shots/A/${last}/blur.jpg`);
  const text = JSON.stringify(b);
  assert.ok(!text.includes("full.jpg") && !text.includes("ひみつ") && !text.includes("目黒区"));
  assert.deepEqual(Object.keys(b.preview).sort(), ["blurUrl", "count", "takenAt"]);
});

test("ぼかしが まだ 無い ・ 撮って いない ・ 消した 1枚 ・ おととい の 分は 出さない", async () => {
  const h = await world();
  shot(h, "A", "10:00", { blur: false });
  assert.equal((await J(await get(h, "X", "A"))).preview.blurUrl, null);
  assert.equal((await J(await get(h, "X", "B"))).preview, null);                       // 撮って いない
  shot(h, "B", "10:00", { state: "deleted" }); shot(h, "B", "11:00", { day: "2026-12-08" });
  assert.equal((await J(await get(h, "X", "B"))).preview, null);
});

test("夜(0:00〜9:00)は 何も 返さない ・ 自分は 404", async () => {
  const h = await world();
  shot(h, "A", "20:00");
  const night = await J(await get(h, "X", "A", jst(D1, "08:59")));
  assert.equal(night.preview, null); assert.equal(night.lights_off, true);
  assert.equal((await get(h, "A", "A")).status, 404);
});

test("ブロック(どちら向きでも)・ 止められた 人は 出さない", async () => {
  const h = await world();
  shot(h, "A", "20:00");
  h.db.prepare("INSERT INTO blocks (blocker, blocked, created_at) VALUES ('A', 'X', ?)").run(NOON.toISOString());
  assert.equal((await J(await get(h, "X", "A"))).preview, null);
  h.db.prepare("DELETE FROM blocks").run();
  h.db.prepare("INSERT INTO blocks (blocker, blocked, created_at) VALUES ('X', 'A', ?)").run(NOON.toISOString());
  assert.equal((await J(await get(h, "X", "A"))).preview, null);
  h.db.prepare("DELETE FROM blocks").run();
  h.db.prepare("UPDATE users SET banned_at = ? WHERE uid = 'A'").run(NOON.toISOString());
  assert.equal((await J(await get(h, "X", "A"))).preview, null);
});

test("「名前で 見つかる」を 切った 人:友だち か 申請中(どちら向き)だけ 見える", async () => {
  const h = await world();
  shot(h, "A", "20:00");
  h.db.prepare("UPDATE users SET discoverable = 0 WHERE uid = 'A'").run();
  assert.equal((await J(await get(h, "X", "A"))).preview, null);
  assert.ok((await J(await get(h, "B", "A"))).preview);                                 // 友だち
  h.db.prepare("INSERT INTO friend_requests (id, from_uid, to_uid, status, created_at) VALUES ('r1','A','X','pending',?)").run(NOON.toISOString());
  assert.ok((await J(await get(h, "X", "A"))).preview);                                 // A → X の 申請中
  h.db.prepare("UPDATE friend_requests SET status = 'declined'").run();
  assert.equal((await J(await get(h, "X", "A"))).preview, null);
  h.db.prepare("INSERT INTO friend_requests (id, from_uid, to_uid, status, created_at) VALUES ('r2','X','A','pending',?)").run(NOON.toISOString());
  assert.ok((await J(await get(h, "X", "A"))).preview);                                 // X → A の 申請中
});
