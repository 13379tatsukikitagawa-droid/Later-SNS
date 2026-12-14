// 鍵垢 / 公開垢(migration 0009 ・ privacy_contract.md)の 単体テスト。
// 大原則:鍵垢の ふるまいは 変えない(新しい キーは 初期値の 時は 付かない)。公開垢だけ 承認なしの フォロー ・ 9:00 後 〜 7日 以内の 公開の 1枚。
import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, befriend, JPEG, jst, shoot, type H } from "./harness.ts";
import { LIMITS } from "../src/limits.ts";
import { PUSH_PREF, PREF_KEYS } from "../src/prefs.ts";
import { PUSH_TEXT } from "../src/push.ts";

const D = "2026-12-01", D1 = "2026-12-02", D2 = "2026-12-03";
const NOON = jst(D1, "12:00");

const goPublic = async (h: H, uid: string, now = jst(D, "08:00")) => assert.equal((await call(h, "PUT", "/v1/me/visibility", { uid, now, json: { visibility: "public", birth_year: 1990 } })).status, 200);
const goPrivate = async (h: H, uid: string, now = jst(D1, "13:00")) => assert.equal((await call(h, "PUT", "/v1/me/visibility", { uid, now, json: { visibility: "private" } })).status, 200);
const follow = (h: H, uid: string, to: string, now = jst(D, "09:00")) => call(h, "POST", "/v1/follows", { uid, now, json: { uid: to } });
const feed = async (h: H, uid: string, now = NOON) => J(await call(h, "GET", "/v1/feed", { uid, now }));
const profile = async (h: H, viewer: string, uid: string, now = NOON) => J(await call(h, "GET", `/v1/users/${uid}`, { uid: viewer, now }));
const follows = (h: H) => (h.db.prepare("SELECT follower, followee FROM follows ORDER BY follower, followee").all() as any[]).map((r) => `${r.follower}>${r.followee}`);

/** きのう(D)20:00 に 撮って 今日(D1)10:00 に のせた 1枚 を 直接 置く(open の ランダムを さける) */
let seq = 0;
function postedShot(h: H, owner: string, audience: "friends" | "public", o: { kind?: "photo" | "video"; expiresAt?: Date; pinned?: boolean; kept?: boolean; takenDay?: string; postedAt?: Date } = {}) {
  const id = `00000000-0000-4000-8000-${String(++seq).padStart(12, "0")}`;
  const day = o.takenDay ?? D;
  const full = `shots/${owner}/${id}/full.jpg`, video = o.kind === "video" ? `shots/${owner}/${id}/video.mp4` : null;
  h.store.set(full, JPEG); if (video) h.store.set(video, JPEG);
  h.db.prepare(`INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, tags_json, place_label, state, full_key, opened_at, posted_at, audience, kind, video_key, duration_ms, pinned_at, kept_at, kept_until)
    VALUES (?,?,?,?,?,?,?,?,?,?,'posted',?,?,?,?,?,?,?,?,?,?)`).run(
    id, owner, `c-${id}`, jst(day, "20:00").toISOString(), day, jst(D1, "09:00").toISOString(), jst(D1, "24:00").toISOString(),
    (o.expiresAt ?? new Date(jst(day, "20:00").getTime() + 7 * 86_400_000)).toISOString(), JSON.stringify(["夕焼け"]), "目黒区", full,
    jst(D1, "10:00").toISOString(), (o.postedAt ?? jst(D1, "10:00")).toISOString(), audience, o.kind ?? "photo", video, video ? 5000 : null,
    o.pinned ? jst(D1, "10:01").toISOString() : null, o.kept ? jst(D1, "10:01").toISOString() : null, o.kept ? "2027-12-01T00:00:00.000Z" : null);
  return id;
}

async function world() {
  const h = makeEnv();
  for (const u of ["A", "B", "C", "P"]) await signup(h, u);           // A 公開 ・ B = A の 友だち ・ C = 知らない 人 ・ P = 鍵垢
  befriend(h, "A", "B");
  await goPublic(h, "A");
  return h;
}

test("鍵 / 公開:初期は 鍵(キーなし)・ 切りかえ ・ 同じ 値は 数えない ・ 6回/日 ・ まちがいは 400", async () => {
  const h = makeEnv(); await signup(h, "A");
  const me0 = await J(await call(h, "GET", "/v1/me", { uid: "A" }));
  assert.equal("visibility" in me0, false, "鍵垢の /me は 前と 同じ(キーなし)");
  assert.equal((await call(h, "PUT", "/v1/me/visibility", { uid: "A", json: { visibility: "open" } })).status, 400);
  assert.equal((await call(h, "PUT", "/v1/me/visibility", { uid: "A", json: {} })).status, 400);
  const same = await J(await call(h, "PUT", "/v1/me/visibility", { uid: "A", now: jst(D, "10:00"), json: { visibility: "private" } }));
  assert.deepEqual(same, { visibility: "private", changedAt: null }, "同じ 値は 何も しない");
  const r = await J(await call(h, "PUT", "/v1/me/visibility", { uid: "A", now: jst(D, "10:00"), json: { visibility: "public", birth_year: 1990 } }));
  assert.deepEqual(r, { visibility: "public", changedAt: jst(D, "10:00").toISOString() });
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).visibility, "public");
  // 6回/日(今 1回)。同じ 値の 送りなおしは 数えない
  for (let i = 0; i < 3; i++) assert.equal((await call(h, "PUT", "/v1/me/visibility", { uid: "A", now: jst(D, "10:01"), json: { visibility: "public", birth_year: 1990 } })).status, 200);
  for (let i = 0; i < 5; i++) assert.equal((await call(h, "PUT", "/v1/me/visibility", { uid: "A", now: jst(D, "10:02"), json: { visibility: i % 2 ? "public" : "private", birth_year: 1990 } })).status, 200);
  assert.equal(LIMITS.visibility.max, 6);
  assert.equal((await call(h, "PUT", "/v1/me/visibility", { uid: "A", now: jst(D, "10:03"), json: { visibility: "public", birth_year: 1990 } })).status, 429);
  assert.equal((await call(h, "PUT", "/v1/me/visibility", { json: { visibility: "public", birth_year: 1990 } })).status, 401);
});

test("フォロー:公開垢だけ 承認なし ・ 鍵垢は 409 private_account ・ 自分 400 ・ いない / ブロック 404 ・ 2回目は 200", async () => {
  const h = await world();
  assert.equal((await follow(h, "C", "P")).status, 409);
  assert.equal((await J(await follow(h, "C", "P"))).error, "private_account");
  assert.equal((await follow(h, "C", "C")).status, 400);
  assert.equal((await follow(h, "C", "nobody")).status, 404);
  assert.equal((await call(h, "POST", "/v1/follows", { uid: "C", json: {} })).status, 400);
  const r = await follow(h, "C", "A");
  assert.equal(r.status, 201); assert.deepEqual(await J(r), { status: "following" });
  const again = await follow(h, "C", "A");
  assert.equal(again.status, 200); assert.deepEqual(await J(again), { status: "following" });
  assert.equal((await follow(h, "B", "A")).status, 201, "友だちでも フォローできる");
  assert.deepEqual(follows(h), ["B>A", "C>A"]);
  // A が P を ブロック(どちら向きでも)→ P は A を フォローできない
  await call(h, "POST", "/v1/blocks", { uid: "A", json: { uid: "P" } });
  await call(h, "PUT", "/v1/me/visibility", { uid: "P", json: { visibility: "public", birth_year: 1990 } });
  assert.equal((await follow(h, "P", "A")).status, 404);
  assert.equal((await follow(h, "A", "P")).status, 404);
});

test("フォローの 通知:新しい フォローだけ ・ 同じ 2人は 1日 1回 ・ new_follower オフなら 送らない ・ 文は 写真 ・ 場所なし", async () => {
  const h = await world();
  await follow(h, "C", "A", jst(D, "10:00"));
  await follow(h, "C", "A", jst(D, "10:01"));                                                     // もう フォロー中 → 通知なし
  await call(h, "DELETE", "/v1/follows/A", { uid: "C", now: jst(D, "10:02") });
  await follow(h, "C", "A", jst(D, "10:03"));                                                     // やめて また → 同じ 日は 送らない
  assert.deepEqual(h.pushes.filter((p) => p.kind === "follow").map((p) => p.to), ["A"]);
  await call(h, "DELETE", "/v1/follows/A", { uid: "C", now: jst(D1, "10:00") });
  await follow(h, "C", "A", jst(D1, "10:01"));                                                    // 次の 日は また 1回
  assert.equal(h.pushes.filter((p) => p.kind === "follow").length, 2);
  assert.equal(PUSH_PREF.follow, "new_follower");
  assert.ok(PREF_KEYS.includes("new_follower"));
  await call(h, "POST", "/v1/prefs", { uid: "A", json: { new_follower: false } });
  assert.equal((await J(await call(h, "GET", "/v1/prefs", { uid: "A" }))).new_follower, false);
  await call(h, "POST", "/v1/blocks", { uid: "A", json: { uid: "B" } });                           // (関係ない)
  await signup(h, "D");
  await follow(h, "D", "A", jst(D1, "10:05"));
  assert.equal(h.pushes.filter((p) => p.kind === "follow").length, 2, "オフ の 人には 送らない");
  const t = PUSH_TEXT.follow("あおい");
  assert.equal(t.body, "あおいにフォローされました");
  assert.equal(t.title, "Lattag");
});

test("フォロー 100回/日 ・ 公開プロフィール 120回/時(友だち ・ 鍵垢の プロフィールは 数えない)", async () => {
  const h = await world();
  for (let i = 0; i < LIMITS.follow.max; i++) await follow(h, "C", "A", jst(D, "10:00"));
  assert.equal((await follow(h, "C", "A", jst(D, "10:00"))).status, 429);
  for (let i = 0; i < LIMITS.publicProfile.max; i++) assert.equal((await call(h, "GET", "/v1/users/A", { uid: "C", now: jst(D, "11:00") })).status, 200);
  assert.equal((await call(h, "GET", "/v1/users/A", { uid: "C", now: jst(D, "11:00") })).status, 429);
  for (let i = 0; i < LIMITS.publicProfile.max + 5; i++) assert.equal((await call(h, "GET", "/v1/users/A", { uid: "B", now: jst(D, "11:00") })).status, 200, "友だちは 数えない");
  for (let i = 0; i < LIMITS.publicProfile.max + 5; i++) assert.equal((await call(h, "GET", "/v1/users/P", { uid: "C", now: jst(D, "11:00") })).status, 200, "鍵垢の プロフィールは 今と 同じ");
});

test("フィード:フォロー中の 公開の 1枚 だけ followed に(place null ・ tags なしの owner)・ 友だちの posted に まぜない ・ 9:00 前は 消灯", async () => {
  const h = await world();
  const pub = postedShot(h, "A", "public"), fr = postedShot(h, "A", "friends");
  await follow(h, "C", "A");
  assert.deepEqual(await feed(h, "C", jst(D1, "08:59")), { lights_off: true });
  const f = await feed(h, "C");
  assert.deepEqual(f.posted, []); assert.deepEqual(f.pending, []);
  assert.deepEqual(f.followed.map((s: any) => s.id), [pub]);
  assert.equal(f.followedNext, null);
  const s = f.followed[0];
  // S118M:その 日の 1枚目 なら 最後に firstTake(無い 時は キーなし)
  assert.deepEqual(Object.keys(s).filter((k) => k !== "firstTake"), ["id", "owner", "url", "takenAt", "postedAt", "tags", "place", "song", "kind", "durationMs", "videoUrl", "comments"], "feed の posted と 同じ キー");
  assert.equal(s.comments, 0, "段階91:フォロー中は コメントを 出さない");
  assert.equal(s.place, null, "公開の 道では 場所を 出さない");
  assert.deepEqual(s.owner.tags, [], "友だちで ない 人の タグは 出さない");
  assert.ok(s.url.includes("/m/"));
  assert.ok(!JSON.stringify(f).includes(fr), "友だちだけ の 1枚は どこにも 無い");
  // 友だちの B:2枚とも posted ・ 場所あり ・ followed は 付かない(だれも フォローして いない)
  const fb = await feed(h, "B");
  assert.deepEqual(fb.posted.map((x: any) => x.id).sort(), [pub, fr].sort());
  assert.equal(fb.posted[0].place, "目黒区");
  assert.equal("followed" in fb, false); assert.equal("followedNext" in fb, false);
  // 友だちが フォロー しても 重ねない(followed は 友だちを のぞく)
  await follow(h, "B", "A");
  const fb2 = await feed(h, "B");
  assert.deepEqual(fb2.followed, []);
  assert.equal(fb2.posted.length, 2);
  // #で返す は 友だち だけ(フォロー中の C は 404)
  assert.equal((await call(h, "POST", `/v1/shots/${pub}/replies`, { uid: "C", now: NOON, json: { tag: "いいね" } })).status, 404);
  assert.equal((await call(h, "POST", `/v1/shots/${pub}/replies`, { uid: "B", now: NOON, json: { tag: "いいね" } })).status, 201);
  // ミュートで 消える
  await call(h, "POST", "/v1/mutes", { uid: "C", json: { uid: "A" } });
  assert.deepEqual((await feed(h, "C")).followed, []);
});

test("公開の 道:7日を すぎたら 見せない(ピン ・ 1年のこす でも のびない)・ 動画の videoUrl も 同じ 決まり", async () => {
  const h = await world();
  await follow(h, "C", "A");
  const old = postedShot(h, "A", "public", { expiresAt: jst(D1, "11:00"), pinned: true, kept: true });
  const vid = postedShot(h, "A", "public", { kind: "video" });
  const f = await feed(h, "C");
  assert.deepEqual(f.followed.map((s: any) => s.id), [vid]);
  assert.equal(f.followed[0].kind, "video"); assert.ok(f.followed[0].videoUrl); assert.equal(f.followed[0].durationMs, 5000);
  const p = await profile(h, "C", "A");
  assert.deepEqual(p.recent.shots.map((s: any) => s.id), [vid]);
  assert.equal(p.pins, null, "ピンは 友だち だけ");
  // 友だちの B には ピンで のびた 1枚も 見える(今と 同じ)
  const pb = await profile(h, "B", "A");
  assert.deepEqual(pb.pins.map((x: any) => x.id), [old]);
  // 鍵に もどすと 動画も 見えない
  await goPrivate(h, "A");
  assert.equal("followed" in (await feed(h, "C")), false, "フォローが 消えた ので キーも 無い");
});

test("プロフィール:公開垢は visibility ・ following ・ recent(9:00 前は locked)・ 鍵垢は 前と 同じ キー", async () => {
  const h = await world();
  const pub = postedShot(h, "A", "public"); postedShot(h, "A", "friends");
  const before = await profile(h, "C", "P");
  assert.deepEqual(Object.keys(before), ["uid", "handle", "name", "avatarUrl", "tags", "nameEmoji", "avatarDate", "coverUrl", "coverTakenAt", "relation", "since", "mutual", "pins"], "鍵垢の プロフィールは 前と 同じ キー");
  const p0 = await profile(h, "C", "A");
  assert.equal(p0.visibility, "public"); assert.equal("following" in p0, false);
  assert.deepEqual(p0.recent.shots.map((s: any) => s.id), [pub]);
  assert.equal(p0.recent.locked, false);
  assert.equal(p0.recent.shots[0].place, null);
  assert.deepEqual(Object.keys(p0.recent.shots[0]), ["id", "url", "takenAt", "postedAt", "tags", "place", "song", "kind", "durationMs", "videoUrl"]);
  assert.deepEqual(p0.tags, []); assert.equal(p0.pins, null); assert.equal(p0.stats, undefined);
  await follow(h, "C", "A");
  const p1 = await profile(h, "C", "A", jst(D2, "08:30"));
  assert.equal(p1.following, true);
  assert.deepEqual(p1.recent, { locked: true, shots: [] }, "見る 人の 0:00〜9:00 は 何も 見せない");
  const byHandle = await J(await call(h, "GET", "/v1/users/by-handle/a_user", { uid: "C", now: NOON }));
  assert.equal(byHandle.visibility, "public"); assert.equal(byHandle.following, true); assert.equal(byHandle.relation, "none");
  const byHandleP = await J(await call(h, "GET", "/v1/users/by-handle/p_user", { uid: "C", now: NOON }));
  assert.deepEqual(Object.keys(byHandleP), ["uid", "handle", "name", "avatarUrl", "tags", "relation"], "鍵垢の by-handle は 前と 同じ");
  // 友だちの B は 公開の 写真も recent に(場所は 公開の 道なので null)・ ピンも 見える
  const pb = await profile(h, "B", "A");
  assert.equal(pb.relation, "friend"); assert.deepEqual(pb.recent.shots.map((s: any) => s.id), [pub]);
});

test("カバー:友だち前は 公開の 道で 見られる 1枚 だけ(友だちだけ の カバーは null)", async () => {
  const h = await world();
  const pub = postedShot(h, "A", "public"), fr = postedShot(h, "A", "friends");
  h.db.prepare("UPDATE users SET cover_shot_id = ? WHERE uid = 'A'").run(fr);
  assert.equal((await profile(h, "C", "A")).coverUrl, null);
  assert.ok((await profile(h, "B", "A")).coverUrl, "友だちは 今と 同じ");
  h.db.prepare("UPDATE users SET cover_shot_id = ? WHERE uid = 'A'").run(pub);
  assert.ok((await profile(h, "C", "A")).coverUrl);
  assert.equal((await profile(h, "C", "A", jst(D2, "08:00"))).coverUrl, null, "9:00 前は 出さない");
  assert.equal((await profile(h, "C", "A", jst("2026-12-09", "12:00"))).coverUrl, null, "7日を すぎたら 出さない");
});

test("鍵に もどす:フォロワーは 全員 外れ(知らせない)・ 写真は 友だちだけ に もどる ・ また 公開でも 戻らない ・ 自分の フォローは のこる", async () => {
  const h = await world();
  await call(h, "PUT", "/v1/me/visibility", { uid: "C", json: { visibility: "public", birth_year: 1990 } });
  const pub = postedShot(h, "A", "public");
  await follow(h, "C", "A"); await follow(h, "A", "C");
  const pushes = h.pushes.length;
  await goPrivate(h, "A");
  assert.deepEqual(follows(h), ["A>C"], "A の フォロワーは 消え、A の フォローは のこる");
  assert.equal(h.pushes.length, pushes, "知らせない");
  assert.equal((h.db.prepare("SELECT audience FROM shots WHERE id = ?").get(pub) as any).audience, "friends");
  const p = await profile(h, "C", "A");
  assert.equal("visibility" in p, false); assert.equal("recent" in p, false); assert.equal("following" in p, false);
  assert.equal((await follow(h, "C", "A")).status, 409);
  await goPublic(h, "A", jst(D1, "14:00"));
  assert.deepEqual(follows(h), ["A>C"], "また 公開に しても 前の フォロワーは 戻らない");
  assert.deepEqual((await profile(h, "C", "A")).recent.shots, [], "前の 写真も 公開に 戻らない");
  assert.deepEqual((await feed(h, "B")).posted.map((x: any) => x.id), [pub], "友だちは ずっと 見える");
});

test("フォロワーを 外す ・ やめる(知らせない)・ 本人だけの 一覧(数なし ・ 新しい 順 ・ ページ ・ ブロックの 人は 出ない)", async () => {
  const h = await world();
  for (const [i, u] of ["C", "P", "B"].entries()) await follow(h, u, "A", new Date(jst(D, "10:00").getTime() + i * 60_000));
  const l = await J(await call(h, "GET", "/v1/followers", { uid: "A" }));
  assert.deepEqual(Object.keys(l), ["followers", "next"], "数は 返さない");
  assert.deepEqual(l.followers.map((u: any) => u.uid), ["B", "P", "C"]);
  assert.deepEqual(Object.keys(l.followers[0]), ["uid", "handle", "name", "avatarUrl", "tags", "followedAt"]);
  assert.equal(l.next, null);
  const g = await J(await call(h, "GET", "/v1/following", { uid: "C" }));
  assert.deepEqual(g.following.map((u: any) => u.uid), ["A"]);
  assert.equal((await call(h, "GET", "/v1/followers?cursor=@@", { uid: "A" })).status, 400);
  // 外す ・ やめる は 204(なくても 204)
  assert.equal((await call(h, "DELETE", "/v1/followers/P", { uid: "A" })).status, 204);
  assert.equal((await call(h, "DELETE", "/v1/followers/P", { uid: "A" })).status, 204);
  assert.equal((await call(h, "DELETE", "/v1/follows/A", { uid: "B" })).status, 204);
  assert.deepEqual((await J(await call(h, "GET", "/v1/followers", { uid: "A" }))).followers.map((u: any) => u.uid), ["C"]);
  assert.equal((await follow(h, "P", "A")).status, 201, "外された 人は また フォローできる");
  // ページ(50件ずつ)
  for (let i = 0; i < 55; i++) { await signup(h, `F${i}`, `f${i}_user`); await follow(h, `F${i}`, "A", new Date(jst(D, "11:00").getTime() + i * 1000)); }
  const p1 = await J(await call(h, "GET", "/v1/followers", { uid: "A" }));
  assert.equal(p1.followers.length, 50); assert.ok(p1.next);
  const p2 = await J(await call(h, "GET", `/v1/followers?cursor=${encodeURIComponent(p1.next)}`, { uid: "A" }));
  assert.equal(p2.followers.length, 7); assert.equal(p2.next, null);
  assert.equal(new Set([...p1.followers, ...p2.followers].map((u: any) => u.uid)).size, 57);
});

test("ブロック ・ 退会 ・ BAN で follows は 両方向 消える ・ ブロックを 外しても 戻らない", async () => {
  const h = await world();
  await call(h, "PUT", "/v1/me/visibility", { uid: "C", json: { visibility: "public", birth_year: 1990 } });
  await follow(h, "C", "A"); await follow(h, "A", "C"); await follow(h, "P", "A"); await follow(h, "B", "A");
  await call(h, "POST", "/v1/blocks", { uid: "A", json: { uid: "C" } });
  assert.deepEqual(follows(h), ["B>A", "P>A"]);
  await call(h, "DELETE", "/v1/blocks/C", { uid: "A" });
  assert.deepEqual(follows(h), ["B>A", "P>A"]);
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "P" })).status, 204);
  assert.deepEqual(follows(h), ["B>A"]);
  assert.equal((await call(h, "POST", "/admin/users/B/ban", { headers: { "x-admin-token": "adm" } })).status, 200);
  assert.deepEqual(follows(h), []);
});

test("撮る ・ のせる 時の audience:鍵垢は いつも friends(キーなし)・ 公開垢は 省略で public ・ あとから 変える", async () => {
  const h = await world();
  const now = jst(D, "20:00");
  // 鍵垢が public を 送っても friends ・ 返事は 前と 同じ キー
  const rp = await J(await call(h, "POST", "/v1/shots", { uid: "P", now, json: { client_shot_id: "p-shot-0001", tags: [], audience: "public" } }));
  assert.deepEqual(Object.keys(rp), ["shot_id", "unlock_at"]);
  assert.equal((h.db.prepare("SELECT audience FROM shots WHERE id = ?").get(rp.shot_id) as any).audience, "friends");
  assert.equal((await call(h, "POST", "/v1/shots", { uid: "P", now, json: { client_shot_id: "p-shot-0002", tags: [], audience: "everyone" } })).status, 400);
  // 公開垢:省略 → public ・ friends を 選べる
  const ra = await J(await call(h, "POST", "/v1/shots", { uid: "A", now, json: { client_shot_id: "a-shot-0001", tags: [] } }));
  assert.equal(ra.audience, "public");
  const rf = await J(await call(h, "POST", "/v1/shots", { uid: "A", now, json: { client_shot_id: "a-shot-0002", tags: [], audience: "friends" } }));
  assert.equal("audience" in rf, false);
  const dup = await J(await call(h, "POST", "/v1/shots", { uid: "A", now, json: { client_shot_id: "a-shot-0001", tags: [] } }));
  assert.deepEqual(Object.keys(dup), ["shot_id", "unlock_at"], "二重送信の 返事は 今と 同じ");
  // 自分の 一覧:公開の 時 だけ audience
  const mine = await J(await call(h, "GET", `/v1/shots/mine?day=${D}`, { uid: "A", now }));
  assert.deepEqual(mine.shots.map((s: any) => s.audience ?? "friends"), ["public", "friends"]);
  // あとから 変える:sealed は 404 ・ 鍵垢の public は 409
  assert.equal((await call(h, "POST", `/v1/shots/${ra.shot_id}/audience`, { uid: "A", now, json: { audience: "friends" } })).status, 404, "sealed は まだ 変えない");
  h.db.prepare("UPDATE shots SET state = 'opened', full_key = 'k' WHERE owner_uid IN ('A','P')").run();
  assert.deepEqual(await J(await call(h, "POST", `/v1/shots/${ra.shot_id}/audience`, { uid: "A", now, json: { audience: "friends" } })), { ok: true, audience: "friends" });
  assert.equal((await call(h, "POST", `/v1/shots/${rp.shot_id}/audience`, { uid: "P", now, json: { audience: "public" } })).status, 409);
  assert.equal((await call(h, "POST", `/v1/shots/${ra.shot_id}/audience`, { uid: "C", now, json: { audience: "public" } })).status, 404, "本人 だけ");
  assert.equal((await call(h, "POST", `/v1/shots/${ra.shot_id}/audience`, { uid: "A", now, json: { audience: "all" } })).status, 400);
  // のせる 時に 決める(本文なし ・ {} は 今の まま)
  assert.equal((await call(h, "POST", `/v1/shots/${ra.shot_id}/post`, { uid: "A", now, json: { audience: "public" } })).status, 200);
  assert.equal((h.db.prepare("SELECT audience, state FROM shots WHERE id = ?").get(ra.shot_id) as any).audience, "public");
  assert.equal((await call(h, "POST", `/v1/shots/${rf.shot_id}/post`, { uid: "A", now })).status, 200);
  assert.equal((h.db.prepare("SELECT audience FROM shots WHERE id = ?").get(rf.shot_id) as any).audience, "friends");
  assert.equal((await call(h, "POST", `/v1/shots/${rp.shot_id}/post`, { uid: "P", now, json: { audience: "public" } })).status, 200);
  assert.equal((h.db.prepare("SELECT audience FROM shots WHERE id = ?").get(rp.shot_id) as any).audience, "friends", "鍵垢の public は 無視");
});

test("鍵垢 どうしは 前と 同じ:feed に followed ・ shots に audience ・ プロフィールに 新しい キーが 付かない", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  befriend(h, "a", "b");
  await shoot(h, "a", 1, jst(D, "20:00"));
  const f = await feed(h, "b", jst(D1, "10:00"));
  assert.deepEqual(Object.keys(f), ["me", "posted", "pending", "next"]);
  const mine = await J(await call(h, "GET", `/v1/shots/mine?day=${D}`, { uid: "a", now: jst(D, "21:00") }));
  assert.deepEqual(Object.keys(mine.shots[0]), ["id", "state", "takenAt", "unlockAt", "tags", "place", "url", "pinned", "kept", "kind", "durationMs", "videoUrl", "hasFull", "hasBlur"]);
  const p = await profile(h, "b", "a");
  for (const k of ["visibility", "following", "recent"]) assert.equal(k in p, false, k);
});
