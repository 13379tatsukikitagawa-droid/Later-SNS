// 段階35:友だちの 申請 → 承認 → 一覧 → 外す を、最初から 最後まで 1本の 物語で 通す。
// ・本物の Worker を ローカルで 動かす(起動の 部品は e2e-harness.ts:`wrangler dev --env dev --local` ・ D1 / R2 は ローカルの 使い捨て)。
//   本番 ・ dev の workers.dev には 一切 つながない
// ・本人は X-Dev-Uid(+ X-Admin-Token)、時刻は X-Debug-Now
// ・途中の 本物の 返事を `LaterTests/Fixtures/e2e/e2e_friends_*.json` に 書き出す(日付 ・ ID ・ 署名は 決まった 値に ならす)。
//   アプリ側の `StageE2EFriendsContractTests` が それを アプリの 型で 読み、申請中 / 友だち / 何も なし が 正しく なるかを 見る
// 決まり:5 = LINE / QR(direct)は すぐ 友だち、ストーリーの リンク(story)は 申請 → 承認 ・ 6 = 友だちに なる 前は 写真を 見せない ・ 3 = 友だちの 数を 出さない
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { addDays, at, dayOf } from "../src/clock.ts";
import { apnsPayload } from "../src/apns.ts";
import { PUSH_TEXT, type PushKind } from "../src/push.ts";
import { LocalWorker, TZ, here, stripApp1 } from "./e2e-harness.ts";

const A = "sim_fr_a", B = "sim_fr_b", C = "sim_fr_c";
const HANDLE: Record<string, string> = { [A]: "fr_aoi", [B]: "fr_ben", [C]: "fr_chika" };
const NAME: Record<string, string> = { [A]: "あおい", [B]: "ベン", [C]: "ちか" };

const FULL = stripApp1(new Uint8Array(readFileSync(here("./fixtures/e2e_full.jpg"))));
const BLUR = stripApp1(new Uint8Array(readFileSync(here("./fixtures/e2e_blur.jpg"))));

const w = new LocalWorker();
const api = w.api.bind(w), json = w.json.bind(w), fixture = w.fixture.bind(w);

/** 友だち前に 出しては いけない 物が ない(タグは 空 ・ カバー ・ ピン ・ 数は 無い) */
function assertStranger(card: any, what: string) {
  assert.deepEqual(card.tags, [], `${what}:タグは 空`);
  assert.ok(card.coverUrl == null, `${what}:カバーの URL は 無い`);
  assert.ok(card.coverTakenAt == null, `${what}:カバーの 日も 無い`);
  assert.ok(card.pins == null, `${what}:ピンは 無い`);
  assert.equal(card.stats, undefined, `${what}:枚数は 無い`);
  assert.ok(!JSON.stringify(card).includes("/m/c2hvdHMv"), `${what}:写真(shots/…)の 署名つき URL が どこにも ない`);
}
const uids = (list: any[]) => list.map((u: any) => u.uid ?? u.user?.uid).sort();

test("友だちの 申請 → 承認 → 一覧 → 外す(ローカルの 本物の Worker)", { timeout: 180_000 }, async (t) => {
  await w.start();
  t.after(() => w.stop());

  const D = addDays(dayOf(new Date(), TZ), -10), D1 = addDays(D, 1);
  const T = (day: string, hhmm: string) => at(day, hhmm, TZ);
  w.normalizeFrom(D);
  let aShot = "";

  await t.test("0. A ・ B ・ C を 作る(@ID つき)・ A は のせた 写真を カバーと ピンに する", async () => {
    for (const u of [A, B, C]) {
      await json(u, "POST", "/v1/me", { now: T(D, "12:00"), json: { handle: HANDLE[u], display_name: NAME[u], tags: [{ t: "散歩" }], terms_version: "2026-12-01" } }, 201);
    }
    // A:きのう 撮る → きょう 撮って ひらく → のせる → カバー ・ ピン(友だちには 見える 写真を 用意して、友だち前に 出ない ことを 確かめる)
    const shoot = async (now: Date) => {
      const c = await json(A, "POST", "/v1/shots", { now, json: { client_shot_id: `ls-${now.getTime()}`, tags: ["夕焼け"], place_label: "目黒区" } }, 201);
      for (const [step, bytes] of [["full", FULL], ["blur", BLUR]] as const) assert.equal((await api(A, "PUT", `/v1/shots/${c.shot_id}/${step}`, { now, raw: bytes })).status, 200);
      return c.shot_id as string;
    };
    aShot = await shoot(T(D, "20:00"));
    await shoot(T(D1, "09:30"));
    assert.equal((await json(A, "POST", "/v1/shots/open", { now: T(D1, "09:31"), json: {} })).opened.id, aShot);
    assert.deepEqual(await json(A, "POST", `/v1/shots/${aShot}/post`, { now: T(D1, "09:32"), json: {} }), { ok: true });
    await json(A, "PATCH", "/v1/me", { now: T(D1, "09:33"), json: { coverPhotoId: aShot } });
    assert.equal((await api(A, "POST", `/v1/shots/${aShot}/pin`, { now: T(D1, "09:34"), json: {} })).status, 200);
    const own = await json(A, "GET", `/v1/users/${A}`, { now: T(D1, "09:35") });
    assert.equal(typeof own.coverUrl, "string", "本人には カバーが ある");
    assert.equal(own.pins.length, 1);
  });

  await t.test("1. B が @ID で A を さがす → 友だち前:タグ ・ カバー ・ ピン ・ 写真が ない(決まり6)", async () => {
    const now = T(D1, "10:00");
    const hit = await json(B, "GET", `/v1/users/by-handle/@${HANDLE[A].toUpperCase()}`, { now });
    assert.equal(hit.uid, A);
    assert.equal(hit.handle, HANDLE[A]);
    assert.equal(hit.relation, "none");
    assertStranger(hit, "by-handle");
    fixture("friends_lookup_none", hit);
    const prof = await json(B, "GET", `/v1/users/${A}`, { now });
    assert.equal(prof.relation, "none");
    assertStranger(prof, "/users");
    fixture("friends_profile_none", prof);
    // 前方一致では 見つからない(名簿を 抜かれない)
    assert.equal((await api(B, "GET", "/v1/users/by-handle/fr_ao", { now })).status, 404);
  });

  await t.test("2. B → A に 申請:A の(受けた)に B ・ B の(出した)に A ・ 2度目は 1つの まま ・ 通知に content-available が ない", async () => {
    const sent = await json(B, "POST", "/v1/friend-requests", { now: T(D1, "10:05"), json: { to_uid: A } }, 201);
    assert.equal(sent.status, "requested");
    assert.equal(typeof sent.id, "string");
    fixture("friends_send_requested", sent);
    const again = await json(B, "POST", "/v1/friend-requests", { now: T(D1, "10:06"), json: { to_uid: A } }, 200);
    assert.deepEqual(again, { status: "requested" }, "申請ずみ");

    const inbox = await json(A, "GET", "/v1/friend-requests?box=in", { now: T(D1, "10:07") });
    assert.deepEqual(inbox.requests.map((r: any) => [r.id, r.user.uid]), [[sent.id, B]]);
    assertStranger(inbox.requests[0].user, "受けた 申請の 人");
    fixture("friends_requests_in", inbox);
    const outbox = await json(B, "GET", "/v1/friend-requests?box=out", { now: T(D1, "10:07") });
    assert.deepEqual(outbox.requests.map((r: any) => r.user.uid), [A]);
    assertStranger(outbox.requests[0].user, "出した 申請の 人");
    fixture("friends_requests_out", outbox);
    assert.deepEqual((await json(A, "GET", "/v1/friend-requests?box=out", { now: T(D1, "10:07") })).requests, []);

    // 見える 関係:B から = 申請中 ・ A から = 来ている
    const bSees = await json(B, "GET", `/v1/users/by-handle/${HANDLE[A]}`, { now: T(D1, "10:08") });
    assert.equal(bSees.relation, "requested");
    assertStranger(bSees, "申請中");
    fixture("friends_lookup_requested", bSees);
    const aSees = await json(A, "GET", `/v1/users/by-handle/${HANDLE[B]}`, { now: T(D1, "10:08") });
    assert.equal(aSees.relation, "incoming");
    fixture("friends_lookup_incoming", aSees);

    // 申請 ・ 承認 ・ 招待の 通知の 中身(本物の 文で 組む):裏で 起こさない
    for (const kind of ["request", "accepted", "invite_accepted"] as PushKind[]) {
      const p: any = apnsPayload({ ...PUSH_TEXT[kind](NAME[B]), kind, fromUid: B });
      assert.equal(p.aps["content-available"], undefined, `${kind} に content-available`);
      assert.equal(p.fromUid, B);
      assert.ok(p.aps.alert.body.includes(NAME[B]));
    }
  });

  await t.test("3. A が 承認 → おたがいの /v1/friends に 出る(数は 返さない)・ 2度目の 承認は 404", async () => {
    const id = (await json(A, "GET", "/v1/friend-requests?box=in", { now: T(D1, "10:10") })).requests[0].id;
    const ok = await json(A, "POST", `/v1/friend-requests/${id}/accept`, { now: T(D1, "10:10"), json: {} });
    assert.deepEqual(ok, { status: "friends" });
    fixture("friends_accept", ok);
    assert.equal((await api(A, "POST", `/v1/friend-requests/${id}/accept`, { now: T(D1, "10:11"), json: {} })).status, 404, "2度目の 承認");
    const fa = await json(A, "GET", "/v1/friends", { now: T(D1, "10:12") });
    const fb = await json(B, "GET", "/v1/friends", { now: T(D1, "10:12") });
    assert.deepEqual(uids(fa.friends), [B]);
    assert.deepEqual(uids(fb.friends), [A]);
    for (const f of [fa, fb]) assert.deepEqual(Object.keys(f).sort(), ["friends", "next"], "人数(total / count)は 返さない");
    assert.deepEqual(fb.friends[0].tags, [{ t: "散歩" }], "友だちには タグが 見える");
    fixture("friends_list_b", fb);
    // 申請の 一覧から 消える ・ 関係は friend ・ カバーと ピンが 見える
    assert.deepEqual((await json(A, "GET", "/v1/friend-requests?box=in", { now: T(D1, "10:12") })).requests, []);
    assert.deepEqual((await json(B, "GET", "/v1/friend-requests?box=out", { now: T(D1, "10:12") })).requests, []);
    const prof = await json(B, "GET", `/v1/users/${A}`, { now: T(D1, "10:13") });
    assert.equal(prof.relation, "friend");
    assert.equal(typeof prof.coverUrl, "string");
    assert.equal(prof.pins.length, 1);
    const hit = await json(B, "GET", `/v1/users/by-handle/${HANDLE[A]}`, { now: T(D1, "10:13") });
    assert.equal(hit.relation, "friend");
    fixture("friends_lookup_friend", hit);
    // もう 友だちに 申請 → 409 already_friends
    const dup = await api(B, "POST", "/v1/friend-requests", { now: T(D1, "10:14"), json: { to_uid: A } });
    assert.equal(dup.status, 409);
    assert.equal((await dup.json() as any).error, "already_friends");
  });

  await t.test("4. 断る:C → A → A が 断る → C の 出した 一覧から 消え、関係は none(今の 決まり)・ C は もう一度 申請 できる", async () => {
    const sent = await json(C, "POST", "/v1/friend-requests", { now: T(D1, "10:20"), json: { to_uid: A } }, 201);
    assert.deepEqual(await json(A, "POST", `/v1/friend-requests/${sent.id}/decline`, { now: T(D1, "10:21"), json: {} }), { ok: true });
    assert.equal((await api(A, "POST", `/v1/friend-requests/${sent.id}/decline`, { now: T(D1, "10:21"), json: {} })).status, 404, "2度目の 断る");
    assert.equal((await api(A, "POST", `/v1/friend-requests/${sent.id}/accept`, { now: T(D1, "10:21"), json: {} })).status, 404, "断った あとの 承認");
    assert.deepEqual((await json(A, "GET", "/v1/friend-requests?box=in", { now: T(D1, "10:22") })).requests, []);
    // C には 何も 届かない(通知を 呼ばない ・ test/social.test.ts)。C から 見える 状態は「申請中」では なく「何も なし」
    assert.deepEqual((await json(C, "GET", "/v1/friend-requests?box=out", { now: T(D1, "10:22") })).requests, []);
    const cSees = await json(C, "GET", `/v1/users/by-handle/${HANDLE[A]}`, { now: T(D1, "10:22") });
    assert.equal(cSees.relation, "none");
    assertStranger(cSees, "断られた あと");
    fixture("friends_lookup_after_decline", cSees);
    assert.deepEqual((await json(C, "GET", "/v1/friends", { now: T(D1, "10:22") })).friends, []);
    // 今の 決まり:ふつうの 申請は 断られた あとも もう一度 出せる(201)→ A が また 断る
    const again = await json(C, "POST", "/v1/friend-requests", { now: T(D1, "10:23"), json: { to_uid: A } }, 201);
    assert.equal(again.status, "requested");
    assert.deepEqual(await json(A, "POST", `/v1/friend-requests/${again.id}/decline`, { now: T(D1, "10:24"), json: {} }), { ok: true });
  });

  await t.test("5. 取り消し:C → B → C が DELETE /v1/friend-requests/to/:uid → B の 一覧から 消える", async () => {
    await json(C, "POST", "/v1/friend-requests", { now: T(D1, "10:30"), json: { to_uid: B } }, 201);
    assert.deepEqual(uids((await json(B, "GET", "/v1/friend-requests?box=in", { now: T(D1, "10:31") })).requests), [C]);
    const del = await json(C, "DELETE", `/v1/friend-requests/to/${B}`, { now: T(D1, "10:32") });
    assert.deepEqual(del, { ok: true });
    fixture("friends_cancel", del);
    assert.equal((await api(C, "DELETE", `/v1/friend-requests/to/${B}`, { now: T(D1, "10:33") })).status, 404, "待って いる 申請が もう ない");
    assert.deepEqual((await json(B, "GET", "/v1/friend-requests?box=in", { now: T(D1, "10:33") })).requests, []);
    assert.deepEqual((await json(C, "GET", "/v1/friend-requests?box=out", { now: T(D1, "10:33") })).requests, []);
    assert.equal((await json(C, "GET", `/v1/users/by-handle/${HANDLE[B]}`, { now: T(D1, "10:33") })).relation, "none");
  });

  await t.test("6. おたがいに 申請:B と C が 同時に 申請 → すぐ 友だち(待って いる 申請は のこらない)", async () => {
    const now = T(D1, "10:40");
    const [rb, rc] = await Promise.all([
      api(B, "POST", "/v1/friend-requests", { now, json: { to_uid: C } }),
      api(C, "POST", "/v1/friend-requests", { now, json: { to_uid: B } }),
    ]);
    const jb: any = await rb.json(), jc: any = await rc.json();
    assert.ok([200, 201].includes(rb.status) && [200, 201].includes(rc.status), `${rb.status} ${rc.status}`);
    assert.ok(jb.status === "friends" || jc.status === "friends", `どちらかは その場で 友だち:${jb.status} / ${jc.status}`);
    assert.deepEqual(uids((await json(B, "GET", "/v1/friends", { now: T(D1, "10:41") })).friends), [A, C].sort());
    assert.deepEqual(uids((await json(C, "GET", "/v1/friends", { now: T(D1, "10:41") })).friends), [B]);
    for (const u of [B, C]) for (const box of ["in", "out"]) assert.deepEqual((await json(u, "GET", `/v1/friend-requests?box=${box}`, { now: T(D1, "10:41") })).requests, [], `${u} の ${box} に のこった`);
    // 順に 来た 時(片方が 先)の 返事は 必ず friends
    const later = jb.status === "friends" ? jb : jc;
    assert.deepEqual(later, { status: "friends" });
    fixture("friends_send_mutual", later);
  });

  await t.test("7. 外す:A が B を 外す → 両方の 一覧から 消える ・ ブロック → by-handle ・ /users から 見えない", async () => {
    const r = await api(A, "DELETE", `/v1/friends/${B}`, { now: T(D1, "11:00") });
    assert.equal(r.status, 204);
    assert.deepEqual(uids((await json(A, "GET", "/v1/friends", { now: T(D1, "11:01") })).friends), []);
    const fb = await json(B, "GET", "/v1/friends", { now: T(D1, "11:01") });
    assert.deepEqual(uids(fb.friends), [C]);
    fixture("friends_list_after_unfriend", fb);
    // 外された B には 何も 届かない(申請も 来て いない)・ 関係は none ・ 写真も また 見えない
    assert.deepEqual((await json(B, "GET", "/v1/friend-requests?box=in", { now: T(D1, "11:01") })).requests, []);
    const bSees = await json(B, "GET", `/v1/users/${A}`, { now: T(D1, "11:02") });
    assert.equal(bSees.relation, "none");
    assertStranger(bSees, "外された あと");

    assert.deepEqual(await json(A, "POST", "/v1/blocks", { now: T(D1, "11:05"), json: { uid: B } }), { ok: true });
    for (const [viewer, target] of [[B, A], [A, B]]) {
      assert.equal((await api(viewer, "GET", `/v1/users/by-handle/${HANDLE[target]}`, { now: T(D1, "11:06") })).status, 404, `${viewer} → by-handle`);
      assert.equal((await api(viewer, "GET", `/v1/users/${target}`, { now: T(D1, "11:06") })).status, 404, `${viewer} → /users`);
    }
    assert.equal((await api(B, "POST", "/v1/friend-requests", { now: T(D1, "11:07"), json: { to_uid: A } })).status, 404, "ブロックされた 相手には 申請 できない");
    assert.deepEqual(uids((await json(B, "GET", "/v1/friends", { now: T(D1, "11:07") })).friends), [C]);
  });

  await t.test("8. story の リンク:C が 開く → 申請(すぐ 友だちに ならない)→ 取り消し → 同じ リンクで もう一度 → 断られた あとは 使えない ・ direct(LINE ・ QR)も 申請 → 承認で 友だち", async () => {
    const story = await json(A, "POST", "/v1/invites", { now: T(D1, "12:00"), json: { kind: "story" } }, 201);
    assert.equal(story.kind, "story");
    const page = await json(C, "GET", `/v1/invites/${story.code}`, { now: T(D1, "12:01") });
    assert.deepEqual(Object.keys(page).sort(), ["avatarUrl", "handle", "kind", "name"], "ログイン なしの ページに タグ ・ 写真は 無い");

    const r1 = await json(C, "POST", `/v1/invites/${story.code}/accept`, { now: T(D1, "12:02"), json: {} });
    assert.deepEqual(r1, { status: "requested" }, "決まり5:ストーリーの リンクは 申請");
    fixture("friends_invite_story_requested", r1);
    assert.deepEqual(uids((await json(C, "GET", "/v1/friends", { now: T(D1, "12:03") })).friends), [B], "すぐ 友だちに ならない(A は いない)");
    assert.deepEqual(uids((await json(A, "GET", "/v1/friend-requests?box=in", { now: T(D1, "12:03") })).requests), [C]);
    assert.equal((await json(C, "GET", `/v1/users/by-handle/${HANDLE[A]}`, { now: T(D1, "12:03") })).relation, "requested");
    // もう一度 ひらいても 申請は 1つ
    assert.deepEqual(await json(C, "POST", `/v1/invites/${story.code}/accept`, { now: T(D1, "12:04"), json: {} }), { status: "requested" });
    assert.equal((await json(A, "GET", "/v1/friend-requests?box=in", { now: T(D1, "12:04") })).requests.length, 1);

    // C が 取り消す → 同じ リンクで もう一度 申請 できる
    assert.deepEqual(await json(C, "DELETE", `/v1/friend-requests/to/${A}`, { now: T(D1, "12:05") }), { ok: true });
    assert.deepEqual((await json(A, "GET", "/v1/friend-requests?box=in", { now: T(D1, "12:05") })).requests, []);
    assert.deepEqual(await json(C, "POST", `/v1/invites/${story.code}/accept`, { now: T(D1, "12:06"), json: {} }), { status: "requested" });
    const inbox = await json(A, "GET", "/v1/friend-requests?box=in", { now: T(D1, "12:06") });
    assert.deepEqual(uids(inbox.requests), [C]);

    // A が 断る → 同じ リンクは もう 使えない(今の 決まり:404 ・ 使えない リンクと 同じ 返事)
    assert.deepEqual(await json(A, "POST", `/v1/friend-requests/${inbox.requests[0].id}/decline`, { now: T(D1, "12:07"), json: {} }), { ok: true });
    assert.equal((await api(C, "POST", `/v1/invites/${story.code}/accept`, { now: T(D1, "12:08"), json: {} })).status, 404);
    assert.deepEqual((await json(A, "GET", "/v1/friend-requests?box=in", { now: T(D1, "12:08") })).requests, []);

    // 段階79:direct(LINE / QR)の リンクも 申請(すぐ 友だちに ならない)→ A が 承認して 友だち
    const direct = await json(A, "POST", "/v1/invites", { now: T(D1, "12:10"), json: {} }, 201);
    assert.equal(direct.kind, "direct");
    const r2 = await json(C, "POST", `/v1/invites/${direct.code}/accept`, { now: T(D1, "12:11"), json: {} });
    assert.deepEqual(r2, { status: "requested" });
    fixture("friends_invite_direct_requested", r2);
    assert.deepEqual(uids((await json(C, "GET", "/v1/friends", { now: T(D1, "12:11") })).friends), [B], "承認 まで 友だちに ならない");
    const inbox2 = await json(A, "GET", "/v1/friend-requests?box=in", { now: T(D1, "12:11") });
    assert.deepEqual(uids(inbox2.requests), [C]);
    assert.deepEqual(await json(A, "POST", `/v1/friend-requests/${inbox2.requests[0].id}/accept`, { now: T(D1, "12:11"), json: {} }), { status: "friends" });
    assert.deepEqual(uids((await json(C, "GET", "/v1/friends", { now: T(D1, "12:12") })).friends), [A, B].sort());
    const fa = await json(A, "GET", "/v1/friends", { now: T(D1, "12:12") });
    assert.deepEqual(uids(fa.friends), [C]);
    fixture("friends_list_a", fa);
    assert.equal((await json(C, "GET", `/v1/users/${A}`, { now: T(D1, "12:12") })).relation, "friend");
  });

  // 書き出した 物の 一覧(アプリ側の テストが 読む)
  assert.deepEqual([...w.written].sort(), ["friends_accept", "friends_cancel", "friends_invite_direct_requested", "friends_invite_story_requested",
    "friends_list_a", "friends_list_after_unfriend", "friends_list_b", "friends_lookup_after_decline", "friends_lookup_friend", "friends_lookup_incoming",
    "friends_lookup_none", "friends_lookup_requested", "friends_profile_none", "friends_requests_in", "friends_requests_out", "friends_send_mutual", "friends_send_requested"]);
});
