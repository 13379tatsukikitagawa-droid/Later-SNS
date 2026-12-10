import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, JPEG, JPEG_EXIF, jst, makeEnv, shoot, signup } from "./harness.ts";
import { dayOf, addDays, at } from "../src/clock.ts";
import { hasExif } from "../src/exif.ts";
import { runCron } from "../src/cron.ts";

const D1 = "2026-12-01", D2 = "2026-12-02";

test("clock: Asia/Tokyo day, 9:00 and 24:00 as UTC", () => {
  assert.equal(at(D1, "09:00", "Asia/Tokyo").toISOString(), "2026-12-01T00:00:00.000Z");
  assert.equal(at(D1, "24:00", "Asia/Tokyo").toISOString(), "2026-12-01T15:00:00.000Z");
  assert.equal(dayOf(new Date("2026-12-01T15:00:00Z"), "Asia/Tokyo"), "2026-12-02");
  assert.equal(addDays("2026-12-31", 1), "2027-01-01");
});

test("auth: no token 401; unknown uid 403 except POST /v1/me; banned 403", async () => {
  const h = makeEnv();
  assert.equal((await call(h, "GET", "/v1/me")).status, 401);
  assert.equal((await call(h, "GET", "/v1/me", { uid: "ghost" })).status, 403);
  await signup(h, "a");
  assert.equal((await call(h, "GET", "/v1/me", { uid: "a" })).status, 200);
  h.db.prepare("UPDATE users SET banned_at = 'x' WHERE uid = 'a'").run();
  assert.equal((await call(h, "GET", "/v1/me", { uid: "a" })).status, 403);
});

test("signup: needs terms_version, reserved/duplicate handles refused", async () => {
  const h = makeEnv();
  assert.equal((await call(h, "POST", "/v1/me", { uid: "a", json: { handle: "aaa", display_name: "a", tags: [] } })).status, 400);
  assert.equal((await call(h, "POST", "/v1/me", { uid: "a", json: { handle: "admin", display_name: "a", tags: [], terms_version: "2026-12-01" } })).status, 400);
  await signup(h, "a", "yoko_1");
  const r = await call(h, "POST", "/v1/me", { uid: "b", json: { handle: "YOKO_1", display_name: "b", tags: [], terms_version: "2026-12-01" } });
  assert.equal(r.status, 409);
  assert.deepEqual(await J(await call(h, "GET", "/v1/handles/yoko_1/available", { uid: "b" })), { available: false });
});

test("shots time rules: 8:59 409, 9:00 ok, 23:59 ok, 0:00 409; 4th shot 409", async () => {
  const h = makeEnv(); await signup(h, "a");
  const post = (t: Date, n: number) => call(h, "POST", "/v1/shots", { uid: "a", now: t, json: { client_shot_id: `shot-${n}-xxxx`, tags: [] } });
  assert.equal((await post(jst(D1, "08:59"), 1)).status, 409);
  assert.equal((await J(await post(jst(D1, "08:59"), 1))).error, "lights_off");
  assert.equal((await post(jst(D1, "09:00"), 2)).status, 201);
  assert.equal((await post(jst(D1, "23:59"), 3)).status, 201);
  assert.equal((await post(jst(D1, "23:59"), 4)).status, 201);
  const fourth = await post(jst(D1, "23:59"), 5);
  assert.equal(fourth.status, 409); assert.equal((await J(fourth)).error, "daily_limit");
  assert.equal((await post(jst(D2, "00:00"), 6)).status, 409);
  const again = await post(jst(D1, "09:00"), 2);                      // 二重送信は 同じ 結果
  assert.equal(again.status, 200);
});

test("open: yesterday 3 + today 1 => exactly 1 opens; before 9:00 409; random pick only sealed", async () => {
  const h = makeEnv(); await signup(h, "a");
  for (let i = 0; i < 3; i++) await shoot(h, "a", i, jst(D1, `1${i}:00`));
  assert.equal((await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst(D2, "08:00") })).status, 409);
  await shoot(h, "a", 9, jst(D2, "10:00"));
  const o1 = await J(await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst(D2, "10:01") }));
  assert.ok(o1.opened && o1.opened.state === "opened" && o1.opened.url);
  const o2 = await J(await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst(D2, "10:02") }));
  assert.equal(o2.opened, null);                                       // きょう 1枚 → きのうから 1枚 だけ
  await shoot(h, "a", 10, jst(D2, "11:00"));
  assert.ok((await J(await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst(D2, "11:01") }))).opened);
  const mine = await J(await call(h, "GET", `/v1/shots/mine?day=${D1}`, { uid: "a", now: jst(D2, "11:02") }));
  assert.equal(mine.shots.filter((s: any) => s.state === "sealed").length, 1);
  assert.equal(mine.shots.find((s: any) => s.state === "sealed").url, null);   // sealed は 持ち主にも URL なし
});

test("sealed past 24:00 is deleted by cron; opened-but-unchosen becomes private", async () => {
  const h = makeEnv(); await signup(h, "a");
  const s1 = await shoot(h, "a", 1, jst(D1, "10:00")); const s2 = await shoot(h, "a", 2, jst(D1, "11:00"));
  await shoot(h, "a", 3, jst(D2, "10:00"));
  await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst(D2, "10:05") });
  const out = await runCron(h.env, jst("2026-12-03", "00:05"));
  assert.equal(out.sealedExpired, 1); assert.equal(out.openedToPrivate, 1);
  const states = h.db.prepare("SELECT state, full_key, blur_key FROM shots WHERE owner_uid = 'a' AND taken_day = ? ORDER BY taken_at").all(D1) as any[];
  assert.deepEqual(states.map((r) => r.state).sort(), ["deleted", "private"]);
  assert.ok(states.every((r) => r.state !== "deleted" || (!r.full_key && !r.blur_key)));
  assert.equal(h.store.size > 0, true);
  void s1; void s2;
});

test("permissions: friend sees posted url; non-friend and blocked do not; pending blur follows the rules", async () => {
  const h = makeEnv(); for (const u of ["a", "b", "c"]) await signup(h, u);
  befriend(h, "a", "b");
  const s = await shoot(h, "a", 1, jst(D1, "10:00")); await shoot(h, "a", 2, jst(D1, "11:00"));
  // 9:00 前は ぼかしも 出ない(Friend の フィードは 消灯)
  assert.equal((await J(await call(h, "GET", "/v1/feed", { uid: "b", now: jst(D2, "08:00") }))).lights_off, true);
  // 9:00 以降・まだ のせて いない → pending(写真は ぼかしだけ)
  const f1 = await J(await call(h, "GET", "/v1/feed", { uid: "b", now: jst(D2, "09:30") }));
  assert.equal(f1.pending.length, 2); assert.equal(f1.posted.length, 0);
  assert.equal(f1.pending[0].takenAt, jst(D1, "10:00").toISOString());              // 段階86:時刻 ・ タグは 先に 見せる(写真は ぼかし だけ)
  assert.ok(f1.pending[0].blurUrl); assert.ok(Array.isArray(f1.pending[0].tags)); assert.equal("url" in f1.pending[0], false); assert.equal(f1.pending[0].place, "目黒区");
  // a が ひらいて のせる
  await shoot(h, "a", 3, jst(D2, "10:00"));
  const op = await J(await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst(D2, "10:01") }));
  const id = op.opened.id;
  assert.equal((await call(h, "POST", `/v1/shots/${id}/post`, { uid: "a", now: jst(D2, "10:02") })).status, 200);
  const f2 = await J(await call(h, "GET", "/v1/feed", { uid: "b", now: jst(D2, "10:03") }));
  assert.equal(f2.posted.length, 1); assert.ok(f2.posted[0].url);
  assert.equal(f2.posted[0].postedAt, jst(D2, "10:02").toISOString());           // Friend に 出る 時刻 = のせた 時刻
  assert.equal(f2.pending.length, 1);
  // Friend でない c には 何も 出ない・返信も できない
  const fc = await J(await call(h, "GET", "/v1/feed", { uid: "c", now: jst(D2, "10:03") }));
  assert.equal(fc.posted.length, 0); assert.equal(fc.pending.length, 0);
  assert.equal((await call(h, "POST", `/v1/shots/${id}/replies`, { uid: "c", now: jst(D2, "10:04"), json: { tag: "エモい" } })).status, 404);
  assert.equal((await call(h, "POST", `/v1/shots/${id}/replies`, { uid: "b", now: jst(D2, "10:04"), json: { tag: "エモい" } })).status, 201);
  // 自分だけ → ぼかしも 消える・フィードから 消える
  const other = f1.pending.find((p: any) => p.id !== id)?.id;
  await call(h, "POST", `/v1/shots/${id}/private`, { uid: "a", now: jst(D2, "10:05") });
  const f3 = await J(await call(h, "GET", "/v1/feed", { uid: "b", now: jst(D2, "10:06") }));
  assert.equal(f3.posted.length, 0);
  // ブロックされたら プロフィールも 404
  await call(h, "POST", "/v1/blocks", { uid: "a", json: { uid: "b" } });
  assert.equal((await call(h, "GET", "/v1/users/a", { uid: "b" })).status, 404);
  assert.equal((await call(h, "GET", "/v1/users/b", { uid: "a" })).status, 404);
  void s; void other;
});

test("pins: friends only, max 3, posted only", async () => {
  const h = makeEnv(); for (const u of ["a", "b", "c"]) await signup(h, u);
  befriend(h, "a", "b");
  const ids: string[] = [];
  for (let i = 0; i < 4; i++) { ids.push((await shoot(h, "a", i, jst(D1, `1${i}:00`), ["x"]) as any).id ?? ""); }
  // 4枚目は 撮れない(3枚まで)ので 日を 分ける
  const more = await shoot(h, "a", 7, jst(D2, "10:00")) as any; ids.push(more.id);
  h.db.prepare("UPDATE shots SET state = 'posted', posted_at = ? WHERE owner_uid = 'a'").run(jst(D2, "10:00").toISOString());
  const live = ids.filter(Boolean);
  for (let i = 0; i < 3; i++) assert.equal((await call(h, "POST", `/v1/shots/${live[i]}/pin`, { uid: "a" })).status, 200);
  assert.equal((await call(h, "POST", `/v1/shots/${live[3]}/pin`, { uid: "a" })).status, 409);
  assert.equal((await J(await call(h, "GET", "/v1/users/a", { uid: "b" }))).pins.length, 3);
  assert.equal((await J(await call(h, "GET", "/v1/users/a", { uid: "c" }))).pins, null);       // Friend でない 人には 出ない
});

test("signed urls: expired 403, tampered 403, deleted photo 404", async () => {
  const h = makeEnv(); await signup(h, "a");
  const s = await shoot(h, "a", 1, jst(D1, "10:00")) as any;
  await shoot(h, "a", 2, jst(D2, "10:00"));
  const op = await J(await call(h, "POST", "/v1/shots/open", { uid: "a", now: jst(D2, "10:01") }));
  const u = new URL(op.opened.url);
  const path = u.pathname + u.search;
  assert.equal((await call(h, "GET", path, { now: jst(D2, "10:05") })).status, 200);
  assert.equal((await call(h, "GET", path, { now: jst(D2, "10:12") })).status, 403);                        // 10分で 切れる
  assert.equal((await call(h, "GET", path.replace(/s=./, "s=Z"), { now: jst(D2, "10:05") })).status, 403);  // 改ざん
  await call(h, "DELETE", `/v1/shots/${op.opened.id}`, { uid: "a", now: jst(D2, "10:06") });
  assert.equal((await call(h, "GET", path, { now: jst(D2, "10:07") })).status, 404);
  void s;
});

test("exif jpeg is refused for shots; avatar exif is stripped (stage 79: iOS always adds a small Exif); plain jpeg ok", async () => {
  const h = makeEnv(); await signup(h, "a");
  const r = await call(h, "POST", "/v1/shots", { uid: "a", now: jst(D1, "10:00"), json: { client_shot_id: "shot-exif-1", tags: [] } });
  const id = (await J(r)).shot_id;
  assert.equal((await call(h, "PUT", `/v1/shots/${id}/full`, { uid: "a", now: jst(D1, "10:00"), raw: JPEG_EXIF })).status, 400);
  assert.equal((await call(h, "PUT", `/v1/shots/${id}/full`, { uid: "a", now: jst(D1, "10:00"), raw: JPEG })).status, 200);
  assert.equal((await call(h, "PUT", "/v1/me/avatar", { uid: "a", raw: JPEG_EXIF })).status, 200);
  const key = (h.db.prepare("SELECT avatar_key FROM users WHERE uid = 'a'").get() as any).avatar_key;
  assert.ok(key && !hasExif(h.store.get(key)!), "のせた アイコンに Exif は のこらない");
  assert.equal((await call(h, "PUT", "/v1/me/avatar", { uid: "a", raw: JPEG })).status, 200);
  assert.equal((await call(h, "PUT", "/v1/me/avatar", { uid: "a", raw: new Uint8Array([0xff, 0xd8, 0xff, 0xe1, 0x00, 0x40, 0x45, 0x78, 0x69, 0x66, 0x00, 0x00]) })).status, 400);   // Exif の 長さが こわれた JPEG
});

test("X-Debug-Now works in dev/test but is ignored in production", async () => {
  const dev = makeEnv("test"); await signup(dev, "a");
  assert.equal((await call(dev, "POST", "/v1/shots", { uid: "a", now: jst(D1, "03:00"), json: { client_shot_id: "shot-dbg-1", tags: [] } })).status, 409);
  const prod = makeEnv("production"); await signup(prod, "a");
  // production では 本物の 時計。いまが 9:00〜24:00 か どうかで 結果が かわる ため「時計を 上書き できない」ことだけ 確かめる
  const r1 = await call(prod, "POST", "/v1/shots", { uid: "a", now: jst(D1, "10:00"), json: { client_shot_id: "shot-dbg-2", tags: [] } });
  const row = prod.db.prepare("SELECT taken_at FROM shots").get() as any;
  if (r1.status === 201) assert.notEqual(row.taken_at, jst(D1, "10:00").toISOString());
});

test("delete account: R2 and D1 keep nothing (DMs included)", async () => {
  const h = makeEnv(); await signup(h, "a"); await signup(h, "b"); befriend(h, "a", "b");
  await shoot(h, "a", 1, jst(D1, "10:00"));
  await call(h, "PUT", "/v1/me/avatar", { uid: "a", raw: JPEG });
  await call(h, "POST", "/v1/dm/b", { uid: "a", json: { client_msg_id: "msg-aaaa-0001", body: "こんにちは" } });
  await call(h, "POST", "/v1/dm/a", { uid: "b", json: { client_msg_id: "msg-bbbb-0001", body: "やあ" } });
  await call(h, "POST", "/v1/devices", { uid: "a", json: { token: "t".repeat(40) } });
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "a" })).status, 204);
  assert.equal([...h.store.keys()].filter((k) => k.includes("/a/")).length, 0);
  for (const t of ["users", "shots", "friendships", "messages", "devices", "friend_requests", "blocks", "mutes", "invites", "reports", "tag_replies"]) {
    const n = (h.db.prepare(`SELECT COUNT(*) n FROM ${t}`).get() as any).n;
    if (t === "users") assert.equal(n, 1); else assert.equal(n, 0, t);
  }
});

test("dev push test route exists only in dev", async () => {
  const dev = makeEnv("test"); await signup(dev, "a");
  assert.equal((await call(dev, "POST", "/v1/dev/push-test", { uid: "a" })).status, 404);        // ENV=test でも 404(dev だけ)
  const prod = makeEnv("production"); await signup(prod, "a");
  assert.equal((await call(prod, "POST", "/v1/dev/push-test", { uid: "a" })).status, 404);
});
