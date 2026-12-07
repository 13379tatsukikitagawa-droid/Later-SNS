// 動画も 友だちに 動画で 届ける(サーバー):kind ・ durationMs ・ PUT /v1/shots/:id/video ・ videoUrl ・ Range ・ 消す
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { makeEnv, call, J, signup, befriend, JPEG, jst, type H } from "./harness.ts";
import { hasMp4Location, isMp4 } from "../src/mp4.ts";
import { parseRange } from "../src/app.ts";
import { runCron } from "../src/cron.ts";

const here = (p: string) => fileURLToPath(new URL(p, import.meta.url) as any);
const MP4 = new Uint8Array(readFileSync(here("./fixtures/e2e_video.mp4")));
const MP4_LOC = new Uint8Array(readFileSync(here("./fixtures/e2e_video_location.mp4")));

const box = (type: string | number[], payload: Uint8Array | number[] = []) => {
  const p = payload instanceof Uint8Array ? payload : new Uint8Array(payload);
  const t = typeof type === "string" ? [...new TextEncoder().encode(type)] : type;
  const n = 8 + p.length;
  return new Uint8Array([(n >>> 24) & 255, (n >>> 16) & 255, (n >>> 8) & 255, n & 255, ...t, ...p]);
};
const cat = (...a: Uint8Array[]) => { const out = new Uint8Array(a.reduce((s, x) => s + x.length, 0)); let o = 0; for (const x of a) { out.set(x, o); o += x.length; } return out; };
const FTYP = box("ftyp", [...new TextEncoder().encode("isom"), 0, 0, 2, 0]);

async function videoShot(h: H, uid: string, now: Date, durationMs = 7_000) {
  const r = await call(h, "POST", "/v1/shots", { uid, now, json: { client_shot_id: `${uid}-v-${now.getTime()}`, tags: ["夜"], place_label: "目黒区", kind: "video", durationMs } });
  assert.equal(r.status, 201);
  const id = (await J(r)).shot_id as string;
  assert.equal((await call(h, "PUT", `/v1/shots/${id}/full`, { uid, now, raw: JPEG })).status, 200);
  assert.equal((await call(h, "PUT", `/v1/shots/${id}/blur`, { uid, now, raw: JPEG })).status, 200);
  return id;
}
const putVideo = (h: H, uid: string, id: string, now: Date, raw = MP4, type = "video/mp4") => call(h, "PUT", `/v1/shots/${id}/video`, { uid, now, raw, type });
const mediaPath = (u: string) => u.replace("https://api.test", "");

test("mp4 の 見分け:ftyp ・ 位置(loci ・ ©xyz ・ ISO6709)は mdat の 外だけ 見る", () => {
  assert.ok(isMp4(MP4) && isMp4(MP4_LOC));
  assert.ok(!isMp4(JPEG));
  assert.equal(hasMp4Location(MP4), false, "AVFoundation で 書いた 本物の mp4(64bit の mdat)は 位置 なし");
  assert.equal(hasMp4Location(MP4_LOC), true, "loci 入りは 断る");
  const xyz = cat(FTYP, box("moov", box("udta", box([0xa9, 0x78, 0x79, 0x7a], new TextEncoder().encode("+35.6+139.7/")))));
  assert.equal(hasMp4Location(xyz), true);
  const mdta = cat(FTYP, box("moov", box("meta", box("keys", new TextEncoder().encode("mdtacom.apple.quicktime.location.ISO6709")))));
  assert.equal(hasMp4Location(mdta), true);
  // 画像データ(mdat)の 中に たまたま 同じ 並びが あっても 断らない
  assert.equal(hasMp4Location(cat(FTYP, box("mdat", new TextEncoder().encode("..loci..©xyz")), box("moov", box("mvhd", [0, 0, 0, 0])))), false);
  // こわれた 箱(大きさが ファイルを こえる)・ 半端な バイトは 見きれない ので 断る
  assert.equal(hasMp4Location(cat(FTYP, new Uint8Array([0, 0, 0xff, 0xff, 0x6d, 0x6f, 0x6f, 0x76]))), true);
  assert.equal(hasMp4Location(cat(FTYP, new Uint8Array([0, 0, 0]))), true);
});

test("Range の 読み方", () => {
  assert.deepEqual(parseRange("bytes=0-1023", 5000), { offset: 0, length: 1024 });
  assert.deepEqual(parseRange("bytes=4000-", 5000), { offset: 4000, length: 1000 });
  assert.deepEqual(parseRange("bytes=-100", 5000), { offset: 4900, length: 100 });
  assert.deepEqual(parseRange("bytes=0-99999", 5000), { offset: 0, length: 5000 });
  assert.deepEqual(parseRange("bytes=0-1", 5000), { offset: 0, length: 2 });              // AVPlayer の さいしょの 問い合わせ
  assert.equal(parseRange("bytes=5000-", 5000), "unsatisfiable");
  assert.equal(parseRange(undefined, 5000), null);
  assert.equal(parseRange("bytes=0-1,5-9", 5000), null, "2つ以上は ぜんぶ 返す");
  assert.equal(parseRange("items=0-1", 5000), null);
});

test("create の kind ・ durationMs:送らない 古い アプリは 写真 ・ 写真に durationMs は 入らない", async () => {
  const h = makeEnv(); await signup(h, "A");
  const now = jst("2026-12-04", "20:00");
  const old = await J(await call(h, "POST", "/v1/shots", { uid: "A", now, json: { client_shot_id: "ls-old-1", tags: [] } }));
  const pic = await J(await call(h, "POST", "/v1/shots", { uid: "A", now, json: { client_shot_id: "ls-pic-1", tags: [], kind: "photo", durationMs: 5000 } }));
  const vid = await J(await call(h, "POST", "/v1/shots", { uid: "A", now, json: { client_shot_id: "ls-vid-1", tags: [], kind: "video", durationMs: 7_250 } }));
  const rows = h.db.prepare("SELECT id, kind, duration_ms FROM shots ORDER BY client_shot_id").all() as any[];
  const by = Object.fromEntries(rows.map((r) => [r.id, r]));
  assert.deepEqual([by[old.shot_id].kind, by[old.shot_id].duration_ms], ["photo", null]);
  assert.deepEqual([by[pic.shot_id].kind, by[pic.shot_id].duration_ms], ["photo", null]);
  assert.deepEqual([by[vid.shot_id].kind, by[vid.shot_id].duration_ms], ["video", 7250]);
  assert.equal((await call(h, "POST", "/v1/shots", { uid: "A", now, json: { client_shot_id: "ls-bad-1", kind: "gif" } })).status, 400);
  assert.equal((await call(h, "POST", "/v1/shots", { uid: "A", now, json: { client_shot_id: "ls-bad-2", kind: "video", durationMs: -1 } })).status, 400);
  // mine:sealed の 間は 持ち主にも 動画の URL を 出さない
  const mine = (await J(await call(h, "GET", "/v1/shots/mine", { uid: "A", now }))).shots;
  const v = mine.find((s: any) => s.id === vid.shot_id), p = mine.find((s: any) => s.id === old.shot_id);
  assert.deepEqual([v.kind, v.durationMs, v.videoUrl], ["video", 7250, null]);
  assert.deepEqual([p.kind, p.durationMs, p.videoUrl], ["photo", null, null]);
});

test("PUT video:本人 ・ kind=video ・ video/mp4 ・ 6MB ・ ftyp ・ 位置なし ・ 2重は 上書き しない", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  const now = jst("2026-12-04", "20:00");
  const id = await videoShot(h, "A", now);
  const photo = await J(await call(h, "POST", "/v1/shots", { uid: "A", now, json: { client_shot_id: "ls-photo-1", tags: [] } }));
  assert.equal((await putVideo(h, "B", id, now)).status, 404, "ほかの 人の 1枚");
  assert.equal((await putVideo(h, "A", photo.shot_id, now)).status, 404, "写真の 1枚には 置けない");
  assert.equal((await putVideo(h, "A", "nope", now)).status, 404);
  assert.equal((await putVideo(h, "A", id, now, MP4, "image/jpeg")).status, 400);
  const notMp4 = await putVideo(h, "A", id, now, JPEG);
  assert.equal(notMp4.status, 400); assert.equal((await J(notMp4)).error, "bad_type");
  const loc = await putVideo(h, "A", id, now, MP4_LOC);
  assert.equal(loc.status, 400); assert.equal((await J(loc)).error, "location_not_allowed");
  const big = cat(MP4, new Uint8Array(6_000_001 - MP4.length));
  assert.equal((await putVideo(h, "A", id, now, big)).status, 413);
  assert.deepEqual([...h.store.keys()].filter((k) => k.endsWith(".mp4")), [], "断った 物は 置かない");

  assert.equal((await putVideo(h, "A", id, now)).status, 200);
  const key = `shots/A/${id}/video.mp4`;
  assert.deepEqual(h.store.get(key), MP4);
  // 2重:別の バイトでも 上書き しない(1つ)
  const other = cat(FTYP, box("mdat", [1, 2, 3]));
  const again = await putVideo(h, "A", id, now, other);
  assert.equal(again.status, 200);
  assert.deepEqual(h.store.get(key), MP4);
  assert.equal([...h.store.keys()].filter((k) => k.endsWith(".mp4")).length, 1);
});

test("videoUrl の 見える 決まり(写真と 同じ)・ 配信は video/mp4 ・ Range で 206", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B"); await signup(h, "C");
  befriend(h, "A", "B");
  const id = await videoShot(h, "A", jst("2026-12-04", "20:00"), 7_000);
  assert.equal((await putVideo(h, "A", id, jst("2026-12-04", "20:00"))).status, 200);

  // 8:30 は 何も ない
  assert.deepEqual(await J(await call(h, "GET", "/v1/feed", { uid: "B", now: jst("2026-12-05", "08:30") })), { lights_off: true });
  // 9:00 すぎ ・ まだ ひらいて いない:B には ぼかし だけ(kind は 出す ・ videoUrl は null)
  let f = await J(await call(h, "GET", "/v1/feed", { uid: "B", now: jst("2026-12-05", "09:10") }));
  assert.equal(f.pending.length, 1);
  assert.deepEqual([f.pending[0].kind, f.pending[0].durationMs, f.pending[0].videoUrl], ["video", 7000, null]);
  assert.ok(!JSON.stringify(f).includes(Buffer.from(`shots/A/${id}/video.mp4`).toString("base64url")));
  // A が 今日 撮って ひらく → 持ち主の open / mine に videoUrl
  const t2 = jst("2026-12-05", "10:00");
  await call(h, "POST", "/v1/shots", { uid: "A", now: t2, json: { client_shot_id: "ls-a-today-2", tags: [] } });
  const open = await J(await call(h, "POST", "/v1/shots/open", { uid: "A", now: t2, json: {} }));
  assert.equal(open.opened.id, id);
  assert.equal(open.opened.kind, "video");
  assert.equal(open.opened.durationMs, 7000);
  assert.ok(typeof open.opened.videoUrl === "string" && typeof open.opened.url === "string");
  const mine = (await J(await call(h, "GET", "/v1/shots/mine?day=2026-12-04", { uid: "A", now: t2 }))).shots;
  assert.ok(typeof mine[0].videoUrl === "string");
  // ひらいた だけ:B には まだ 動画の URL なし
  f = await J(await call(h, "GET", "/v1/feed", { uid: "B", now: jst("2026-12-05", "10:05") }));
  assert.deepEqual(f.posted, []); assert.equal(f.pending[0].videoUrl, null);
  // のせる → B に videoUrl ・ C(友だち前)には 何も ない
  assert.equal((await call(h, "POST", `/v1/shots/${id}/post`, { uid: "A", now: jst("2026-12-05", "10:10"), json: {} })).status, 200);
  const t3 = jst("2026-12-05", "10:15");
  f = await J(await call(h, "GET", "/v1/feed", { uid: "B", now: t3 }));
  const p = f.posted[0];
  assert.deepEqual([p.id, p.kind, p.durationMs], [id, "video", 7000]);
  assert.ok(typeof p.videoUrl === "string" && typeof p.url === "string");
  const fc = await J(await call(h, "GET", "/v1/feed", { uid: "C", now: t3 }));
  assert.deepEqual([fc.posted, fc.pending], [[], []]);

  // 配信:ぜんぶ(200)・ Range(206)・ 範囲の 外(416)・ 写真は image/jpeg
  const full = await call(h, "GET", mediaPath(p.videoUrl), { now: t3 });
  assert.equal(full.status, 200);
  assert.equal(full.headers.get("content-type"), "video/mp4");
  assert.equal(full.headers.get("accept-ranges"), "bytes");
  assert.equal(full.headers.get("content-length"), String(MP4.length));
  assert.deepEqual(new Uint8Array(await full.arrayBuffer()), MP4);
  const part = await call(h, "GET", mediaPath(p.videoUrl), { now: t3, headers: { range: "bytes=0-1023" } });
  assert.equal(part.status, 206);
  assert.equal(part.headers.get("content-range"), `bytes 0-1023/${MP4.length}`);
  assert.equal(part.headers.get("content-length"), "1024");
  assert.deepEqual(new Uint8Array(await part.arrayBuffer()), MP4.slice(0, 1024));
  const tail = await call(h, "GET", mediaPath(p.videoUrl), { now: t3, headers: { range: "bytes=-10" } });
  assert.equal(tail.status, 206);
  assert.deepEqual(new Uint8Array(await tail.arrayBuffer()), MP4.slice(MP4.length - 10));
  const out = await call(h, "GET", mediaPath(p.videoUrl), { now: t3, headers: { range: `bytes=${MP4.length}-` } });
  assert.equal(out.status, 416);
  assert.equal(out.headers.get("content-range"), `bytes */${MP4.length}`);
  const img = await call(h, "GET", mediaPath(p.url), { now: t3 });
  assert.equal(img.headers.get("content-type"), "image/jpeg");
  assert.equal((await call(h, "GET", mediaPath(p.videoUrl), { now: new Date(t3.getTime() + 11 * 60_000) })).status, 403, "署名は 10分");
});

test("消す ・ 自分だけ ・ 7日の cron ・ 運営の 取り下げ で mp4 も", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  befriend(h, "A", "B");
  const day = "2026-12-04", now = jst(day, "20:00");
  const a = await videoShot(h, "A", now), b = await videoShot(h, "A", jst(day, "20:10")), c = await videoShot(h, "A", jst(day, "20:20"));
  for (const id of [a, b, c]) assert.equal((await putVideo(h, "A", id, now)).status, 200);
  const has = (id: string) => h.store.has(`shots/A/${id}/video.mp4`);

  // 消す:mp4 も
  assert.equal((await call(h, "DELETE", `/v1/shots/${a}`, { uid: "A", now })).status, 204);
  assert.equal(has(a), false);
  assert.equal((h.db.prepare("SELECT video_key FROM shots WHERE id = ?").get(a) as any).video_key, null);

  // 自分だけ:友だちには 見えなく なる(ぼかしは 消える)・ 持ち主は 自分の 動画を 見られる まま
  const t = jst("2026-12-05", "10:00");
  h.db.prepare("UPDATE shots SET state = 'opened', opened_at = ? WHERE id = ?").run(t.toISOString(), b);
  assert.equal((await call(h, "POST", `/v1/shots/${b}/post`, { uid: "A", now: t, json: {} })).status, 200);
  assert.equal((await call(h, "POST", `/v1/shots/${b}/private`, { uid: "A", now: t, json: {} })).status, 200);
  const fb = await J(await call(h, "GET", "/v1/feed", { uid: "B", now: t }));
  assert.ok(!JSON.stringify(fb).includes(b));
  const mine = (await J(await call(h, "GET", `/v1/shots/mine?day=${day}`, { uid: "A", now: t }))).shots;
  assert.ok(typeof mine.find((s: any) => s.id === b).videoUrl === "string");

  // 運営の 取り下げ:mp4 も
  assert.equal((await call(h, "POST", `/admin/shots/${c}/takedown`, { headers: { "x-admin-token": "adm" } })).status, 200);
  assert.equal(has(c), false);

  // 7日 すぎ → cron で のこりの mp4 も 消える
  const out = await runCron(h.env, new Date(now.getTime() + 8 * 86_400_000));
  assert.ok(out.expired >= 1);
  assert.deepEqual([...h.store.keys()].filter((k) => k.endsWith(".mp4")), []);
  assert.deepEqual((h.db.prepare("SELECT video_key FROM shots WHERE video_key IS NOT NULL").all() as any[]), []);
});

test("ひらかなかった 動画(sealed)も 24:00 で mp4 ごと 消える", async () => {
  const h = makeEnv(); await signup(h, "A");
  const id = await videoShot(h, "A", jst("2026-12-04", "20:00"));
  await putVideo(h, "A", id, jst("2026-12-04", "20:00"));
  const out = await runCron(h.env, jst("2026-12-06", "00:05"));
  assert.equal(out.sealedExpired, 1);
  assert.equal(h.store.has(`shots/A/${id}/video.mp4`), false);
});
