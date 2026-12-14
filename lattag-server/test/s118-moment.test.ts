import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, JPEG, jst, makeEnv, signup, type H } from "./harness.ts";
import { setPushSink } from "../src/push.ts";
import { apnsPayload, type PushNote } from "../src/apns.ts";
import { runMomentTick, runScheduled, MOMENT_CRON } from "../src/cron.ts";
import { isRestDay, momentHash, momentWindow, setMomentFeatures, syncPairs, takenInMoment, LAST_START, REST_FIRST, WEEKDAY_FIRST } from "../src/moment.ts";
import { addDays } from "../src/clock.ts";

// S118L:First Take(1日 1回 ・ みんな 同じ 10分)・ みんなの お題(prompt_key)・ Sync(3分 以内に 撮った 友だち)

const TZ = "Asia/Tokyo";

test("First Take:アプリ(SameMinuteS118Tests)と 同じ 見本の 値", () => {
  assert.equal(momentHash("lattag.sameminute.v1|2026-12-14|Asia/Tokyo"), 232544902);
  assert.equal(momentHash(""), 2872998923);
  assert.equal(momentHash("あ"), 3354114384);
  const want: Record<string, string> = { "2026-12-14": "20:45", "2026-12-15": "16:30", "2026-12-16": "16:55", "2026-12-19": "20:20", "2026-12-20": "14:40",
    "2026-12-31": "11:45", "2027-01-01": "11:35", "2027-01-11": "17:35", "2027-03-22": "14:45" };
  for (const [d, hhmm] of Object.entries(want)) assert.equal(momentWindow(d, TZ).hhmm, hhmm, d);
  assert.equal(momentWindow("2026-12-14", TZ).start.toISOString(), "2026-12-14T11:45:00.000Z");
  assert.equal(momentWindow("2026-12-14", "America/Los_Angeles").hhmm, "20:35");
});

test("First Take:平日は 16:00〜21:30 ・ 土日祝 ・ 年末年始は 11:00〜21:30 ・ 5分 きざみ ・ 10分(1年 ぶん)", () => {
  const seen = new Set<string>();
  for (let i = 0; i < 366; i++) {
    const day = addDays("2027-01-01", i);
    const w = momentWindow(day, TZ);
    const [h, m] = w.hhmm.split(":").map(Number), min = h * 60 + m;
    assert.equal(min % 5, 0, day);
    assert.ok(min >= (isRestDay(day, TZ) ? REST_FIRST : WEEKDAY_FIRST) && min <= LAST_START, `${day} ${w.hhmm}`);
    assert.equal(w.end.getTime() - w.start.getTime(), 600_000);
    seen.add(w.hhmm);
  }
  assert.ok(seen.size > 60, "毎日 ちがう 時刻");                                       // ほぼ 毎日 ちがう
  assert.equal(isRestDay("2026-12-14", TZ), false);                                     // 月曜
  assert.equal(isRestDay("2026-12-19", TZ), true);                                      // 土曜
  assert.equal(isRestDay("2026-09-22", TZ), true);                                      // 国民の休日
  assert.equal(isRestDay("2026-12-29", TZ), true);                                      // 年末年始
  assert.equal(isRestDay("2026-12-29", "Europe/London"), false);                        // 日本の tz だけ
});

test("First Take:撮った 時刻が 10分の 中か(はじまりは 入る ・ おわりは 入らない)", () => {
  const w = momentWindow("2026-12-14", TZ);
  assert.equal(takenInMoment(w.start.toISOString(), "2026-12-14", TZ), true);
  assert.equal(takenInMoment(new Date(w.end.getTime() - 1000).toISOString(), "2026-12-14", TZ), true);
  assert.equal(takenInMoment(w.end.toISOString(), "2026-12-14", TZ), false);
  assert.equal(takenInMoment(new Date(w.start.getTime() - 1000).toISOString(), "2026-12-14", TZ), false);
  assert.equal(takenInMoment(w.start.toISOString(), "2026-12-14", "Not/AZone"), false);       // 読めない tz は 入れない
});

function capture() {
  const got: { to: string; kind: string; note?: PushNote }[] = [];
  setPushSink((to, kind, _n, _from, note) => got.push({ to, kind, note }));
  return got;
}
const device = (h: H, uid: string) => h.db.prepare("INSERT INTO devices (uid, token, env, updated_at) VALUES (?, ?, 'production', ?)").run(uid, `tok-${uid}`, "2026-12-01T00:00:00.000Z");

test("First Take の 通知:10分が はじまった 回に 1回 だけ ・ 設定 オフ ・ 端末なし ・ 今日 3枚 撮った 人には 送らない", async () => {
  const h = makeEnv(); setMomentFeatures(true);
  for (const u of ["A", "B", "C", "D", "E"]) await signup(h, u);
  for (const u of ["A", "B", "D", "E"]) device(h, u);                                    // C は 端末なし
  await call(h, "PUT", "/v1/prefs", { uid: "B", json: { moment: false } });              // B は オフ
  const w = momentWindow("2026-12-14", TZ);
  for (let i = 0; i < 3; i++) h.db.prepare("INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, state) VALUES (?,?,?,?,?,?,?,?,'sealed')")
    .run(`d-${i}`, "D", `cd-${i}`, jst("2026-12-14", "12:00").toISOString(), "2026-12-14", "x", "x", "2099-01-01T00:00:00.000Z");   // D は もう 3枚
  h.db.prepare("UPDATE users SET deleted_at = ? WHERE uid = 'E'").run("2026-12-10T00:00:00.000Z");                                       // E は 退会

  const got = capture();
  assert.equal(await runMomentTick(h.env, new Date(w.start.getTime() - 5 * 60_000)), 0);   // まだ
  assert.equal(got.length, 0);
  assert.equal(await runMomentTick(h.env, w.start), 1);
  assert.deepEqual(got.map((g) => [g.to, g.kind]), [["A", "moment"]]);
  const n = got[0].note!;
  assert.equal(n.title, "First Take");
  assert.equal(n.body, "いまから10分。撮りなおしなしの1枚を。");
  assert.equal(n.data?.["lt.en.body"], "10 minutes, starting now. One shot, no retakes.");
  assert.equal(n.data?.["lt.en.title"], "First Take");
  assert.equal(n.expiresAt, Math.floor(w.end.getTime() / 1000));                          // 10分を すぎたら 届けない
  assert.equal(await runMomentTick(h.env, new Date(w.start.getTime() + 5 * 60_000)), 0);    // 同じ 日は 2回 送らない
  assert.equal(await runMomentTick(h.env, w.end), 0);
  assert.equal(got.length, 1);
});

test("First Take の 通知:cron が おくれても 10分の 中なら 1回 ・ おわった あとは 送らない ・ cron の 名前で 分ける", async () => {
  const h = makeEnv(); setMomentFeatures(true);
  await signup(h, "A"); device(h, "A");
  const w = momentWindow("2026-12-15", TZ);
  const got = capture();
  await runScheduled(h.env, w.end, MOMENT_CRON);                                          // おわった 時刻 → 送らない
  assert.equal(got.length, 0);
  await runScheduled(h.env, new Date(w.start.getTime() + 5 * 60_000), "5 * * * *");          // 毎時の 片づけ では 送らない
  assert.equal(got.length, 0);
  await runScheduled(h.env, new Date(w.start.getTime() + 5 * 60_000), MOMENT_CRON);
  assert.deepEqual(got.map((g) => g.kind), ["moment"]);
});

test("First Take の 通知:APNs の 中身(First Take の 題 ・ 裏で 起こさない ・ time-sensitive に しない)", () => {
  const p = apnsPayload({ title: "First Take", body: "x", kind: "moment", threadId: "moment", mutable: true, data: { "lt.en.body": "y" } }) as any;
  assert.equal(p.aps["interruption-level"], "active");
  assert.equal(p.aps["content-available"], undefined);
  assert.equal(p.aps["thread-id"], "moment");
  assert.equal(p.aps["mutable-content"], 1);
  assert.equal(p["lt.en.body"], "y");
  assert.equal(p.kind, "moment");
  assert.equal(p["lt.kind"], undefined);                                                   // 人の 通知の 拡張(顔を つける)には 入れない
});

test("通知の 設定:moment(初期 オン)を 返し、オフに できる", async () => {
  const h = makeEnv(); await signup(h, "A");
  assert.equal((await J(await call(h, "GET", "/v1/prefs", { uid: "A" }))).moment, true);
  await call(h, "PUT", "/v1/prefs", { uid: "A", json: { moment: false } });
  assert.equal((await J(await call(h, "GET", "/v1/prefs", { uid: "A" }))).moment, false);
});

// ---- フィード ----
const D = "2026-12-14", D1 = "2026-12-15";
let seq = 0;
function putShot(h: H, owner: string, takenAt: Date, o: { state?: string; prompt?: string | null } = {}) {
  const id = `00000000-0000-4000-9118-${String(++seq).padStart(12, "0")}`;
  const full = `shots/${owner}/${id}/full.jpg`;
  h.store.set(full, JPEG);
  const state = o.state ?? "posted";
  h.db.prepare(`INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, tags_json, state, full_key, opened_at, posted_at, audience, kind, prompt_key)
    VALUES (?,?,?,?,?,?,?,?,'[]',?,?,?,?,'friends','photo',?)`).run(id, owner, `c-${id}`, takenAt.toISOString(), D, jst(D1, "09:00").toISOString(), jst(D1, "24:00").toISOString(),
    new Date(takenAt.getTime() + 7 * 86_400_000).toISOString(), state, full, state === "sealed" ? null : jst(D1, "09:30").toISOString(), state === "posted" ? jst(D1, "10:00").toISOString() : null, o.prompt ?? null);
  return id;
}
async function world() {
  const h = makeEnv(); setMomentFeatures(true);
  for (const u of ["A", "B", "C", "E"]) await signup(h, u);
  befriend(h, "A", "B"); befriend(h, "A", "C"); befriend(h, "A", "E");
  return h;
}
const NOON = jst(D1, "12:00");

test("フィード:10分の 中で 撮った 1枚に inMoment ・ きのうの 10分(moment)・ 外の 1枚には 付けない", async () => {
  const h = await world();
  const w = momentWindow(D, TZ);
  const inB = putShot(h, "B", new Date(w.start.getTime() + 120_000));
  const outC = putShot(h, "C", new Date(w.start.getTime() - 3600_000));
  const mine = putShot(h, "A", new Date(w.start.getTime() + 60_000), { state: "opened" });
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }));
  const byId = Object.fromEntries(f.posted.map((p: any) => [p.id, p]));
  assert.equal(byId[inB].inMoment, true);
  assert.equal("inMoment" in byId[outC], false);
  assert.equal(f.me.find((m: any) => m.id === mine).inMoment, true);
  assert.deepEqual(f.moment, { day: D, startAt: w.start.toISOString(), endAt: w.end.toISOString() });
});

test("フィード:First Take に なるのは 10分の 中の 最初の 1枚 だけ(2枚目は ふつう ・ 前に 撮った 1枚も 数えない)", async () => {
  const h = await world();
  const w = momentWindow(D, TZ);
  const before = putShot(h, "B", new Date(w.start.getTime() - 600_000));
  const first = putShot(h, "B", new Date(w.start.getTime() + 30_000));
  const second = putShot(h, "B", new Date(w.start.getTime() + 300_000));
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }));
  const byId = Object.fromEntries(f.posted.map((p: any) => [p.id, p]));
  assert.equal("inMoment" in byId[before], false);
  assert.equal(byId[first].inMoment, true);
  assert.equal("inMoment" in byId[second], false);
});

test("フィード:だれも 10分の 中に いない 日は moment を 付けない ・ 切った 時(古い テスト)は 何も 付けない", async () => {
  const h = await world();
  const w = momentWindow(D, TZ);
  putShot(h, "B", new Date(w.start.getTime() - 3600_000));
  assert.equal("moment" in (await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }))), false);
  putShot(h, "C", new Date(w.start.getTime() + 1000));
  setMomentFeatures(false);
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }));
  assert.equal("moment" in f, false);
  assert.ok(f.posted.every((p: any) => !("inMoment" in p)));
});

test("Sync:自分の ひらいた 1枚と 3分 以内の 友だちの 1枚 ・ 1人 1枚 ・ 2人まで ・ 近い 順", async () => {
  const h = await world();
  const t0 = jst(D, "18:00");
  const mineOpen = putShot(h, "A", t0, { state: "opened" });
  putShot(h, "A", jst(D, "13:00"), { state: "sealed" });                                       // まだ ひらいて いない 1枚とは 組まない
  const b1 = putShot(h, "B", new Date(t0.getTime() + 170_000));                              // 2分50秒
  const b2 = putShot(h, "B", new Date(t0.getTime() + 30_000));                               // 30秒(B は こちら)
  const c1 = putShot(h, "C", new Date(t0.getTime() - 60_000));                               // 1分
  const e1 = putShot(h, "E", new Date(t0.getTime() + 150_000));                              // 2分30秒(3人目 → 出さない)
  const late = putShot(h, "C", jst(D, "13:01"));                                             // sealed とは 組まない
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }));
  const byId = Object.fromEntries(f.posted.map((p: any) => [p.id, p]));
  assert.equal(byId[b2].syncWith, mineOpen);
  assert.equal(byId[b2].syncAt, t0.toISOString());
  assert.equal(byId[c1].syncWith, mineOpen);
  for (const id of [b1, e1, late]) assert.equal("syncWith" in byId[id], false, id);
});

test("Sync の 組みあわせ(純粋):3分 ちょうどは 入る ・ こえたら 入らない", () => {
  const m = [{ id: "m", taken_at: "2026-12-14T09:00:00.000Z" }];
  assert.equal(syncPairs(m, [{ id: "x", owner_uid: "B", taken_at: "2026-12-14T09:03:00.000Z" }]).get("x")?.id, "m");
  assert.equal(syncPairs(m, [{ id: "x", owner_uid: "B", taken_at: "2026-12-14T09:03:00.001Z" }]).size, 0);
});

test("お題:撮った 日と 同じ promptKey だけ のこす ・ 自分の /shots/mine と 友だちの フィードに 出る", async () => {
  const h = await world();
  const now = jst(D, "17:00");
  const ok = await J(await call(h, "POST", "/v1/shots", { uid: "B", now, json: { client_shot_id: "b-prompt-0001", tags: [], promptKey: D } }));
  const ng = await J(await call(h, "POST", "/v1/shots", { uid: "B", now, json: { client_shot_id: "b-prompt-0002", tags: [], promptKey: "2026-12-13" } }));
  assert.equal((await call(h, "POST", "/v1/shots", { uid: "B", now, json: { client_shot_id: "b-prompt-0003", tags: [], promptKey: "きょう" } })).status, 400);
  const row = (id: string) => h.db.prepare("SELECT prompt_key FROM shots WHERE id = ?").get(id) as any;
  assert.equal(row(ok.shot_id).prompt_key, D);
  assert.equal(row(ng.shot_id).prompt_key, null);
  const mine = await J(await call(h, "GET", "/v1/shots/mine", { uid: "B", now }));
  assert.equal(mine.shots.find((s: any) => s.id === ok.shot_id).promptKey, D);
  assert.equal("promptKey" in mine.shots.find((s: any) => s.id === ng.shot_id), false);
  // 次の 日:B が のせる → A の フィードで お題つき
  h.db.prepare("UPDATE shots SET state = 'posted', full_key = 'k', opened_at = ?, posted_at = ? WHERE id = ?").run(jst(D1, "09:30").toISOString(), jst(D1, "10:00").toISOString(), ok.shot_id);
  h.store.set("k", JPEG);
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: NOON }));
  assert.equal(f.posted.find((p: any) => p.id === ok.shot_id).promptKey, D);
});

test("10分の 間は 友だちの「投稿しました」を 送らない ・ 外では 送る", async () => {
  const h = await world();
  const w = momentWindow(D1, TZ);
  const got = capture();
  const s1 = putShot(h, "B", jst(D, "12:00"), { state: "opened" });
  await call(h, "POST", `/v1/shots/${s1}/post`, { uid: "B", now: new Date(w.start.getTime() + 60_000), json: {} });
  assert.equal(got.filter((g) => g.kind === "post").length, 0);
  const s2 = putShot(h, "B", jst(D, "12:30"), { state: "opened" });
  await call(h, "POST", `/v1/shots/${s2}/post`, { uid: "B", now: new Date(w.end.getTime() + 60_000), json: {} });
  assert.deepEqual(got.filter((g) => g.kind === "post").map((g) => g.to), ["A"]);
});
