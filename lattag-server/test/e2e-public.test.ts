// 鍵垢 / 公開垢(migration 0009 ・ privacy_contract.md)を 最初から 最後まで 1本の 物語で 通す。
// ・本物の Worker を ローカルで 動かす(e2e-harness.ts:`wrangler dev --env dev --local` ・ D1 / R2 は ローカルの 使い捨て)。本番 ・ dev には つながない
// ・A = 公開垢 ・ B = A の 友だち(鍵)・ C = 知らない 人(鍵)・ P / Q = 鍵垢 どうしの 友だち(前と 同じ 返事か を 見る)
// ・返事を `LaterTests/Fixtures/e2e/e2e_public_*.json` に 書き出す(アプリ側の テストが 読む)
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { addDays, at, dayOf } from "../src/clock.ts";
import { FIXTURES, LocalWorker, TZ, b64u, here, stripApp1 } from "./e2e-harness.ts";

const A = "sim_pub_a", B = "sim_pub_b", C = "sim_pub_c", P = "sim_pub_p", Q = "sim_pub_q";
const FULL = stripApp1(new Uint8Array(readFileSync(here("./fixtures/e2e_full.jpg"))));
const BLUR = stripApp1(new Uint8Array(readFileSync(here("./fixtures/e2e_blur.jpg"))));
const eq = (a: Uint8Array, b: Uint8Array) => a.length === b.length && a.every((x, i) => x === b[i]);

/** 値を 型名に かえた 形(キーの 名前 ・ 並び ・ 入れ子 ・ 型)。前の fixture と くらべる */
const shape = (v: unknown): unknown => Array.isArray(v) ? (v.length ? [shape(v[0])] : []) : v && typeof v === "object" ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, shape(x)])) : v === null ? "null" : typeof v;
const oldFixture = (name: string) => JSON.parse(readFileSync(join(FIXTURES, `e2e_${name}.json`), "utf8"));

const w = new LocalWorker();
const api = w.api.bind(w), json = w.json.bind(w), media = w.media.bind(w), fixture = w.fixture.bind(w);

async function shoot(uid: string, now: Date, tags: string[], audience?: "friends" | "public"): Promise<any> {
  const create = await json(uid, "POST", "/v1/shots", { now, json: { client_shot_id: `ls-${uid}-${now.getTime()}`, tags, place_label: "目黒区", ...(audience ? { audience } : {}) } }, 201);
  for (const [step, bytes] of [["full", FULL], ["blur", BLUR]] as const) assert.equal((await api(uid, "PUT", `/v1/shots/${create.shot_id}/${step}`, { now, raw: bytes })).status, 200);
  return create;
}

test("公開垢:承認なしの フォロー → 9:00 後に 公開の 1枚 だけ → 鍵に もどすと 切れる(ローカルの 本物の Worker)", { timeout: 180_000 }, async (t) => {
  await w.start();
  t.after(() => w.stop());
  const D = addDays(dayOf(new Date(), TZ), -10), D1 = addDays(D, 1);
  const T = (day: string, hhmm: string) => at(day, hhmm, TZ);
  w.normalizeFrom(D);
  let pubShot = "", frShot = "";

  await t.test("0. 5人を 作る ・ B は A の 友だち ・ Q は P の 友だち ・ A が 公開に する", async () => {
    for (const [uid, name] of [[A, "あおい"], [B, "ベン"], [C, "ちか"], [P, "ぺこ"], [Q, "きゅう"]]) {
      await json(uid, "POST", "/v1/me", { now: T(D, "12:00"), json: { handle: uid, display_name: name, tags: [{ t: "散歩" }], terms_version: "2026-12-01" } }, 201);
    }
    for (const [owner, guest] of [[A, B], [P, Q]]) {
      const inv = await json(owner, "POST", "/v1/invites", { now: T(D, "12:01"), json: {} }, 201);
      assert.deepEqual(await json(guest, "POST", `/v1/invites/${inv.code}/accept`, { now: T(D, "12:02"), json: {} }), { status: "friends" });
    }
    const me0 = await json(A, "GET", "/v1/me", { now: T(D, "12:03") });
    assert.equal("visibility" in me0, false, "初期は 鍵(キーなし)");
    const v = await json(A, "PUT", "/v1/me/visibility", { now: T(D, "12:04"), json: { visibility: "public", birth_year: 1990 } });
    assert.deepEqual(v, { visibility: "public", changedAt: T(D, "12:04").toISOString() });
    fixture("public_visibility_on", v);
    assert.equal((await json(A, "GET", "/v1/me", { now: T(D, "12:05") })).visibility, "public");
  });

  await t.test("1. C が @ID で 見つけて 承認なしで フォロー ・ 鍵垢の P は 409 private_account", async () => {
    const look = await json(C, "GET", `/v1/users/by-handle/${A}`, { now: T(D, "12:10") });
    assert.equal(look.relation, "none"); assert.equal(look.visibility, "public"); assert.equal("following" in look, false);
    assert.deepEqual(look.tags, [], "友だちで ない 人に タグは 出さない");
    fixture("public_lookup", look);
    const r = await api(C, "POST", "/v1/follows", { now: T(D, "12:11"), json: { uid: A } });
    assert.equal(r.status, 201);
    const fr = await r.json();
    assert.deepEqual(fr, { status: "following" });
    fixture("public_follow", fr);
    const lp = await api(C, "POST", "/v1/follows", { now: T(D, "12:12"), json: { uid: P } });
    assert.equal(lp.status, 409);
    assert.deepEqual(await lp.json(), { error: "private_account" });
    const followers = await json(A, "GET", "/v1/followers", { now: T(D, "12:13") });
    assert.deepEqual(followers.followers.map((u: any) => u.uid), [C]);
    assert.deepEqual(Object.keys(followers), ["followers", "next"], "数は 返さない");
    fixture("public_followers", followers);
    const following = await json(C, "GET", "/v1/following", { now: T(D, "12:13") });
    assert.deepEqual(following.following.map((u: any) => u.uid), [A]);
    fixture("public_following", following);
  });

  await t.test("2. A が 2枚 撮る(公開 / 友だちだけ)・ P も 1枚(鍵垢の public は friends)", async () => {
    const c1 = await shoot(A, T(D, "20:00"), ["夕焼け"]);
    assert.equal(c1.audience, "public", "公開垢の 省略は public");
    fixture("public_shot_create", c1);
    pubShot = c1.shot_id;
    const c2 = await shoot(A, T(D, "20:30"), ["家"], "friends");
    assert.deepEqual(Object.keys(c2), ["shot_id", "unlock_at"], "友だちだけ は 前と 同じ 返事");
    frShot = c2.shot_id;
    const cp = await shoot(P, T(D, "21:00"), ["夜"], "public");
    assert.deepEqual(Object.keys(cp), ["shot_id", "unlock_at"], "鍵垢は public を 送っても friends(前と 同じ 返事)");
    assert.deepEqual(shape(cp), shape(oldFixture("shot_create")));
  });

  await t.test("3. 8:59:C の feed は 消灯 ・ A の プロフィールは locked", async () => {
    const f = await json(C, "GET", "/v1/feed", { now: T(D1, "08:59") });
    assert.deepEqual(f, { lights_off: true });
    assert.deepEqual(f, oldFixture("feed_lights_off"), "前と 同じ");
    const p = await json(C, "GET", `/v1/users/${A}`, { now: T(D1, "08:59") });
    assert.deepEqual(p.recent, { locked: true, shots: [] });
    assert.equal(p.following, true);
    assert.equal(p.coverUrl, null);
    fixture("public_profile_locked", p);
  });

  await t.test("4. 9:00 後 A が ひらいて 2枚 のせる → C の followed に 公開の 1枚 だけ(posted は 空 ・ place null)", async () => {
    await shoot(A, T(D1, "09:30"), ["朝"]); await shoot(A, T(D1, "09:31"), ["朝"]);
    const opened = new Set<string>();
    for (const m of ["09:32", "09:33"]) opened.add((await json(A, "POST", "/v1/shots/open", { now: T(D1, m), json: {} })).opened.id);
    assert.deepEqual([...opened].sort(), [pubShot, frShot].sort());
    const mine = await json(A, "GET", `/v1/shots/mine?day=${D}`, { now: T(D1, "09:34") });
    assert.deepEqual(mine.shots.map((s: any) => [s.id, s.audience ?? "friends"]), [[pubShot, "public"], [frShot, "friends"]]);
    fixture("public_shots_mine", mine);
    for (const id of [pubShot, frShot]) assert.deepEqual(await json(A, "POST", `/v1/shots/${id}/post`, { now: T(D1, "09:40"), json: {} }), { ok: true });

    const now = T(D1, "09:45");
    const f = await json(C, "GET", "/v1/feed", { now });
    assert.deepEqual(f.posted, []); assert.deepEqual(f.pending, []);
    assert.deepEqual(f.followed.map((s: any) => s.id), [pubShot]);
    assert.equal(f.followedNext, null);
    const s = f.followed[0];
    assert.equal(s.place, null, "公開の 道では 場所を 出さない");
    assert.equal(s.owner.uid, A); assert.deepEqual(s.owner.tags, []);
    assert.deepEqual(s.tags, ["夕焼け"]);
    assert.deepEqual(shape({ ...s, place: "目黒区", owner: { ...s.owner, tags: [{ t: "x" }] } }), shape(oldFixture("feed_posted").posted[0]), "posted の 1件と 同じ 形");
    const got = await media(s.url, now);
    assert.ok(got.status === 200 && eq(got.bytes, FULL), "C が 受けとった 画像は A の バイト そのもの");
    assert.ok(!JSON.stringify(f).includes(frShot) && !JSON.stringify(f).includes(b64u(`shots/${A}/${frShot}/full.jpg`)), "友だちだけ の 1枚の 署名 URL は C に 出ない");
    fixture("public_feed_followed", f);

    const p = await json(C, "GET", `/v1/users/${A}`, { now });
    assert.deepEqual(p.recent.shots.map((x: any) => x.id), [pubShot]);
    assert.equal(p.recent.locked, false);
    assert.equal(p.recent.shots[0].place, null);
    assert.equal(p.pins, null); assert.equal(p.stats, undefined);
    assert.ok(!JSON.stringify(p).includes(frShot));
    fixture("public_profile_recent", p);

    const rep = await api(C, "POST", `/v1/shots/${pubShot}/replies`, { now, json: { tag: "いいね" } });
    assert.equal(rep.status, 404, "#で返す は 友だち だけ");

    // 友だちの B は 2枚とも(場所つき ・ followed は 付かない)
    const fb = await json(B, "GET", "/v1/feed", { now });
    assert.deepEqual(fb.posted.map((x: any) => x.id).sort(), [pubShot, frShot].sort());
    assert.ok(fb.posted.every((x: any) => x.place === "目黒区"));
    assert.equal("followed" in fb, false);
    assert.deepEqual(shape({ ...fb, me: oldFixture("feed_posted").me }), shape(oldFixture("feed_posted")), "友だちの feed は 前と 同じ 形(B は きのう 撮って いない ので me だけ 前の 物で うめる)");
    assert.equal((await api(B, "POST", `/v1/shots/${frShot}/replies`, { now, json: { tag: "いいね" } })).status, 201);
    fixture("public_feed_friend", fb);
  });

  await t.test("5. 鍵垢 どうし(P / Q)は 前と 同じ 返事", async () => {
    await shoot(P, T(D1, "10:00"), ["朝"]);
    const op = await json(P, "POST", "/v1/shots/open", { now: T(D1, "10:01"), json: {} });
    assert.deepEqual(shape(op), shape(oldFixture("shots_open_opened")));
    await json(P, "POST", `/v1/shots/${op.opened.id}/post`, { now: T(D1, "10:02"), json: {} });
    const fq = await json(Q, "GET", "/v1/feed", { now: T(D1, "10:05") });
    assert.deepEqual(Object.keys(fq), ["me", "posted", "pending", "next"]);
    assert.deepEqual(shape({ ...fq, me: oldFixture("feed_posted").me }), shape(oldFixture("feed_posted")), "鍵垢の feed は 前と 同じ 形(キーの 並びまで)");
    const look = await json(C, "GET", `/v1/users/by-handle/${P}`, { now: T(D1, "10:06") });
    assert.deepEqual(shape(look), shape(oldFixture("friends_lookup_none")));
    const prof = await json(C, "GET", `/v1/users/${P}`, { now: T(D1, "10:06") });
    assert.deepEqual(shape(prof), shape(oldFixture("friends_profile_none")));
    const mineP = await json(P, "GET", `/v1/shots/mine?day=${D}`, { now: T(D1, "10:07") });
    assert.deepEqual(shape(mineP), shape(oldFixture("shots_mine_opened")));
  });

  await t.test("6. A が 鍵に もどす → C の フォローは 消え(知らせない)・ feed / プロフィールから 消える", async () => {
    const v = await json(A, "PUT", "/v1/me/visibility", { now: T(D1, "11:00"), json: { visibility: "private" } });
    assert.equal(v.visibility, "private");
    fixture("public_visibility_off", v);
    const now = T(D1, "11:05");
    const f = await json(C, "GET", "/v1/feed", { now });
    assert.deepEqual(Object.keys(f), ["me", "posted", "pending", "next"], "だれも フォローして いない ので 前と 同じ 形");
    assert.ok(!JSON.stringify(f).includes(pubShot));
    fixture("public_feed_after_private", f);
    assert.deepEqual((await json(C, "GET", "/v1/following", { now })).following, []);
    assert.deepEqual((await json(A, "GET", "/v1/followers", { now })).followers, []);
    const p = await json(C, "GET", `/v1/users/${A}`, { now });
    for (const k of ["visibility", "following", "recent"]) assert.equal(k in p, false, k);
    assert.deepEqual(shape(p), shape(oldFixture("friends_profile_none")));
    fixture("public_profile_after_private", p);
    assert.equal((await api(C, "POST", "/v1/follows", { now, json: { uid: A } })).status, 409);
    // 友だちの B は ずっと 2枚とも
    assert.deepEqual((await json(B, "GET", "/v1/feed", { now })).posted.map((x: any) => x.id).sort(), [pubShot, frShot].sort());
  });

  await t.test("7. また 公開に しても C は 自動で 戻らない ・ 前の 写真も 公開に 戻らない → C が また フォロー → A が C を ブロック → 切れる", async () => {
    await json(A, "PUT", "/v1/me/visibility", { now: T(D1, "12:00"), json: { visibility: "public", birth_year: 1990 } });
    const now = T(D1, "12:05");
    assert.deepEqual((await json(A, "GET", "/v1/followers", { now })).followers, []);
    const p = await json(C, "GET", `/v1/users/${A}`, { now });
    assert.equal("following" in p, false);
    assert.deepEqual(p.recent, { locked: false, shots: [] }, "前の 写真は 友だちだけ の まま");
    assert.equal((await api(C, "POST", "/v1/follows", { now, json: { uid: A } })).status, 201);
    // 1枚だけ 公開に もどす(本人が あとから 変える)
    assert.deepEqual(await json(A, "POST", `/v1/shots/${pubShot}/audience`, { now, json: { audience: "public" } }), { ok: true, audience: "public" });
    assert.deepEqual((await json(C, "GET", "/v1/feed", { now: T(D1, "12:06") })).followed.map((x: any) => x.id), [pubShot]);

    assert.deepEqual(await json(A, "POST", "/v1/blocks", { now: T(D1, "12:10"), json: { uid: C } }), { ok: true });
    const after = T(D1, "12:11");
    assert.deepEqual((await json(A, "GET", "/v1/followers", { now: after })).followers, []);
    assert.equal((await api(C, "POST", "/v1/follows", { now: after, json: { uid: A } })).status, 404);
    assert.equal((await api(C, "GET", `/v1/users/${A}`, { now: after })).status, 404);
    const f = await json(C, "GET", "/v1/feed", { now: after });
    assert.ok(!JSON.stringify(f).includes(pubShot));
    fixture("public_feed_blocked", f);
  });

  assert.deepEqual(w.written.sort(), ["public_feed_after_private", "public_feed_blocked", "public_feed_followed", "public_feed_friend", "public_follow", "public_followers", "public_following",
    "public_lookup", "public_profile_after_private", "public_profile_locked", "public_profile_recent", "public_shot_create", "public_shots_mine", "public_visibility_off", "public_visibility_on"]);
});
