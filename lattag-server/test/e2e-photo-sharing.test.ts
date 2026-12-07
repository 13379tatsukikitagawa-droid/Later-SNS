// 段階34:友だちの 写真が 共有されて 見られる まで を、最初から 最後まで 1本の 物語で 通す。
// ・本物の Worker を ローカルで 動かす(`wrangler dev --env dev --local`)。D1 は `wrangler d1 migrations apply --local` で
//   migrations を 全部 当てた 使い捨ての 置き場(--persist-to)、R2 も ローカル。本番 ・ dev の workers.dev には 一切 つながない
// ・本人は ENV dev / test だけで 効く X-Dev-Uid(+ X-Admin-Token)、時刻は X-Debug-Now
// ・7日 すぎの 片づけは 本物の scheduled(cron)を ローカルで 起こす(`/__scheduled`)。cron は 本物の 時計で 動くので、
//   物語の 日付は「今日の 10日前」に 置く(写真の 7日の 期限は もう すぎて いる)
// ・途中の 本物の 返事を `LaterTests/Fixtures/e2e/*.json` に 書き出す(日付は 2026-12-01 起点に ずらし、ID ・ 署名は 決まった 値に 置きかえる)。
//   アプリ側の `StageE2EFeedContractTests` が それを アプリの 型で 読む(形が ずれたら そこが 落ちる)
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawn, execFile, type ChildProcess } from "node:child_process";
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { addDays, at, dayOf } from "../src/clock.ts";
import { hasExif, isJpeg } from "../src/exif.ts";

// workers-types の URL と node の URL の 型が ちがう ので、ファイルの 場所は 文字列で 持つ(harness.ts と 同じく as any)
const here = (p: string) => fileURLToPath(new URL(p, import.meta.url) as any);
const ROOT = here("..");
const WRANGLER = join(ROOT, "node_modules", ".bin", "wrangler");
const FIXTURES = here("../../LaterTests/Fixtures/e2e/");
const ADMIN = "adm_e2e_local_only";
const TZ = "Asia/Tokyo";

const A = "sim_e2e_a", B = "sim_e2e_b", C = "sim_e2e_c", E = "sim_e2e_e";        // E = はじめから A の 友だち(cron の あと を 見る 人)

// ---- 画像:カメラの 出力(EXIF つき)→ アプリが EXIF を 取った 物を 送る ----
const RAW_FULL = new Uint8Array(readFileSync(here("./fixtures/e2e_full.jpg")));
const RAW_BLUR = new Uint8Array(readFileSync(here("./fixtures/e2e_blur.jpg")));
/** APP1(Exif / XMP)を 取りのぞく(アプリの ShotImagePrep が 焼きなおして メタデータを 落とすのと 同じ 結果) */
export function stripApp1(b: Uint8Array): Uint8Array {
  const out: number[] = [0xff, 0xd8];
  let i = 2;
  while (i + 4 <= b.length && b[i] === 0xff) {
    const marker = b[i + 1];
    if (marker === 0xda) break;                                                       // ここから 画像データ
    const len = (b[i + 2] << 8) | b[i + 3];
    if (marker !== 0xe1) for (let k = i; k < i + 2 + len; k++) out.push(b[k]);
    i += 2 + len;
  }
  for (let k = i; k < b.length; k++) out.push(b[k]);
  return new Uint8Array(out);
}
const FULL_A = stripApp1(RAW_FULL), BLUR_A = stripApp1(RAW_BLUR);
// B の 写真は バイトを 1つ かえて A と 見分ける(コメント COM を 足す)
const withComment = (b: Uint8Array, s: string) => { const t = new TextEncoder().encode(s); const seg = [0xff, 0xfe, 0, t.length + 2, ...t]; return new Uint8Array([0xff, 0xd8, ...seg, ...b.slice(2)]); };
const FULL_B = withComment(FULL_A, "b"), BLUR_B = withComment(BLUR_A, "b");

// ---- ローカルの Worker ----
let proc: ChildProcess | null = null;
let base = "";
let persist = "";
let log = "";

async function freePort(): Promise<number> {
  return await new Promise((res, rej) => { const s = createServer(); s.once("error", rej); s.listen(0, "127.0.0.1", () => { const p = (s.address() as any).port; s.close(() => res(p)); }); });
}

async function startWorker() {
  persist = mkdtempSync(join(tmpdir(), "lattag-e2e-"));
  const env = { ...process.env, WRANGLER_SEND_METRICS: "false", NO_COLOR: "1" };
  // migrations を 全部(ローカルの D1 だけ。--local を 必ず つける)
  const m = await promisify(execFile)(WRANGLER, ["d1", "migrations", "apply", "lattag-dev", "--local", "--env", "dev", "--persist-to", persist], { cwd: ROOT, env, maxBuffer: 4 << 20 });
  assert.match(m.stdout, /Executing on local database/, "migrations が ローカルに 当たって いない");
  assert.doesNotMatch(m.stdout + m.stderr, /--remote\b.*Executing|Executing on remote/i);
  const port = await freePort(), inspector = await freePort();
  base = `http://127.0.0.1:${port}`;
  proc = spawn(WRANGLER, ["dev", "--env", "dev", "--local", "--ip", "127.0.0.1", "--port", String(port), "--inspector-port", String(inspector),
    "--persist-to", persist, "--test-scheduled", "--show-interactive-dev-session=false",
    "--var", `ADMIN_TOKEN:${ADMIN}`, "--var", "MEDIA_SIGNING_SECRET:e2e_local_secret", "--var", `API_ORIGIN:${base}`, "--var", `INVITE_ORIGIN:${base}`],
    { cwd: ROOT, env, stdio: ["ignore", "pipe", "pipe"] });
  proc.stdout!.on("data", (d) => { log += String(d); });
  proc.stderr!.on("data", (d) => { log += String(d); });
  for (let i = 0; i < 120; i++) {
    try { const r = await fetch(`${base}/health`); if (r.ok) break; } catch { /* まだ */ }
    if (proc.exitCode !== null) throw new Error("wrangler dev が 止まった\n" + log.slice(-2000));
    await new Promise((r) => setTimeout(r, 250));
  }
  // つながって いる 先が ローカルだけ である こと(remote の 束縛が 1つでも あれば 止める)
  assert.match(log, /env\.DB \(lattag-dev\)\s+D1 Database\s+local/);
  assert.match(log, /env\.MEDIA \(lattag-media-dev\)\s+R2 Bucket\s+local/);
  assert.doesNotMatch(log, /\s(remote)\s*$/m, "remote の 束縛が ある");
}
function stopWorker() {
  if (proc && proc.exitCode === null) proc.kill("SIGTERM");
  proc = null;
  if (persist) rmSync(persist, { recursive: true, force: true });
}

// ---- 呼び出し(アプリと 同じ ヘッダー)----
async function api(uid: string | null, method: string, path: string, o: { now: Date; json?: unknown; raw?: Uint8Array; type?: string }) {
  const headers: Record<string, string> = { "x-debug-now": o.now.toISOString() };
  if (uid) { headers["x-admin-token"] = ADMIN; headers["x-dev-uid"] = uid; }
  let body: BodyInit | undefined;
  if (o.json !== undefined) { headers["content-type"] = "application/json"; body = JSON.stringify(o.json); }
  if (o.raw) { headers["content-type"] = o.type ?? "image/jpeg"; body = o.raw as unknown as BodyInit; }
  return await fetch(base + path, { method, headers, body });
}
async function json(uid: string, method: string, path: string, o: { now: Date; json?: unknown }, status = 200): Promise<any> {
  const r = await api(uid, method, path, o);
  const text = await r.text();
  assert.equal(r.status, status, `${method} ${path} → ${r.status} ${text.slice(0, 200)}`);
  return text ? JSON.parse(text) : null;
}
/** 署名つき URL の 画像(ログイン なし ・ 時刻は その時点)。ローカルの Worker 以外は 取りに 行かない */
async function media(url: string, now: Date): Promise<{ status: number; bytes: Uint8Array }> {
  assert.ok(url.startsWith(base + "/m/"), `ローカル 以外の URL: ${url.slice(0, 40)}`);
  const r = await fetch(url, { headers: { "x-debug-now": now.toISOString() } });
  return { status: r.status, bytes: new Uint8Array(await r.arrayBuffer()) };
}
/** R2(ローカル)の 中身を 直接 見る(wrangler dev の ローカル エクスプローラー) */
async function r2Keys(prefix: string): Promise<string[]> {
  const r = await fetch(`${base}/cdn-cgi/local/explorer/api/r2/buckets/lattag-media-dev/objects?prefix=${encodeURIComponent(prefix)}`);
  assert.equal(r.status, 200);
  const j: any = await r.json();
  const list = j.result?.objects ?? j.result ?? [];
  return list.map((o: any) => o.key as string).filter((k: string) => k.startsWith(prefix));
}
async function r2Get(key: string): Promise<Uint8Array | null> {
  const r = await fetch(`${base}/cdn-cgi/local/explorer/api/r2/buckets/lattag-media-dev/objects/${encodeURIComponent(key)}`);
  return r.status === 200 ? new Uint8Array(await r.arrayBuffer()) : null;
}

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

// ---- 書き出し(決まった 値に ならす)----
const FIXED_DAY = "2026-12-01";
const uuidMap = new Map<string, string>();
const placeholder = (u: string) => { if (!uuidMap.has(u)) uuidMap.set(u, `00000000-0000-4000-8000-${String(uuidMap.size + 1).padStart(12, "0")}`); return uuidMap.get(u)!; };
const UUID_RE = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/g;
const b64u = (s: string) => Buffer.from(s, "utf8").toString("base64url");
function normalizer(storyDay: string) {
  const shift = Date.parse(`${FIXED_DAY}T00:00:00Z`) - Date.parse(`${storyDay}T00:00:00Z`);
  const isoShift = (s: string) => new Date(Date.parse(s) + shift).toISOString();
  return (value: unknown): unknown => {
    let s = JSON.stringify(value, null, 2);
    s = s.replace(new RegExp(`${base.replace(/[.:/]/g, "\\$&")}/m/([A-Za-z0-9_-]+)\\?e=(\\d+)&s=[A-Za-z0-9_-]+`, "g"), (_m, k: string, e: string) => {
      const key = Buffer.from(k, "base64url").toString("utf8").replace(UUID_RE, placeholder);
      return `https://api.lattag.test/m/${b64u(key)}?e=${Number(e) + shift / 1000}&s=signature`;
    });
    s = s.split(base).join("https://api.lattag.test");
    s = s.replace(/\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z/g, isoShift);
    s = s.replace(/"(\d{4}-\d{2}-\d{2})"/g, (_m, d: string) => `"${new Date(Date.parse(`${d}T00:00:00Z`) + shift).toISOString().slice(0, 10)}"`);
    s = s.replace(UUID_RE, placeholder);
    return JSON.parse(s);
  };
}
let normalize: (v: unknown) => unknown = (v) => v;
const written: string[] = [];
function fixture(name: string, value: unknown) {
  mkdirSync(FIXTURES, { recursive: true });
  writeFileSync(join(FIXTURES, `e2e_${name}.json`), JSON.stringify(normalize(value), null, 2) + "\n");
  written.push(name);
}

const eq = (a: Uint8Array, b: Uint8Array) => a.length === b.length && a.every((x, i) => x === b[i]);

test("友だちの 写真が 共有されて 見られる まで(ローカルの 本物の Worker)", { timeout: 180_000 }, async (t) => {
  await startWorker();
  t.after(stopWorker);

  // 物語の「きのう」= 今日の 10日前(日本時間)。cron は 本物の 時計で 動く ので、写真の 7日は もう すぎて いる
  const today0 = dayOf(new Date(), TZ);
  const D = addDays(today0, -10), D1 = addDays(D, 1);
  const T = (day: string, hhmm: string) => at(day, hhmm, TZ);
  normalize = normalizer(D);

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
    const r = await fetch(`${base}/__scheduled?cron=${encodeURIComponent("5 * * * *")}`);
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
