// 段階34:友だちの 写真が 共有されて 見られる まで を、最初から 最後まで 1本の 物語で 通す。
// ・本物の Worker を ローカルで 動かす(起動の 部品は e2e-harness.ts:`wrangler dev --env dev --local` ・ D1 / R2 は ローカルの 使い捨て)。
//   本番 ・ dev の workers.dev には 一切 つながない
// ・本人は ENV dev / test だけで 効く X-Dev-Uid(+ X-Admin-Token)、時刻は X-Debug-Now
// ・7日 すぎの 片づけは 本物の scheduled(cron)を ローカルで 起こす(`/__scheduled`)。cron は 本物の 時計で 動くので、
//   物語の 日付は「今日の 10日前」に 置く(写真の 7日の 期限は もう すぎて いる)
// ・途中の 本物の 返事を `LaterTests/Fixtures/e2e/*.json` に 書き出す(日付は 2026-12-01 起点に ずらし、ID ・ 署名は 決まった 値に 置きかえる)。
//   アプリ側の `StageE2EFeedContractTests` が それを アプリの 型で 読む(形が ずれたら そこが 落ちる)
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { addDays, at, dayOf } from "../src/clock.ts";
import { hasExif, isJpeg } from "../src/exif.ts";
import { LocalWorker, TZ, b64u, here, stripApp1 } from "./e2e-harness.ts";

const A = "sim_e2e_a", B = "sim_e2e_b", C = "sim_e2e_c", E = "sim_e2e_e";        // E = はじめから A の 友だち(cron の あと を 見る 人)

// ---- 画像:カメラの 出力(EXIF つき)→ アプリが EXIF を 取った 物を 送る ----
const RAW_FULL = new Uint8Array(readFileSync(here("./fixtures/e2e_full.jpg")));
const RAW_BLUR = new Uint8Array(readFileSync(here("./fixtures/e2e_blur.jpg")));
const FULL_A = stripApp1(RAW_FULL), BLUR_A = stripApp1(RAW_BLUR);
// B の 写真は バイトを 1つ かえて A と 見分ける(コメント COM を 足す)
const withComment = (b: Uint8Array, s: string) => { const t = new TextEncoder().encode(s); const seg = [0xff, 0xfe, 0, t.length + 2, ...t]; return new Uint8Array([0xff, 0xd8, ...seg, ...b.slice(2)]); };
const FULL_B = withComment(FULL_A, "b"), BLUR_B = withComment(BLUR_A, "b");
// ---- ローカルの Worker(e2e-harness.ts)----
const w = new LocalWorker();
const api = w.api.bind(w), json = w.json.bind(w), media = w.media.bind(w), r2Keys = w.r2Keys.bind(w), r2Get = w.r2Get.bind(w), fixture = w.fixture.bind(w);
const written = w.written;

// ---- アプリと 同じ 道で 撮る(LattagShotSync / LattagBackgroundUpload:POST /v1/shots → PUT full → PUT blur)----
async function shootLikeApp(uid: string, now: Date, full: Uint8Array, blur: Uint8Array, tags: string[]): Promise<{ id: string; create: any }> {
  const createBody = { client_shot_id: `ls-${now.getTime()}`, tags, place_label: "目黒区" };   // QueuedShot.createBody と 同じ 形
  const create = await json(uid, "POST", "/v1/shots", { now, json: createBody }, 201);
  assert.equal(typeof create.shot_id, "string");
  // 二重送信(前と 裏で 2回)は 同じ 1枚
  const again = await json(uid, "POST", "/v1/shots", { now: new Date(now.getTime() + 1000), json: createBody }, 200);
  assert.equal(again.shot_id, create.shot_id);
  for (const [step, bytes] of [["full", full], ["blur", blur]] as const) {
    const r = await api(uid, "PUT", `/v1/shots/${create.shot_id}/${step}`, { now, raw: bytes });
    assert.equal(r.status, 200, `PUT ${step} → ${r.status} ${await r.text()}`);
  }
  return { id: create.shot_id, create };
}
const eq = (a: Uint8Array, b: Uint8Array) => a.length === b.length && a.every((x, i) => x === b[i]);

test("友だちの 写真が 共有されて 見られる まで(ローカルの 本物の Worker)", { timeout: 180_000 }, async (t) => {
  await w.start();
  t.after(() => w.stop());

  // 物語の「きのう」= 今日の 10日前(日本時間)。cron は 本物の 時計で 動く ので、写真の 7日は もう すぎて いる
  const today0 = dayOf(new Date(), TZ);
  const D = addDays(today0, -10), D1 = addDays(D, 1);
  const T = (day: string, hhmm: string) => at(day, hhmm, TZ);
  w.normalizeFrom(D);

  let aShot = "", bShot = "", aFullUrl = "", aFullUrlAt = new Date(0);

  await t.test("0. A ・ B ・ C ・ E を 作る ・ E は はじめから A の 友だち", async () => {
    for (const [uid, name] of [[A, "あおい"], [B, "ベン"], [C, "ちか"], [E, "えま"]]) {
      await json(uid, "POST", "/v1/me", { now: T(D, "12:00"), json: { handle: `${uid}`, display_name: name, tags: [{ t: "散歩" }], terms_version: "2026-12-01" } }, 201);
    }
    const inv = await json(A, "POST", "/v1/invites", { now: T(D, "12:01"), json: {} }, 201);
    assert.equal(inv.kind, "direct");
    assert.deepEqual(await json(E, "POST", `/v1/invites/${inv.code}/accept`, { now: T(D, "12:05"), json: {} }), { status: "friends" });
  });

  await t.test("1. A が きのうの 20:00 に 撮る(アプリと 同じ 道 ・ EXIF つきは 断られる)", async () => {
    assert.ok(isJpeg(RAW_FULL) && hasExif(RAW_FULL), "カメラの 出力は EXIF つき の はず");
    assert.ok(isJpeg(FULL_A) && !hasExif(FULL_A) && !hasExif(BLUR_A), "アプリが 送る 写真は EXIF なし");
    const now = T(D, "20:00");
    const createBody = { client_shot_id: `ls-${now.getTime()}`, tags: ["夕焼け"], place_label: "目黒区" };
    const create = await json(A, "POST", "/v1/shots", { now, json: createBody }, 201);
    fixture("shot_create", create);
    aShot = create.shot_id;
    // EXIF つき(位置情報が まざる かも しれない 物)は 受けとらない
    const bad = await api(A, "PUT", `/v1/shots/${aShot}/full`, { now, raw: RAW_FULL });
    assert.equal(bad.status, 400);
    assert.equal((await bad.json() as any).error, "exif_not_allowed");
    assert.deepEqual(await r2Keys(`shots/${A}/`), [], "断った 写真は R2 に 置かない");
    for (const [step, bytes] of [["full", FULL_A], ["blur", BLUR_A]] as const) assert.equal((await api(A, "PUT", `/v1/shots/${aShot}/${step}`, { now, raw: bytes })).status, 200);
    // R2 に 置かれた 物は 送った バイト と 同じ
    assert.deepEqual((await r2Keys(`shots/${A}/`)).sort(), [`shots/${A}/${aShot}/blur.jpg`, `shots/${A}/${aShot}/full.jpg`]);
    assert.ok(eq((await r2Get(`shots/${A}/${aShot}/full.jpg`))!, FULL_A));
    // 持ち主にも sealed の 間は URL を 出さない
    const mine = await json(A, "GET", `/v1/shots/mine?day=${D}`, { now: T(D, "20:01") });
    assert.equal(mine.shots.length, 1);
    assert.equal(mine.shots[0].state, "sealed");
    assert.equal(mine.shots[0].url, null);
    assert.equal(mine.shots[0].hasFull, true);
    fixture("shots_mine_sealed", mine);
    // B も きのうの 21:00 に 1枚(まだ A の 友だちでは ない)
    bShot = (await shootLikeApp(B, T(D, "21:00"), FULL_B, BLUR_B, ["夜"])).id;
  });

  await t.test("2. 8:30 は だれにも 何も 返さない ・ 友だちで ない B ・ C には 9:00 すぎも 見えない", async () => {
    for (const uid of [B, C]) {
      const f = await json(uid, "GET", "/v1/feed", { now: T(D1, "08:30") });
      assert.deepEqual(f, { lights_off: true }, "0:00〜9:00 は 写真も ぼかしも 返さない(今の 決まり)");
      if (uid === B) fixture("feed_lights_off", f);
    }
    for (const uid of [B, C]) {
      const f = await json(uid, "GET", "/v1/feed", { now: T(D1, "09:05") });
      assert.deepEqual(f.posted, []);
      assert.deepEqual(f.pending, [], "友だちに なる 前は ぼかしも 見せない");
      assert.ok(!JSON.stringify(f).includes(aShot) && !JSON.stringify(f).includes(A), "A の 写真 ・ 名前 ・ タグが どこにも ない");
      if (uid === B) fixture("feed_not_friend", f);
    }
    assert.equal((await api(B, "POST", `/v1/shots/${aShot}/replies`, { now: T(D1, "09:06"), json: { tag: "いいね" } })).status, 404);
  });

  await t.test("2b. B が A の 招待リンク(direct)を 受けて 友だち → ぼかし だけ 見える ・ C は 何も 見えない", async () => {
    const inv = await json(A, "POST", "/v1/invites", { now: T(D1, "09:08"), json: {} });
    assert.equal(inv.kind, "direct");
    assert.deepEqual(await json(B, "POST", `/v1/invites/${inv.code}/accept`, { now: T(D1, "09:10"), json: {} }), { status: "friends" });
    const friends = await json(B, "GET", "/v1/friends", { now: T(D1, "09:11") });
    assert.deepEqual(friends.friends.map((u: any) => u.uid), [A]);
    fixture("friends", friends);

    const now = T(D1, "09:15");
    const f = await json(B, "GET", "/v1/feed", { now });
    assert.deepEqual(f.posted, []);
    assert.equal(f.pending.length, 1);
    const p = f.pending[0];
    assert.equal(p.id, aShot);
    assert.equal(p.owner.uid, A);
    assert.equal(p.place, "目黒区");
    assert.equal(p.url, undefined, "フルの URL は ない");
    assert.equal(p.tags, undefined, "「まだ」には タグを 送らない(F-C-05)");
    assert.equal(p.takenAt, undefined, "撮った 時刻も 送らない");
    assert.ok(!JSON.stringify(f).includes(b64u(`shots/${A}/${aShot}/full.jpg`)), "フルの 画像の 鍵が どこにも ない");
    const blur = await media(p.blurUrl, now);
    assert.equal(blur.status, 200);
    assert.ok(eq(blur.bytes, BLUR_A), "ぼかしは A が 上げた ぼかし そのもの");
    assert.equal((await api(B, "POST", `/v1/shots/${aShot}/replies`, { now, json: { tag: "いいね" } })).status, 404, "ひらいて いない 写真には 返せない");
    fixture("feed_pending", f);

    const fc = await json(C, "GET", "/v1/feed", { now });
    assert.deepEqual([fc.posted, fc.pending], [[], []]);
  });

  await t.test("3. 9:00 すぎ ・ B が まだ 撮って いない:B の きのうは ひらかない ・ A の 写真も ぼかし だけ", async () => {
    const now = T(D1, "09:20");
    const open = await json(B, "POST", "/v1/shots/open", { now, json: {} });
    assert.deepEqual(open, { opened: null }, "今日 撮った 枚数 − ひらいた 枚数 = 0");
    fixture("shots_open_nothing", open);
    const mine = await json(B, "GET", `/v1/shots/mine?day=${D}`, { now });
    assert.equal(mine.shots[0].state, "sealed");
    assert.equal(mine.shots[0].url, null);
    const f = await json(B, "GET", "/v1/feed", { now });
    assert.deepEqual(f.posted, []);
    assert.deepEqual(f.pending.map((p: any) => p.id), [aShot]);
  });

  await t.test("4. B が 撮って open → B の きのうが ひらく ・ A が 撮って ひらいて のせる → B に A の フル画像が 届く(同じ バイト ・ EXIF なし)", async () => {
    await shootLikeApp(B, T(D1, "10:00"), FULL_B, BLUR_B, ["朝"]);
    const open = await json(B, "POST", "/v1/shots/open", { now: T(D1, "10:01"), json: {} });
    assert.equal(open.opened.id, bShot, "ひらくのは B 自身の きのうの 1枚");
    assert.equal(open.opened.state, "opened");
    const own = await media(open.opened.url, T(D1, "10:01"));
    assert.ok(own.status === 200 && eq(own.bytes, FULL_B));
    fixture("shots_open_opened", open);
    assert.deepEqual(await json(B, "POST", "/v1/shots/open", { now: T(D1, "10:02"), json: {} }), { opened: null }, "1枚 撮って ひらけるのは 1枚");
    const bMine = await json(B, "GET", `/v1/shots/mine?day=${D}`, { now: T(D1, "10:02") });
    assert.equal(bMine.shots[0].state, "opened");
    assert.ok(typeof bMine.shots[0].url === "string");
    fixture("shots_mine_opened", bMine);

    // B が 撮っても、A が のせる まで A の 写真は ぼかし だけ(友だちの 写真は 持ち主が のせて はじめて 見える)
    let f = await json(B, "GET", "/v1/feed", { now: T(D1, "10:03") });
    assert.deepEqual(f.posted, []);
    assert.deepEqual(f.pending.map((p: any) => p.id), [aShot]);

    await shootLikeApp(A, T(D1, "10:30"), FULL_A, BLUR_A, ["朝"]);
    const aOpen = await json(A, "POST", "/v1/shots/open", { now: T(D1, "10:31"), json: {} });
    assert.equal(aOpen.opened.id, aShot);
    // ひらいた だけ(のせて いない)は まだ ぼかし
    f = await json(B, "GET", "/v1/feed", { now: T(D1, "10:35") });
    assert.deepEqual(f.posted, []);
    assert.deepEqual(f.pending.map((p: any) => p.id), [aShot]);

    // のせる(LattagReveal.sync(.post) と 同じ:POST /v1/shots/:id/post)
    assert.deepEqual(await json(A, "POST", `/v1/shots/${aShot}/post`, { now: T(D1, "10:40"), json: {} }), { ok: true });
    aFullUrlAt = T(D1, "10:45");
    f = await json(B, "GET", "/v1/feed", { now: aFullUrlAt });
    assert.equal(f.posted.length, 1);
    assert.deepEqual(f.pending, [], "のせた 人は「まだ」から 外れる");
    const p = f.posted[0];
    assert.equal(p.id, aShot);
    assert.equal(p.owner.uid, A);
    assert.deepEqual(p.tags, ["夕焼け"]);
    assert.equal(p.place, "目黒区");
    assert.equal(p.takenAt, T(D, "20:00").toISOString());
    const got = await media(p.url, aFullUrlAt);
    assert.equal(got.status, 200);
    assert.ok(eq(got.bytes, FULL_A), "B が 受けとった 画像は A が 上げた バイト そのもの");
    assert.ok(!hasExif(got.bytes), "EXIF は ない");
    aFullUrl = p.url;
    fixture("feed_posted", f);

    // 友だちの E にも 同じ 1枚。C には 何も ない
    const fe = await json(E, "GET", "/v1/feed", { now: aFullUrlAt });
    assert.deepEqual(fe.posted.map((x: any) => x.id), [aShot]);
    const fc = await json(C, "GET", "/v1/feed", { now: aFullUrlAt });
    assert.deepEqual([fc.posted, fc.pending], [[], []]);
    assert.ok(!JSON.stringify(fc).includes(aShot));
  });

  await t.test("5. 友だちを 外す / ブロック → 見えなく なる", async () => {
    assert.equal((await api(B, "DELETE", `/v1/friends/${A}`, { now: T(D1, "11:00") })).status, 204);
    let f = await json(B, "GET", "/v1/feed", { now: T(D1, "11:01") });
    assert.deepEqual([f.posted, f.pending], [[], []]);
    assert.equal((await api(B, "POST", `/v1/shots/${aShot}/replies`, { now: T(D1, "11:01"), json: { tag: "いいね" } })).status, 404);
    // 前に わたした 署名つき URL は 10分で 切れる(切れた あとは 403)
    assert.equal((await media(aFullUrl, new Date(aFullUrlAt.getTime() + 11 * 60_000))).status, 403);
    fixture("feed_unfriended", f);

    // 同じ リンクでは もどれない → A が 作りなおした リンクで もう一度 友だち → また 見える
    const old = await json(A, "POST", "/v1/invites", { now: T(D1, "11:02"), json: {} });
    assert.equal((await api(B, "POST", `/v1/invites/${old.code}/accept`, { now: T(D1, "11:03"), json: {} })).status, 404);
    const fresh = await json(A, "POST", "/v1/invites", { now: T(D1, "11:04"), json: { regenerate: true } }, 201);
    assert.deepEqual(await json(B, "POST", `/v1/invites/${fresh.code}/accept`, { now: T(D1, "11:05"), json: {} }), { status: "friends" });
    f = await json(B, "GET", "/v1/feed", { now: T(D1, "11:06") });
    assert.deepEqual(f.posted.map((x: any) => x.id), [aShot]);

    // A が B を ブロック → B には 何も 見えない(友だちも 切れる)
    assert.deepEqual(await json(A, "POST", "/v1/blocks", { now: T(D1, "11:10"), json: { uid: B } }), { ok: true });
    f = await json(B, "GET", "/v1/feed", { now: T(D1, "11:11") });
    assert.deepEqual([f.posted, f.pending], [[], []]);
    assert.ok(!JSON.stringify(f).includes(aShot));
    assert.deepEqual((await json(B, "GET", "/v1/friends", { now: T(D1, "11:11") })).friends, []);
    assert.equal((await api(B, "GET", `/v1/users/${A}`, { now: T(D1, "11:11") })).status, 404);
    fixture("feed_blocked", f);
  });

  await t.test("6. 7日 すぎ → cron で 消える(feed にも R2 にも 無い)", async () => {
    const now = T(D1, "11:30");
    let f = await json(E, "GET", "/v1/feed", { now });
    assert.deepEqual(f.posted.map((x: any) => x.id), [aShot], "cron の 前は E に 見えて いる");
    const url = f.posted[0].url;
    assert.ok((await r2Keys(`shots/${A}/`)).length > 0);

    // 本物の scheduled を ローカルで 起こす(本物の 時計 = 物語の 10日 あと)
    const r = await w.scheduled("5 * * * *");
    assert.equal(r.status, 200);
    for (let i = 0; i < 40 && (await r2Keys("shots/")).length; i++) await new Promise((res) => setTimeout(res, 250));
    assert.deepEqual(await r2Keys("shots/"), [], "R2 に 写真が のこって いない");

    f = await json(E, "GET", "/v1/feed", { now });
    assert.deepEqual([f.posted, f.pending], [[], []]);
    assert.ok(!JSON.stringify(f).includes(aShot));
    assert.equal((await media(url, now)).status, 404, "前の URL(まだ 期限内)でも 画像は 無い");
    const mine = await json(A, "GET", `/v1/shots/mine?day=${D}`, { now });
    assert.deepEqual(mine.shots, [], "持ち主の 一覧からも 消える");
    fixture("feed_after_cron", f);
  });

  // 書き出した 物の 一覧(アプリ側の テストが 読む)
  assert.deepEqual(written.sort(), ["feed_after_cron", "feed_blocked", "feed_lights_off", "feed_not_friend", "feed_pending", "feed_posted", "feed_unfriended",
    "friends", "shot_create", "shots_mine_opened", "shots_mine_sealed", "shots_open_nothing", "shots_open_opened"]);
});
