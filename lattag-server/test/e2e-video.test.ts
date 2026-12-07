// 動画も 友だちに 動画で 届く まで を 1本の 物語で 通す(ローカルの 本物の Worker ・ e2e-harness.ts)。
// A が 動画を 撮る → create kind=video → ポスター(full ・ blur)→ PUT video → 9:00 すぎ 友だち B の feed は ぼかし だけ →
// A が ひらいて のせる → B の feed に videoUrl → Range で 先頭 1KB が 206 → 友だち前の C には 無い → cron で mp4 も 消える。
// 返事を `LaterTests/Fixtures/e2e/e2e_video_*.json` に 書き出す(アプリ側の `Stage41VideoUploadTests` が アプリの 型で 読む)
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { addDays, at, dayOf } from "../src/clock.ts";
import { hasMp4Location, isMp4 } from "../src/mp4.ts";
import { LocalWorker, TZ, here, stripApp1, b64u } from "./e2e-harness.ts";

const A = "sim_v_a", B = "sim_v_b", C = "sim_v_c";
const MP4 = new Uint8Array(readFileSync(here("./fixtures/e2e_video.mp4")));                  // AVFoundation で 書いた 本物(720×960 ・ H.264)
const MP4_LOC = new Uint8Array(readFileSync(here("./fixtures/e2e_video_location.mp4")));     // 位置(loci)入り
const POSTER_FULL = stripApp1(new Uint8Array(readFileSync(here("./fixtures/e2e_full.jpg"))));
const POSTER_BLUR = stripApp1(new Uint8Array(readFileSync(here("./fixtures/e2e_blur.jpg"))));
const eq = (a: Uint8Array, b: Uint8Array) => a.length === b.length && a.every((x, i) => x === b[i]);

test("友だちに 動画が 動画で 届く まで(ローカルの 本物の Worker)", { timeout: 180_000 }, async (t) => {
  const w = new LocalWorker();
  await w.start();
  t.after(() => w.stop());

  const D = addDays(dayOf(new Date(), TZ), -10), D1 = addDays(D, 1);       // cron は 本物の 時計 → 7日は もう すぎて いる
  const T = (day: string, hhmm: string) => at(day, hhmm, TZ);
  w.normalizeFrom(D);
  let vShot = "", videoUrl = "";
  const videoKey = () => `shots/${A}/${vShot}/video.mp4`;

  await t.test("0. A ・ B ・ C ・ B は A の 友だち", async () => {
    for (const [uid, name] of [[A, "あおい"], [B, "ベン"], [C, "ちか"]]) {
      await w.json(uid, "POST", "/v1/me", { now: T(D, "12:00"), json: { handle: uid, display_name: name, tags: [], terms_version: "2026-12-01" } }, 201);
    }
    const inv = await w.json(A, "POST", "/v1/invites", { now: T(D, "12:01"), json: {} }, 201);
    assert.deepEqual(await w.json(B, "POST", `/v1/invites/${inv.code}/accept`, { now: T(D, "12:05"), json: {} }), { status: "friends" });
  });

  await t.test("1. A が きのうの 20:00 に 動画(アプリと 同じ 道:create kind=video → full → blur → video)", async () => {
    assert.ok(isMp4(MP4) && !hasMp4Location(MP4) && hasMp4Location(MP4_LOC));
    const now = T(D, "20:00");
    const create = await w.json(A, "POST", "/v1/shots", { now, json: { client_shot_id: `ls-${now.getTime()}`, tags: ["夜"], place_label: "目黒区", kind: "video", durationMs: 7_000 } }, 201);
    w.fixture("video_shot_create", create);
    vShot = create.shot_id;
    // ポスターより 先に 動画は 置けない 順では ない(どの 順でも よい)が、アプリは full → blur → video
    for (const [step, bytes] of [["full", POSTER_FULL], ["blur", POSTER_BLUR]] as const) assert.equal((await w.api(A, "PUT", `/v1/shots/${vShot}/${step}`, { now, raw: bytes })).status, 200);
    const bad = await w.api(A, "PUT", `/v1/shots/${vShot}/video`, { now, raw: MP4_LOC, type: "video/mp4" });
    assert.equal(bad.status, 400);
    assert.equal(((await bad.json()) as any).error, "location_not_allowed");
    assert.deepEqual(await w.r2Keys(videoKey()), [], "断った 動画は R2 に 置かない");
    assert.equal((await w.api(A, "PUT", `/v1/shots/${vShot}/video`, { now, raw: MP4, type: "video/mp4" })).status, 200);
    // 2重(前と 裏で 2回)は 1つ
    assert.equal((await w.api(A, "PUT", `/v1/shots/${vShot}/video`, { now, raw: MP4, type: "video/mp4" })).status, 200);
    assert.deepEqual((await w.r2Keys(`shots/${A}/`)).sort(), [`shots/${A}/${vShot}/blur.jpg`, `shots/${A}/${vShot}/full.jpg`, videoKey()]);
    assert.ok(eq((await w.r2Get(videoKey()))!, MP4));
    const mine = await w.json(A, "GET", `/v1/shots/mine?day=${D}`, { now: T(D, "20:01") });
    assert.deepEqual([mine.shots[0].kind, mine.shots[0].durationMs, mine.shots[0].url, mine.shots[0].videoUrl], ["video", 7000, null, null], "sealed の 間は 持ち主にも 出さない");
    w.fixture("video_shots_mine_sealed", mine);
  });

  await t.test("2. 8:30 は 何も ない ・ 9:00 すぎ B は ぼかし だけ(videoUrl は null)・ C には 何も ない", async () => {
    assert.deepEqual(await w.json(B, "GET", "/v1/feed", { now: T(D1, "08:30") }), { lights_off: true });
    const f = await w.json(B, "GET", "/v1/feed", { now: T(D1, "09:10") });
    assert.deepEqual(f.posted, []);
    assert.equal(f.pending.length, 1);
    assert.deepEqual([f.pending[0].id, f.pending[0].kind, f.pending[0].durationMs, f.pending[0].videoUrl], [vShot, "video", 7000, null]);
    assert.ok(!JSON.stringify(f).includes(b64u(videoKey())), "動画の 鍵が どこにも ない");
    w.fixture("video_feed_pending", f);
    const fc = await w.json(C, "GET", "/v1/feed", { now: T(D1, "09:10") });
    assert.deepEqual([fc.posted, fc.pending], [[], []]);
  });

  await t.test("3. A が 撮って ひらいて のせる → B の feed に videoUrl ・ Range で 先頭 1KB が 206 ・ C には 無い", async () => {
    const t1 = T(D1, "10:00");
    await w.json(A, "POST", "/v1/shots", { now: t1, json: { client_shot_id: `ls-${t1.getTime()}`, tags: ["朝"], place_label: "目黒区" } }, 201);
    const open = await w.json(A, "POST", "/v1/shots/open", { now: T(D1, "10:01"), json: {} });
    assert.deepEqual([open.opened.id, open.opened.kind, open.opened.durationMs], [vShot, "video", 7000]);
    assert.equal(typeof open.opened.videoUrl, "string");
    w.fixture("video_shots_open", open);
    // ひらいた だけ では B は まだ ぼかし
    let f = await w.json(B, "GET", "/v1/feed", { now: T(D1, "10:05") });
    assert.deepEqual(f.posted, []);
    assert.equal(f.pending[0].videoUrl, null);

    assert.deepEqual(await w.json(A, "POST", `/v1/shots/${vShot}/post`, { now: T(D1, "10:10"), json: {} }), { ok: true });
    const now = T(D1, "10:15");
    f = await w.json(B, "GET", "/v1/feed", { now });
    assert.equal(f.posted.length, 1);
    const p = f.posted[0];
    assert.deepEqual([p.id, p.owner.uid, p.kind, p.durationMs], [vShot, A, "video", 7000]);
    assert.equal(typeof p.url, "string", "ポスター(止まった 1コマ)も ある");
    videoUrl = p.videoUrl;
    w.fixture("video_feed_posted", f);

    // ぜんぶ:video/mp4 ・ 長さ ・ 同じ バイト
    assert.ok(videoUrl.startsWith(w.base + "/m/"));
    const all = await fetch(videoUrl, { headers: { "x-debug-now": now.toISOString() } });
    assert.equal(all.status, 200);
    assert.equal(all.headers.get("content-type"), "video/mp4");
    assert.equal(all.headers.get("accept-ranges"), "bytes");
    assert.ok(eq(new Uint8Array(await all.arrayBuffer()), MP4));
    // Range(AVPlayer と 同じ 問い合わせ)
    const part = await fetch(videoUrl, { headers: { "x-debug-now": now.toISOString(), range: "bytes=0-1023" } });
    assert.equal(part.status, 206);
    assert.equal(part.headers.get("content-range"), `bytes 0-1023/${MP4.length}`);
    assert.equal(part.headers.get("content-length"), "1024");
    assert.ok(eq(new Uint8Array(await part.arrayBuffer()), MP4.slice(0, 1024)));
    // ポスターは image/jpeg の まま
    const poster = await fetch(p.url, { headers: { "x-debug-now": now.toISOString() } });
    assert.equal(poster.headers.get("content-type"), "image/jpeg");
    await poster.arrayBuffer();

    const fc = await w.json(C, "GET", "/v1/feed", { now });
    assert.deepEqual([fc.posted, fc.pending], [[], []]);
    assert.ok(!JSON.stringify(fc).includes(vShot));
    const mine = await w.json(A, "GET", `/v1/shots/mine?day=${D}`, { now });
    assert.equal(typeof mine.shots[0].videoUrl, "string");
  });

  await t.test("4. 7日 すぎ → cron で mp4 も 消える", async () => {
    const now = T(D1, "10:20");                                        // URL の 署名(10分)の うち
    assert.ok((await w.r2Keys(videoKey())).length === 1);
    const r = await w.scheduled("5 * * * *");
    assert.equal(r.status, 200);
    for (let i = 0; i < 40 && (await w.r2Keys("shots/")).length; i++) await new Promise((res) => setTimeout(res, 250));
    assert.deepEqual(await w.r2Keys("shots/"), [], "R2 に 写真も 動画も のこって いない");
    const f = await w.json(B, "GET", "/v1/feed", { now });
    assert.deepEqual([f.posted, f.pending], [[], []]);
    assert.equal((await w.media(videoUrl, now)).status, 404, "前の URL(まだ 期限内)でも 動画は 無い");
    w.fixture("video_feed_after_cron", f);
  });

  assert.deepEqual([...w.written].sort(), ["video_feed_after_cron", "video_feed_pending", "video_feed_posted", "video_shot_create", "video_shots_mine_sealed", "video_shots_open"]);
});
