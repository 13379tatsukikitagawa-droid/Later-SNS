import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, signup, befriend, J, jst } from "./harness.ts";
import { apnsPayload, type PushNote } from "../src/apns.ts";
import { setPushSink, dmPushText, DM_PUSH_MAX } from "../src/push.ts";
import { hasExif } from "../src/exif.ts";
import { runCron } from "../src/cron.ts";
import { DM_IMAGE_MAX_BYTES } from "../src/routes/dm.ts";

// 段階82:DM の 通知(相手の 名前 ・ 本文 ・ 相手ごと ・ 拡張を 通す)と 写真(2人 だけ ・ Exif なし ・ 7日 ・ やめる / ブロック / 退会で 消える)

const D1 = "2026-12-10";
const msg = (n: number, body = "おわこん") => ({ client_msg_id: `msg-${n}-aaaaaaaa`, body });

/** SOF つきの 小さな JPEG(32 × 16)。exif = APP1 "Exif" を 入れる */
function jpeg(exif = false): Uint8Array {
  const app1 = exif ? [0xff, 0xe1, 0x00, 0x0a, 0x45, 0x78, 0x69, 0x66, 0x00, 0x00, 0x00, 0x00] : [];
  const sof = [0xff, 0xc0, 0x00, 0x11, 0x08, 0x00, 0x10, 0x00, 0x20, 0x03, 0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01];
  return new Uint8Array([0xff, 0xd8, ...app1, ...sof, 0xff, 0xda, 0x00, 0x02, 0x00, 0xff, 0xd9]);
}

function capture() {
  const got: { to: string; kind: string; from?: string; note?: PushNote }[] = [];
  setPushSink((to, kind, _n, from, note) => got.push({ to, kind, from, note }));
  return got;
}

async function sendImage(h: any, from: string, to: string, id: string, body: Uint8Array = jpeg(true), now?: Date) {
  return call(h, "POST", `/v1/dm/${to}/image`, { uid: from, raw: body, now, headers: { "x-client-msg-id": id } });
}

test("段階82:DM の 通知は 題 = 相手の 名前 ・ 本文 = メッセージ ・ 相手ごとに まとめ ・ 拡張を 通す(mutable-content)", async () => {
  const h = makeEnv(); await signup(h, "a", "a_user", "あおい"); await signup(h, "b");
  befriend(h, "a", "b");
  h.db.prepare("UPDATE users SET avatar_key = 'avatars/a/1.jpg' WHERE uid = 'a'").run();
  const got = capture();
  assert.equal((await call(h, "POST", "/v1/dm/b", { uid: "a", json: msg(1) })).status, 201);
  const n = got.at(-1)!;
  assert.equal(n.to, "b"); assert.equal(n.kind, "dm"); assert.equal(n.from, "a");
  assert.equal(n.note?.title, "あおい");
  assert.equal(n.note?.body, "おわこん");
  assert.equal(n.note?.threadId, "dm.a");
  assert.equal(n.note?.mutable, true);
  assert.equal(n.note?.data?.senderName, "あおい");
  assert.ok(n.note?.data?.senderAvatar?.startsWith("https://api.test/m/"), "顔は 署名つき URL");
  const p: any = apnsPayload(n.note!);
  assert.equal(p.aps["mutable-content"], 1);
  assert.equal(p.aps["thread-id"], "dm.a");
  assert.equal(p.aps.alert.title, "あおい"); assert.equal(p.aps.alert.body, "おわこん");
  assert.equal(p.aps["content-available"], undefined);
  assert.equal(p.kind, "dm"); assert.equal(p.fromUid, "a"); assert.equal(p.senderName, "あおい");
  // 顔が 無い 人は senderAvatar を 入れない
  await call(h, "POST", "/v1/dm/a", { uid: "b", json: msg(2, "やあ") });
  assert.equal(got.at(-1)!.note?.data?.senderAvatar, undefined);
});

test("段階82:長い 本文は 200字で 切る ・ 写真 だけは「写真」・ 段階91 から 申請も 人の 通知の 形(題 = 名前 ・ mutable ・ 相手ごと)", async () => {
  assert.equal(dmPushText("ゆい", "あ".repeat(DM_PUSH_MAX)).body.length, DM_PUSH_MAX);
  const long = dmPushText("ゆい", "😀".repeat(500)).body;
  assert.equal(Array.from(long).length, DM_PUSH_MAX);
  assert.ok(long.endsWith("…"));
  assert.deepEqual(dmPushText("ゆい", null), { title: "ゆい", body: "写真" });
  const h = makeEnv(); await signup(h, "a"); await signup(h, "b");
  const got = capture();
  await call(h, "POST", "/v1/friend-requests", { uid: "a", json: { to_uid: "b" } });
  const r = got.at(-1)!;
  assert.equal(r.note?.title, "a"); assert.equal(r.note?.body, "友だちリクエストが届きました"); assert.equal(r.note?.mutable, true);
  assert.equal((apnsPayload(r.note!) as any).aps["mutable-content"], 1);
  assert.equal((apnsPayload(r.note!) as any).aps["thread-id"], "p.a");
});

test("段階82:設定で DM の 通知を 切った 人には 送らない ・ ブロック関係は 送れない", async () => {
  const h = makeEnv(); for (const u of ["a", "b"]) await signup(h, u);
  befriend(h, "a", "b");
  const got = capture();
  await call(h, "PUT", "/v1/prefs", { uid: "b", json: { dm: false } });
  assert.equal((await call(h, "POST", "/v1/dm/b", { uid: "a", json: msg(1) })).status, 201);
  assert.equal((await sendImage(h, "a", "b", "img-0001-aaaa")).status, 201);
  assert.equal(got.filter((g) => g.kind === "dm").length, 0);
  await call(h, "POST", "/v1/blocks", { uid: "b", json: { uid: "a" } });
  assert.equal((await sendImage(h, "a", "b", "img-0002-aaaa")).status, 404);
});

test("段階82:写真は 友だち だけ ・ JPEG だけ ・ 3MB まで ・ Exif を 取って 置く ・ 同じ 印は 1枚 ・ 読めるのは 2人 だけ", async () => {
  const h = makeEnv(); for (const u of ["a", "b", "c"]) await signup(h, u);
  befriend(h, "a", "b");
  const got = capture();
  assert.equal((await sendImage(h, "a", "c", "img-0001-aaaa")).status, 404);                                   // 友だちで ない
  assert.equal((await sendImage(h, "a", "b", "short")).status, 400);                                            // 印が 短い
  assert.equal((await call(h, "POST", "/v1/dm/b/image", { uid: "a", raw: jpeg(), type: "image/png", headers: { "x-client-msg-id": "img-0002-aaaa" } })).status, 400);
  assert.equal((await sendImage(h, "a", "b", "img-0003-aaaa", new Uint8Array([1, 2, 3, 4, 5]))).status, 400);   // JPEG で ない
  assert.equal((await sendImage(h, "a", "b", "img-0004-aaaa", new Uint8Array(DM_IMAGE_MAX_BYTES + 1).fill(0xff))).status, 413);
  assert.equal([...h.store.keys()].filter((k) => k.startsWith("dm/")).length, 0);

  const r = await sendImage(h, "a", "b", "img-0005-aaaa");
  assert.equal(r.status, 201);
  const j = await J(r);
  assert.equal(j.image.w, 32); assert.equal(j.image.h, 16);
  const keys = [...h.store.keys()].filter((k) => k.startsWith("dm/a/"));
  assert.equal(keys.length, 1);
  assert.equal(hasExif(h.store.get(keys[0])!), false, "Exif は 取って 置く");
  assert.equal(got.at(-1)?.note?.body, "写真");

  const dup = await sendImage(h, "a", "b", "img-0005-aaaa");                                                  // 送り直し
  assert.equal((await J(dup)).id, j.id);
  assert.equal([...h.store.keys()].filter((k) => k.startsWith("dm/")).length, 1);

  for (const who of ["a", "b"]) {
    const other = who === "a" ? "b" : "a";
    const m = (await J(await call(h, "GET", `/v1/dm/${other}`, { uid: who }))).messages;
    assert.equal(m.length, 1);
    assert.equal(m[0].body, "");
    assert.ok(m[0].image.url.startsWith("https://api.test/m/"));
    assert.deepEqual([m[0].image.w, m[0].image.h], [32, 16]);
    const media = await call(h, "GET", new URL(m[0].image.url).pathname + new URL(m[0].image.url).search);
    assert.equal(media.status, 200, "署名つき URL で 見られる");
  }
  assert.equal((await call(h, "GET", "/v1/dm/a", { uid: "c" })).status, 404);                                // 3人目は 読めない
  const list = (await J(await call(h, "GET", "/v1/dm", { uid: "b" }))).conversations;
  assert.equal(list[0].uid, "a"); assert.equal(list[0].image, true); assert.equal(list[0].from, "them");
  assert.equal((await J(await call(h, "GET", "/v1/dm", { uid: "a" }))).conversations[0].from, "me");
});

test("段階82:写真は 7日で cron が R2 からも 消す ・ 送った 人が 消す ・ やめる / ブロック / 退会でも 消える", async () => {
  const h = makeEnv(); for (const u of ["a", "b", "c", "d"]) await signup(h, u);
  befriend(h, "a", "b"); befriend(h, "a", "c"); befriend(h, "a", "d");
  const dmKeys = () => [...h.store.keys()].filter((k) => k.startsWith("dm/"));
  const t0 = jst(D1, "10:00");
  await sendImage(h, "a", "b", "img-0001-aaaa", jpeg(), t0);
  assert.equal(dmKeys().length, 1);
  const out = await runCron(h.env, new Date(t0.getTime() + 7 * 86_400_000 + 60_000));
  assert.equal(out.messageImages, 1);
  assert.equal(dmKeys().length, 0);

  const id = (await J(await sendImage(h, "a", "b", "img-0002-aaaa"))).id;
  assert.equal((await call(h, "DELETE", `/v1/dm/messages/${id}`, { uid: "b" })).status, 404);
  assert.equal(dmKeys().length, 1);                                                                              // 相手は 消せない
  assert.equal((await call(h, "DELETE", `/v1/dm/messages/${id}`, { uid: "a" })).status, 204);
  assert.equal(dmKeys().length, 0);

  await sendImage(h, "a", "b", "img-0003-aaaa");
  await call(h, "DELETE", "/v1/friends/a", { uid: "b" });                                                       // 友だちを やめる
  assert.equal(dmKeys().length, 0);

  await sendImage(h, "c", "a", "img-0004-aaaa");
  await call(h, "POST", "/v1/blocks", { uid: "a", json: { uid: "c" } });                                        // ブロック
  assert.equal(dmKeys().length, 0);

  await sendImage(h, "d", "a", "img-0005-aaaa");                                                                 // 受けた 写真
  await sendImage(h, "a", "d", "img-0006-aaaa");                                                                 // 送った 写真
  assert.equal(dmKeys().length, 2);
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "a" })).status, 204);                                  // 退会
  assert.equal(dmKeys().length, 0);
});
