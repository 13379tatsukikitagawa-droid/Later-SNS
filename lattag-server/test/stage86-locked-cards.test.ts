import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, JPEG, jst, makeEnv, shoot, signup } from "./harness.ts";
import { jpegSize } from "../src/exif.ts";
import { BLUR_MAX_SIDE } from "../src/routes/shots.ts";

// 段階86:まだ ひらいて いない 友だちの 1枚は BeReal の ように 写真だけ かくした カード。
// 時刻 ・ タグ ・ 場所 ・ 曲は 先に 見せる。写真は 32px 以下の ぼかしの 絵 だけ(本物の url は ひらく まで 出さない)
const D1 = "2026-12-04", D2 = "2026-12-05";

/** SOF0 だけ ある 小さな JPEG(縦横 だけ 読む ため) */
function jpegOf(w: number, h: number) {
  return new Uint8Array([0xff, 0xd8, 0xff, 0xc0, 0x00, 0x0b, 0x08, h >> 8, h & 0xff, w >> 8, w & 0xff, 0x01, 0x01, 0x11, 0x00, 0xff, 0xd9]);
}

test("jpegSize は SOF の 縦横を 読む(SOF が 無ければ null)", () => {
  assert.deepEqual(jpegSize(jpegOf(24, 32)), { w: 24, h: 32 });
  assert.deepEqual(jpegSize(jpegOf(1440, 1920)), { w: 1440, h: 1920 });
  assert.equal(jpegSize(JPEG), null);
});

test("ぼかしの 絵は 32px より 大きいと 断る(本物の 写真を ぼかしの 道で 送れない)", async () => {
  const h = makeEnv(); await signup(h, "a");
  const r = await call(h, "POST", "/v1/shots", { uid: "a", now: jst(D1, "10:00"), json: { client_shot_id: "s86-blur-000001", tags: [] } });
  const { shot_id } = await J(r);
  assert.equal(BLUR_MAX_SIDE, 32);
  assert.equal((await call(h, "PUT", `/v1/shots/${shot_id}/blur`, { uid: "a", now: jst(D1, "10:00"), raw: jpegOf(1440, 1920) })).status, 413);
  assert.equal((await call(h, "PUT", `/v1/shots/${shot_id}/blur`, { uid: "a", now: jst(D1, "10:00"), raw: jpegOf(33, 24) })).status, 413);
  assert.equal((await call(h, "PUT", `/v1/shots/${shot_id}/blur`, { uid: "a", now: jst(D1, "10:00"), raw: jpegOf(24, 32) })).status, 200);
});

test("まだの 1枚:時刻 ・ タグ ・ 場所 ・ 曲 は 見える ・ 写真の url と 動画の url は 出ない", async () => {
  const h = makeEnv(); for (const u of ["a", "b", "c"]) await signup(h, u);
  befriend(h, "a", "b");
  const now = jst(D1, "21:00");
  const r = await call(h, "POST", "/v1/shots", { uid: "a", now, json: { client_shot_id: "s86-song-000001", tags: ["夜のさんぽ", "月"], place_label: "目黒区",
    song: { id: "123", title: "Lemon", artist: "米津玄師" } } });
  const { shot_id } = await J(r);
  await call(h, "PUT", `/v1/shots/${shot_id}/full`, { uid: "a", now, raw: JPEG });
  await call(h, "PUT", `/v1/shots/${shot_id}/blur`, { uid: "a", now, raw: jpegOf(24, 32) });
  // 9:00 前は 何も 出ない(ぼかし + 鍵 の 決まり)
  assert.equal((await J(await call(h, "GET", "/v1/feed", { uid: "b", now: jst(D2, "08:59") }))).lights_off, true);
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "b", now: jst(D2, "09:30") }));
  assert.equal(f.pending.length, 1); assert.equal(f.posted.length, 0);
  const p = f.pending[0];
  assert.equal(p.id, shot_id); assert.equal(p.owner.uid, "a");
  assert.equal(p.takenAt, now.toISOString());
  assert.deepEqual(p.tags, ["夜のさんぽ", "月"]); assert.equal(p.place, "目黒区");
  assert.deepEqual(p.song, { id: "123", title: "Lemon", artist: "米津玄師" });
  const key = (u: string) => Buffer.from(new URL(u).pathname.split("/").pop()!, "base64url").toString();
  assert.match(key(p.blurUrl), /\/blur\.jpg$/);
  assert.equal("url" in p, false); assert.equal(p.videoUrl, null);
  assert.deepEqual(Object.keys(p).sort(), ["blurUrl", "durationMs", "firstTake", "id", "kind", "owner", "place", "song", "tags", "takenAt", "videoUrl"]);   // 本物の 写真の url は 無い(S118M:その 日の 1枚目 = First Take の 印)
  // 友だちで ない 人には 出ない
  assert.equal((await J(await call(h, "GET", "/v1/feed", { uid: "c", now: jst(D2, "09:30") }))).pending.length, 0);
});

test("ぼかしが まだ 無い 1枚も カードに なる(blurUrl = null ・ アプリは 色の グラデーション)", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  befriend(h, "a", "b");
  await call(h, "POST", "/v1/shots", { uid: "a", now: jst(D1, "12:00"), json: { client_shot_id: "s86-noblur-0001", tags: ["昼"] } });
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "b", now: jst(D2, "10:00") }));
  assert.equal(f.pending.length, 1); assert.equal(f.pending[0].blurUrl, null); assert.deepEqual(f.pending[0].tags, ["昼"]);
});

test("ひらいて のせたら まだの カードから 消え、本物の 写真に なる", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  befriend(h, "a", "b");
  await shoot(h, "a", 1, jst(D1, "10:00"));
  assert.equal((await J(await call(h, "GET", "/v1/feed", { uid: "b", now: jst(D2, "09:10") }))).pending.length, 1);
  await shoot(h, "a", 2, jst(D2, "10:00"));
  const op = await J(await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst(D2, "10:01") }));
  await call(h, "POST", `/v1/shots/${op.opened.id}/post`, { uid: "a", now: jst(D2, "10:02") });
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "b", now: jst(D2, "10:03") }));
  assert.equal(f.pending.length, 0); assert.equal(f.posted.length, 1); assert.ok(f.posted[0].url);
});
