// 段階52(2026-12-08 の 決定 6 ・ 7 ・ 8 と 監査 1-C):年齢 ・ 問い合わせ ・ 通報で 公開から 外す ・ 回数制限 ・ 表示名 ・ 夜の 通知の まとめ ・ ブロック一覧。
import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, befriend, JPEG, jst, type H } from "./harness.ts";
import { LIMITS, hit, pruneRateHits } from "../src/limits.ts";
import { isAdultBirthYear, isBirthYear, isReservedName, PUBLIC_HIDE_REPORTERS } from "../src/safety.ts";
import { NIGHT_DIGEST_KIND, setNightHold } from "../src/push.ts";
import { apnsPayload } from "../src/apns.ts";
import { runCron } from "../src/cron.ts";
import { copy } from "../src/copy.ts";

// わかち書き(copy.test.ts と 同じ 見方。test ファイルを import すると その テストも ここで 走るので 写す)
const JA = "[\\u3040-\\u30FF\\u3400-\\u9FFF\\uFF66-\\uFF9F々〆]";
const WAKACHI = new RegExp(`${JA}[ \\u3000]+(?:${JA}|[A-Za-z0-9])|[A-Za-z0-9][ \\u3000]+${JA}`);

const D = "2026-12-01", D1 = "2026-12-02";
const NOON = jst(D1, "12:00");
const ADM = { "x-admin-token": "adm" };

const vis = (h: H, uid: string, json: any, now = jst(D, "10:00")) => call(h, "PUT", "/v1/me/visibility", { uid, now, json });
const goPublic = async (h: H, uid: string) => assert.equal((await vis(h, uid, { visibility: "public", birth_year: 1990 })).status, 200);
const patchMe = (h: H, uid: string, json: any, now = jst(D, "10:00")) => call(h, "PATCH", "/v1/me", { uid, now, json });

let seq = 0;
/** D に 撮って D1 10:00 に のせた 1枚(open の ランダムを さける) */
function postedShot(h: H, owner: string, audience: "friends" | "public") {
  const id = `00000000-0000-4000-8052-${String(++seq).padStart(12, "0")}`;
  const full = `shots/${owner}/${id}/full.jpg`;
  h.store.set(full, JPEG);
  h.db.prepare(`INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, tags_json, place_label, state, full_key, opened_at, posted_at, audience, kind)
    VALUES (?,?,?,?,?,?,?,?,?,?,'posted',?,?,?,?,'photo')`).run(
    id, owner, `c-${id}`, jst(D, "20:00").toISOString(), D, jst(D1, "09:00").toISOString(), jst(D1, "24:00").toISOString(),
    new Date(jst(D, "20:00").getTime() + 7 * 86_400_000).toISOString(), JSON.stringify(["夕焼け"]), "目黒区", full,
    jst(D1, "10:00").toISOString(), jst(D1, "10:00").toISOString(), audience);
  return id;
}

// ---------- 年齢(決定 6)----------
test("年齢:生まれ年は 4桁 ・ 1900〜今年 ・ 1回 だけ ・ /me に 本人 だけ 出る", async () => {
  const h = makeEnv(); await signup(h, "A");
  assert.equal("birthYear" in (await J(await call(h, "GET", "/v1/me", { uid: "A" }))), false, "入れる まえは キーなし");
  for (const bad of [1899, 2027, 199, 19900, 1990.5, "1990", null]) {
    const r = await patchMe(h, "A", { birth_year: bad });
    assert.equal(r.status, 400, String(bad));
  }
  assert.equal((await J(await patchMe(h, "A", { birth_year: 2027 }))).error, "bad_birth_year");
  assert.equal((await patchMe(h, "A", { birth_year: 1995 })).status, 200);
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).birthYear, 1995);
  assert.equal((await patchMe(h, "A", { birth_year: 1995 })).status, 200, "同じ 値は 通る");
  const again = await patchMe(h, "A", { birth_year: 1980, display_name: "べつ" });
  assert.equal(again.status, 409); assert.equal((await J(again)).error, "birth_year_locked");
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).name, "A", "だめな 時は ほかの 項目も 書かない");
  await signup(h, "B");
  const card = await J(await call(h, "GET", "/v1/users/A", { uid: "B", now: NOON }));
  assert.equal(JSON.stringify(card).includes("1995"), false, "ほかの 人には 出さない");
});

test("年齢:18歳 以上か は 少なめに 数える(今年 − 生まれ年 − 1)・ 日本時間の 年", () => {
  const now = jst(D, "12:00");
  assert.equal(isAdultBirthYear(2007, now), true);
  assert.equal(isAdultBirthYear(2008, now), false, "2026年に 18歳に なる 人は 誕生日 まえ かも しれない");
  assert.equal(isAdultBirthYear(null, now), false);
  assert.equal(isAdultBirthYear(2008, jst("2027-01-01", "00:00")), true, "日本時間の 1月1日 から");
  assert.equal(isAdultBirthYear(2008, new Date("2026-12-31T14:59:00Z")), false);
  assert.equal(isBirthYear(2026, now), true); assert.equal(isBirthYear(2027, now), false); assert.equal(isBirthYear(1900, now), true);
});

test("年齢:公開に する 時 生まれ年が 無い / 18歳未満 なら 403 age(回数は 数えない)・ 本文の birth_year でも 入れられる", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "K");
  const none = await vis(h, "A", { visibility: "public" });
  assert.equal(none.status, 403);
  assert.deepEqual(await J(none), { error: "age", code: "age", needsBirthYear: true });
  // 18歳未満(本文で 入れる)
  const kid = await vis(h, "K", { visibility: "public", birth_year: 2010 });
  assert.equal(kid.status, 403);
  assert.deepEqual(await J(kid), { error: "age", code: "age" });
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "K" }))).birthYear, 2010, "年は のこる(1回 だけ)");
  assert.equal((await vis(h, "K", { visibility: "public", birth_year: 1990 })).status, 409, "入れなおして 公開には できない");
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "K" }))).visibility, undefined, "鍵の まま");
  // 何回 ことわられても 回数(6回/日)は へらない
  for (let i = 0; i < LIMITS.visibility.max + 2; i++) assert.equal((await vis(h, "A", { visibility: "public" })).status, 403);
  assert.equal((await patchMe(h, "A", { birth_year: 2007 })).status, 200);
  const ok = await vis(h, "A", { visibility: "public" });
  assert.equal(ok.status, 200); assert.equal((await J(ok)).visibility, "public");
  // 鍵に もどすのは 年齢に かかわらず できる
  assert.equal((await vis(h, "A", { visibility: "private" })).status, 200);
});

test("年齢:前から 公開の 人が 18歳未満の 年を 入れたら その場で 鍵に もどる(フォロワーも 外れ、写真は 友だちだけ に)", async () => {
  const h = makeEnv(); for (const u of ["A", "C"]) await signup(h, u);
  h.db.prepare("UPDATE users SET visibility = 'public' WHERE uid = 'A'").run();         // 0010 より 前に 公開に した 人(生まれ年 なし)
  h.db.prepare("INSERT INTO follows (follower, followee, created_at) VALUES ('C','A','2026-12-01T00:00:00.000Z')").run();
  const s = postedShot(h, "A", "public");
  const again = await vis(h, "A", { visibility: "public" });
  assert.equal(again.status, 403, "生まれ年 なしの 公開垢が 同じ 値を 送っても 年齢を 見る");
  assert.equal((await J(again)).needsBirthYear, true);
  assert.equal((await patchMe(h, "A", { birth_year: 2012 })).status, 200);
  assert.equal((h.db.prepare("SELECT visibility FROM users WHERE uid = 'A'").get() as any).visibility, "private");
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM follows WHERE followee = 'A'").get() as any).n, 0);
  assert.equal((h.db.prepare("SELECT audience FROM shots WHERE id = ?").get(s) as any).audience, "friends");
  assert.equal((await vis(h, "A", { visibility: "public" })).status, 403);
});

test("年齢:0010 より 前からの 公開垢(生まれ年 なし)は 生まれ年を 入れる まで 鍵と 同じ(公開の 写真 ・ フォロー ・ /me)・ 18歳 以上を 入れれば フォロワーごと もどる", async () => {
  const h = makeEnv(); for (const u of ["A", "C", "F"]) await signup(h, u);
  h.db.prepare("UPDATE users SET visibility = 'public' WHERE uid = 'A'").run();
  h.db.prepare("INSERT INTO follows (follower, followee, created_at) VALUES ('C','A','2026-12-01T00:00:00.000Z')").run();
  const s = postedShot(h, "A", "public");
  const seen = async (viewer: string) => {
    const p = await J(await call(h, "GET", "/v1/users/A", { uid: viewer, now: NOON }));
    const f = await J(await call(h, "GET", "/v1/feed", { uid: viewer, now: NOON }));
    return { visibility: p.visibility ?? null, recent: (p.recent?.shots ?? []).map((x: any) => x.id), followed: (f.followed ?? []).map((x: any) => x.id) };
  };
  assert.deepEqual(await seen("C"), { visibility: null, recent: [], followed: [] }, "フォロワーにも 公開の 写真は 出ない");
  assert.deepEqual(await seen("F"), { visibility: null, recent: [], followed: [] });
  assert.equal((await call(h, "POST", "/v1/follows", { uid: "F", now: NOON, json: { uid: "A" } })).status, 409, "新しい フォローも できない");
  assert.equal((await call(h, "POST", `/v1/shots/${s}/audience`, { uid: "A", now: NOON, json: { audience: "public" } })).status, 409, "公開の 写真も 出せない");
  assert.equal("visibility" in (await J(await call(h, "GET", "/v1/me", { uid: "A", now: NOON }))), false, "アプリには 鍵と 見せる");
  // 18歳 以上を 入れる → 消して いない フォロワー ・ 写真の 公開が そのまま もどる
  assert.equal((await vis(h, "A", { visibility: "public", birth_year: 1990 })).status, 200);
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A", now: NOON }))).visibility, "public");
  assert.deepEqual(await seen("C"), { visibility: "public", recent: [s], followed: [s] });
  assert.equal((await call(h, "POST", "/v1/follows", { uid: "F", now: NOON, json: { uid: "A" } })).status, 201);
});

// ---------- 表示名 ・ 回数制限 ----------
test("表示名:「Lattag」「運営」「公式」「admin」を ふくむ 名前は 使えない(全角 ・ 区切り ・ 大文字も)", async () => {
  for (const n of ["Lattag", "lattag運営", "Ｌａｔｔａｇ", "L.a.t.t.a.g", "Lat tag", "レイタグ公式", "運営", "公式アカウント", "admin", "Admin_taro", "ADMIN", "a d m i n", "ａｄｍｉｎ", "taro admin"]) assert.equal(isReservedName(n), true, n);
  for (const n of ["ゆい", "badminton好き", "Taro", "Later", "うんえい", "administrator"]) assert.equal(isReservedName(n), false, n);
  // 見えない 字(ゼロ幅 ・ 単語結合子 ・ BOM ・ やわらかい ハイフン ・ ハングルの 空き)と 見た目が 同じ 字(キリル ・ ギリシャ ・ I / 1 / |)・ アクセント ・ ひらがな
  for (const n of ["Lat\u200Btag", "Lat\u2060tag", "ad\u200Bmin", "\uFEFFLattag", "Lat\u00ADtag", "Lat\u3164tag", "Lat\u200Dtag",
    "L\u0430ttag", "\u0430dmin", "\u0391\u0394\u039C\u0399\u039D".replace("\u0394", "D"), "L\u0391\u03A4\u03A4\u0391G", "Iattag", "1attag", "L|attag",
    "Latt\u00E1g", "Lat\u0301tag", "れいたぐ", "ﾚｲﾀｸﾞ", "\u{1D40B}\u{1D41A}\u{1D42D}\u{1D42D}\u{1D41A}\u{1D420}"]) assert.equal(isReservedName(n), true, JSON.stringify(n));
  for (const n of ["Lisa", "Nina", "\u041C\u0430\u0440\u0438\u044F", "\u0394\u03B7\u03BC\u03AE\u03C4\u03C1\u03B7\u03C2", "taro1", "lilly", "たつき"]) assert.equal(isReservedName(n), false, n);
  const h = makeEnv();
  const r = await call(h, "POST", "/v1/me", { uid: "Z", json: { handle: "zzz_user", display_name: "Lattag運営", tags: [], terms_version: "2026-12-01" } });
  assert.equal(r.status, 400); assert.equal((await J(r)).error, "reserved_name");
  await signup(h, "A");
  const p = await patchMe(h, "A", { display_name: "公式 Lattag" });
  assert.equal(p.status, 400); assert.equal((await J(p)).error, "reserved_name");
  assert.equal((await patchMe(h, "A", { display_name: "ゆい" })).status, 200);
});

test("回数制限:名前 ・ タグの 変更は 20回/日(同じ 値 ・ カバー ・ 絵文字は 数えない)・ あしたには もどる", async () => {
  const h = makeEnv(); await signup(h, "A");
  const t = jst(D, "11:00");
  for (let i = 0; i < 5; i++) assert.equal((await patchMe(h, "A", { display_name: "A", nameEmoji: "🌙" }, t)).status, 200);   // 変わらない
  for (let i = 0; i < LIMITS.profileEdit.max; i++) {
    const json = i % 2 ? { display_name: `なまえ${i}` } : { tags: [{ t: `タグ${i}` }] };
    assert.equal((await patchMe(h, "A", json, t)).status, 200, String(i));
  }
  const over = await patchMe(h, "A", { display_name: "さいご" }, t);
  assert.equal(over.status, 429);
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).name, `なまえ${LIMITS.profileEdit.max - 1}`, "429 の 時は 書かない");
  assert.equal((await patchMe(h, "A", { nameEmoji: "🫧" }, t)).status, 200, "名前 ・ タグ 以外は 止めない");
  assert.equal((await patchMe(h, "A", { display_name: "さいご" }, jst(D1, "11:00"))).status, 200, "つぎの 日");
});

test("回数制限:#返しは 60回/時", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B"); befriend(h, "A", "B");
  const s = postedShot(h, "A", "friends");
  const t = jst(D1, "12:00");
  for (let i = 0; i < LIMITS.reply.max; i++) assert.equal((await call(h, "POST", `/v1/shots/${s}/replies`, { uid: "B", now: t, json: { tag: "いいね" } })).status, 201, String(i));
  assert.equal((await call(h, "POST", `/v1/shots/${s}/replies`, { uid: "B", now: t, json: { tag: "いいね" } })).status, 429);
  assert.equal((await call(h, "POST", `/v1/shots/${s}/replies`, { uid: "B", now: jst(D1, "13:00"), json: { tag: "いいね" } })).status, 201, "つぎの 1時間");
});

test("回数の 片づけ:窓ごとに 今と 1つ 前 だけ のこす(時の 窓が 毎時 0 に もどらない ・ 日の 窓は 古い 物が 消える)", async () => {
  const h = makeEnv();
  const now = jst(D1, "12:05");
  for (let i = 0; i < 3; i++) await hit(h.env, "reply", "B", now);
  await hit(h.env, "request", "B", now);
  const dayB = Math.floor(now.getTime() / 86_400_000), hourB = Math.floor(now.getTime() / 3_600_000);
  h.db.prepare("INSERT INTO rate_hits (scope, id, bucket, n) VALUES ('request','B',?,5), ('reply','B',?,5), ('reply','B',?,5)").run(dayB - 5, hourB - 1, hourB - 2);
  await pruneRateHits(h.env, now);
  const rows = (h.db.prepare("SELECT scope, bucket, n FROM rate_hits ORDER BY scope, bucket").all() as any[]).map((r) => `${r.scope}:${r.bucket}:${r.n}`);
  assert.deepEqual(rows, [`reply:${hourB - 1}:5`, `reply:${hourB}:3`, `request:${dayB}:1`]);
});

// ---------- ブロック一覧 ----------
test("ブロック:GET /v1/blocks で 一覧 ・ DELETE /v1/blocks/:uid で 解除", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  assert.equal((await call(h, "POST", "/v1/blocks", { uid: "A", json: { uid: "B" } })).status, 200);
  const l = await J(await call(h, "GET", "/v1/blocks", { uid: "A" }));
  assert.deepEqual(l.blocked.map((u: any) => u.uid), ["B"]);
  assert.deepEqual(l.blocked[0].tags, []);
  assert.equal((await call(h, "DELETE", "/v1/blocks/B", { uid: "A" })).status, 204);
  assert.deepEqual((await J(await call(h, "GET", "/v1/blocks", { uid: "A" }))).blocked, []);
});

// ---------- 通報で 公開から 外す(決定 7)----------
/** 通報が 外す 数に 入るのは アカウントが 3日 以上 前から ある 人 だけ。今 いる 人を 11月から いた ことに する */
const aged = (h: H) => h.db.prepare("UPDATE users SET created_at = '2026-11-01T00:00:00.000Z'").run();
async function reportWorld() {
  const h = makeEnv();
  for (const u of ["A", "B", "C", "D", "E", "F"]) await signup(h, u);     // A 公開 ・ B = 友だち ・ C D E F = 知らない 人(F は 見る だけ)
  aged(h);
  befriend(h, "A", "B");
  await goPublic(h, "A");
  for (const u of ["C", "D", "E", "F"]) assert.equal((await call(h, "POST", "/v1/follows", { uid: u, now: jst(D, "10:00"), json: { uid: "A" } })).status, 201);
  const s = postedShot(h, "A", "public");
  return { h, s };
}
const report = (h: H, uid: string, id: string, reason = "spam") => call(h, "POST", "/v1/reports", { uid, now: NOON, json: { target_type: "shot", target_id: id, reason } });
const publicIds = async (h: H, viewer: string) => {
  const p = await J(await call(h, "GET", "/v1/users/A", { uid: viewer, now: NOON }));
  const f = await J(await call(h, "GET", "/v1/feed", { uid: viewer, now: NOON }));
  return { recent: (p.recent?.shots ?? []).map((x: any) => x.id), followed: (f.followed ?? []).map((x: any) => x.id) };
};

test(`通報:同じ 写真に ちがう ${PUBLIC_HIDE_REPORTERS}人 → 公開から 外れる ・ 友だちには 見える まま ・ 同じ 人 ・ 本人の 通報は 数えない`, async () => {
  const { h, s } = await reportWorld();
  assert.deepEqual(await publicIds(h, "F"), { recent: [s], followed: [s] });
  assert.equal((await report(h, "C", s)).status, 201);
  assert.equal((await report(h, "C", s, "nudity")).status, 201);             // 同じ 人の 2回目
  assert.equal((await report(h, "A", s)).status, 201);                       // 本人
  assert.equal((await report(h, "D", s)).status, 201);
  assert.deepEqual(await publicIds(h, "F"), { recent: [s], followed: [s] }, "まだ 2人");
  assert.equal((await report(h, "E", s, "violence")).status, 201);
  assert.deepEqual(await publicIds(h, "F"), { recent: [], followed: [] }, "3人で 公開から 外れる");
  // 友だち(B)には 見える まま
  const fb = await J(await call(h, "GET", "/v1/feed", { uid: "B", now: NOON }));
  assert.deepEqual(fb.posted.map((x: any) => x.id), [s]);
  // 本人には 外れた ことが わかる(キーは 外れた 時 だけ)
  const mine = await J(await call(h, "GET", `/v1/shots/mine?day=${D}`, { uid: "A", now: NOON }));
  assert.equal(mine.shots[0].publicHidden, true);
  const fbShot = fb.posted[0];
  assert.equal("publicHidden" in fbShot, false, "友だちには 出さない");
  // あとから audience を 変えても 外れた まま
  assert.equal((await call(h, "POST", `/v1/shots/${s}/audience`, { uid: "A", now: NOON, json: { audience: "public" } })).status, 200);
  assert.deepEqual(await publicIds(h, "F"), { recent: [], followed: [] });
  // カバーに しても 友だち前には 出ない(列を 選ばない 呼び出しでも DB を 見る)
  h.db.prepare("UPDATE users SET cover_shot_id = ? WHERE uid = 'A'").run(s);
  const pf = await J(await call(h, "GET", "/v1/users/A", { uid: "F", now: NOON }));
  assert.equal(pf.coverUrl, null);
});

test("通報:運営の 一覧(外した 物が 先)・ もどす と 公開に もどり 通報は dismissed(新しい 3人で また 外れる)・ トークン なしは 403", async () => {
  const { h, s } = await reportWorld();
  const other = postedShot(h, "A", "public");
  for (const u of ["C", "D", "E"]) await report(h, u, s, u === "C" ? "nudity" : "spam");
  await report(h, "F", other);
  assert.equal((await call(h, "GET", "/admin/shots/flagged")).status, 403);
  const l = await J(await call(h, "GET", "/admin/shots/flagged", { headers: ADM, now: NOON }));
  assert.equal(l.hideAt, PUBLIC_HIDE_REPORTERS);
  assert.deepEqual(l.shots.map((x: any) => [x.id, x.reporters, x.votes, !!x.hiddenAt]), [[s, 3, 3, true], [other, 1, 1, false]]);
  assert.deepEqual([...l.shots[0].reasons].sort(), ["nudity", "spam"]);
  assert.match(l.shots[0].url, /^https:\/\/api\.test\/m\//);
  assert.equal(l.shots[0].ownerUid, "A");
  assert.equal((await call(h, "POST", `/admin/shots/${s}/restore`, { headers: ADM, now: NOON })).status, 200);
  assert.equal((await call(h, "POST", "/admin/shots/nope/restore", { headers: ADM })).status, 404);
  assert.deepEqual((await publicIds(h, "F")).recent.sort(), [s, other].sort());
  assert.deepEqual((h.db.prepare("SELECT DISTINCT status FROM reports WHERE target_id = ?").all(s) as any[]).map((r) => r.status), ["dismissed"]);
  // 同じ 3人が もう一度 → 外れない(運営が 見た 物)・ 新しい 人が 足りれば また 外れる
  await report(h, "C", s);
  assert.equal((h.db.prepare("SELECT public_hidden_at FROM shots WHERE id = ?").get(s) as any).public_hidden_at, null);
  await signup(h, "G"); await signup(h, "I"); aged(h);
  await report(h, "G", s); await report(h, "I", s);
  assert.notEqual((h.db.prepare("SELECT public_hidden_at FROM shots WHERE id = ?").get(s) as any).public_hidden_at, null);
  // 消す(今までの takedown)
  assert.equal((await call(h, "POST", `/admin/shots/${s}/takedown`, { headers: ADM, now: NOON })).status, 200);
  assert.deepEqual((await J(await call(h, "GET", "/admin/shots/flagged", { headers: ADM, now: NOON }))).shots.map((x: any) => x.id), [other]);
});

test("通報:見られない 人(持ち主に ブロック された ・ 友だちだけ の 写真の 知らない 人)・ 作った ばかりの アカウント ・ BAN の 人の 通報は 外す 数に 入らない(一覧には 出る)", async () => {
  const { h, s } = await reportWorld();
  // 持ち主(A)が ブロックした 3人 → 写真を 見られない
  for (const u of ["X1", "X2", "X3"]) await signup(h, u);
  aged(h);
  for (const u of ["X1", "X2", "X3"]) await call(h, "POST", "/v1/blocks", { uid: "A", now: NOON, json: { uid: u } });
  for (const u of ["X1", "X2", "X3"]) assert.equal((await report(h, u, s)).status, 201);
  assert.deepEqual(await publicIds(h, "F"), { recent: [s], followed: [s] }, "ブロックされた 人の 通報では 外れない");
  // 作った ばかり(3日 たって いない)の 3人
  for (const u of ["N1", "N2", "N3"]) {
    await call(h, "POST", "/v1/me", { uid: u, now: jst(D1, "08:00"), json: { handle: `${u.toLowerCase()}_new`, display_name: u, tags: [], terms_version: "2026-12-01" } });
    assert.equal((await report(h, u, s)).status, 201);
  }
  assert.deepEqual(await publicIds(h, "F"), { recent: [s], followed: [s] }, "作った ばかりの アカウントの 通報では 外れない");
  // 友だちだけ の 写真:id を 知って いても 見られない 人の 通報は 入らない(あとで 公開に しても さかのぼらない)
  const fo = postedShot(h, "A", "friends");
  for (const u of ["C", "D", "E"]) await report(h, u, fo);
  assert.equal((await call(h, "POST", `/v1/shots/${fo}/audience`, { uid: "A", now: NOON, json: { audience: "public" } })).status, 200);
  await report(h, "F", fo);
  assert.equal((h.db.prepare("SELECT public_hidden_at FROM shots WHERE id = ?").get(fo) as any).public_hidden_at, null);
  // 一覧には 全員 出る(votes は 数える 人 だけ)
  const l = await J(await call(h, "GET", "/admin/shots/flagged", { headers: ADM, now: NOON }));
  const row = l.shots.find((x: any) => x.id === s);
  assert.deepEqual([row.reporters, row.votes, row.hiddenAt], [6, 0, null]);
  // 見られる 3人の うち 1人が あとで BAN / 持ち主と ブロック → 数えなおしで 足りない
  await report(h, "C", s); await report(h, "D", s);
  h.db.prepare("UPDATE users SET banned_at = ? WHERE uid = 'D'").run(NOON.toISOString());
  await report(h, "E", s);
  assert.equal((h.db.prepare("SELECT public_hidden_at FROM shots WHERE id = ?").get(s) as any).public_hidden_at, null, "BAN の 人は 数えない");
  await report(h, "B", s);                                                     // 友だち(見られる)
  assert.notEqual((h.db.prepare("SELECT public_hidden_at FROM shots WHERE id = ?").get(s) as any).public_hidden_at, null, "見られる 3人(C ・ E ・ 友だちの B)で 外れる");
});

test("運営:名前 ・ アイコンを 初期に もどす(名前は @ID)・ 人の 通報は actioned", async () => {
  const h = makeEnv(); await signup(h, "A", "aaa_user", "まぎらわしい"); await signup(h, "B");
  h.db.prepare("UPDATE users SET avatar_key = 'avatars/A/1.jpg' WHERE uid = 'A'").run(); h.store.set("avatars/A/1.jpg", JPEG);
  await call(h, "POST", "/v1/reports", { uid: "B", json: { target_type: "user", target_id: "A", reason: "other" } });
  assert.equal((await call(h, "POST", "/admin/users/A/reset-profile", { json: {} })).status, 403);
  assert.deepEqual(await J(await call(h, "POST", "/admin/users/A/reset-profile", { headers: ADM, json: {} })), { ok: true, name: true, avatar: true });
  const u = h.db.prepare("SELECT display_name, avatar_key FROM users WHERE uid = 'A'").get() as any;
  assert.deepEqual({ ...u }, { display_name: "aaa_user", avatar_key: null });
  assert.equal(h.store.has("avatars/A/1.jpg"), false);
  assert.equal((h.db.prepare("SELECT status FROM reports WHERE target_id = 'A'").get() as any).status, "actioned");
  assert.equal((await call(h, "POST", "/admin/users/nobody/reset-profile", { headers: ADM, json: {} })).status, 404);
  h.db.prepare("UPDATE users SET display_name = 'X' WHERE uid = 'B'").run();
  assert.deepEqual(await J(await call(h, "POST", "/admin/users/B/reset-profile", { headers: ADM, json: { avatar: false } })), { ok: true, name: true, avatar: false });
});

// ---------- 問い合わせ(決定 8)----------
test("問い合わせ:ログイン 必須 ・ 本文 1〜2000字 ・ 種類 ・ 5通/日 ・ 運営は 一覧と 処理済み ・ 退会で 消える", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  const send = (uid: string | undefined, json: any, now = jst(D, "10:00")) => call(h, "POST", "/v1/support", { uid, now, json });
  assert.equal((await send(undefined, { body: "こんにちは" })).status, 401);
  for (const bad of [{ body: "" }, { body: "   " }, { body: "あ".repeat(2001) }, { body: "x", kind: "money" }, {}, { body: "x", app_version: "1.0\n" }]) assert.equal((await send("A", bad)).status, 400, JSON.stringify(bad).slice(0, 40));
  const r1 = await send("A", { kind: "bug", body: "  写真が\u0007ひらきません  ", app_version: "1.4.2 (318)" });
  assert.equal(r1.status, 201);
  const id1 = (await J(r1)).id;
  assert.equal((await send("A", { body: "😀".repeat(2000) })).status, 201, "字数は 文字で 数える(絵文字 2000)");
  for (let i = 0; i < LIMITS.support.max - 2; i++) assert.equal((await send("A", { body: `${i}` })).status, 201);
  assert.equal((await send("A", { body: "もう1通" })).status, 429);
  assert.equal((await send("B", { kind: "safety", body: "こまっています" })).status, 201, "ほかの 人は 別に 数える");
  assert.equal((await send("A", { body: "つぎの日" }, jst(D1, "10:00"))).status, 201);
  // 運営
  assert.equal((await call(h, "GET", "/admin/support")).status, 403);
  const open = await J(await call(h, "GET", "/admin/support", { headers: ADM }));
  assert.equal(open.messages.length, LIMITS.support.max + 2);
  assert.deepEqual(open.messages[0], { id: id1, uid: "A", handle: "a_user", kind: "bug", body: "写真がひらきません", appVersion: "1.4.2 (318)", createdAt: jst(D, "10:00").toISOString(), handledAt: null });
  assert.equal((await call(h, "POST", `/admin/support/${id1}/handled`, { headers: ADM, now: NOON })).status, 200);
  assert.equal((await call(h, "POST", `/admin/support/${id1}/handled`, { headers: ADM, now: NOON })).status, 200, "2回目も ok");
  assert.equal((await call(h, "POST", "/admin/support/nope/handled", { headers: ADM })).status, 404);
  const handled = await J(await call(h, "GET", "/admin/support?status=handled", { headers: ADM }));
  assert.deepEqual(handled.messages.map((m: any) => [m.id, m.handledAt]), [[id1, NOON.toISOString()]]);
  assert.equal((await J(await call(h, "GET", "/admin/support", { headers: ADM }))).messages.some((m: any) => m.id === id1), false);
  assert.equal((await J(await call(h, "GET", "/admin/support?status=all", { headers: ADM }))).messages.length, LIMITS.support.max + 2);
  // 退会
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "A" })).status, 204);
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM support_messages WHERE uid = 'A'").get() as any).n, 0);
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM support_messages WHERE uid = 'B'").get() as any).n, 1);
});

// ---------- 夜の 通知の まとめ ----------
test("夜の 通知:0:00〜9:00 の 申請 ・ フォローは ためて、9:00 すぎの cron で 1人 1通(1件 = ふつうの 文 ・ 2件 以上 = まとめ)", async () => {
  const h = makeEnv(); setNightHold(true);
  try {
    for (const u of ["A", "B", "C", "P"]) await signup(h, u);
    await goPublic(h, "B");
    // 昼は すぐ
    await call(h, "POST", "/v1/friend-requests", { uid: "P", now: jst(D, "12:00"), json: { to_uid: "A" } });
    assert.deepEqual(h.pushes.map((p) => [p.to, p.kind]), [["A", "request"]]);
    h.pushes.length = 0;
    // 夜:A → B の 申請 と C → B の フォロー、C → P の 申請
    await call(h, "POST", "/v1/friend-requests", { uid: "A", now: jst(D1, "02:00"), json: { to_uid: "B" } });
    assert.equal((await call(h, "POST", "/v1/follows", { uid: "C", now: jst(D1, "03:00"), json: { uid: "B" } })).status, 201);
    await call(h, "POST", "/v1/friend-requests", { uid: "C", now: jst(D1, "08:59"), json: { to_uid: "P" } });
    assert.equal(h.pushes.length, 0, "夜は 鳴らない");
    assert.equal((h.db.prepare("SELECT COUNT(*) n FROM push_queue").get() as any).n, 3);
    // 8:05 の cron は まだ 送らない
    await runCron(h.env, jst(D1, "08:05"));
    assert.equal(h.pushes.length, 0);
    // 9:05
    const out = await runCron(h.env, jst(D1, "09:05"));
    assert.equal(out.nightDigest, 2);
    const got = h.pushes.map((p) => [p.to, p.kind]).sort();
    assert.deepEqual(got, [["B", NIGHT_DIGEST_KIND], ["P", "request"]]);
    assert.equal(h.pushes.find((p) => p.to === "P")!.name, "C");
    assert.equal((h.db.prepare("SELECT COUNT(*) n FROM push_queue").get() as any).n, 0, "送ったら 消える");
    h.pushes.length = 0;
    await runCron(h.env, jst(D1, "10:05"));
    assert.deepEqual(h.pushes, [], "2回 鳴らない");
  } finally { setNightHold(false); }
});

test("夜の 通知:朝までに 取り消した 申請 ・ やめた フォロー ・ ブロック ・ 通知オフ は 送らない(うそを 言わない)", async () => {
  const h = makeEnv(); setNightHold(true);
  try {
    for (const u of ["A", "B", "C", "D", "E"]) await signup(h, u);
    await goPublic(h, "B");
    await call(h, "POST", "/v1/friend-requests", { uid: "A", now: jst(D1, "01:00"), json: { to_uid: "B" } });
    await call(h, "DELETE", "/v1/friend-requests/to/B", { uid: "A", now: jst(D1, "01:30") });
    await call(h, "POST", "/v1/follows", { uid: "C", now: jst(D1, "02:00"), json: { uid: "B" } });
    await call(h, "DELETE", "/v1/follows/B", { uid: "C", now: jst(D1, "02:30") });
    await call(h, "POST", "/v1/friend-requests", { uid: "D", now: jst(D1, "03:00"), json: { to_uid: "B" } });
    await call(h, "POST", "/v1/blocks", { uid: "B", now: jst(D1, "03:30"), json: { uid: "D" } });
    // E は 申請の 通知を オフ → ためない
    await call(h, "POST", "/v1/prefs", { uid: "E", json: { friend_request: false } });
    await call(h, "POST", "/v1/friend-requests", { uid: "A", now: jst(D1, "04:00"), json: { to_uid: "E" } });
    assert.equal((h.db.prepare("SELECT COUNT(*) n FROM push_queue WHERE to_uid = 'E'").get() as any).n, 0);
    await runCron(h.env, jst(D1, "09:05"));
    assert.deepEqual(h.pushes, []);
    assert.equal((h.db.prepare("SELECT COUNT(*) n FROM push_queue").get() as any).n, 0);
    // 退会した 人あての 物も 消える
    await call(h, "POST", "/v1/friend-requests", { uid: "A", now: jst("2026-12-03", "01:00"), json: { to_uid: "C" } });
    assert.equal((await call(h, "DELETE", "/v1/me", { uid: "A" })).status, 204);
    assert.equal((h.db.prepare("SELECT COUNT(*) n FROM push_queue").get() as any).n, 0);
  } finally { setNightHold(false); }
});

test("夜の 通知:まとめの 文は 表から(数 ・ 名前 なし ・ わかち書き なし)・ 押しても 裏で 起こさない", () => {
  const body = copy("s52_push.nightDigest");
  assert.ok(body.length > 0);
  assert.equal(/\d/.test(body), false);
  assert.equal(WAKACHI.test(body), false);
  const p: any = apnsPayload({ title: "Lattag", body, kind: NIGHT_DIGEST_KIND });
  assert.equal(p.aps["content-available"], undefined);
  assert.equal(p.kind, NIGHT_DIGEST_KIND);
  assert.equal(p.fromUid, undefined);
});
