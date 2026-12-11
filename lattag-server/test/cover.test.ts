import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, befriend } from "./harness.ts";
import { runCron } from "../src/cron.ts";

const patch = (h: any, uid: string, json: any) => call(h, "PATCH", "/v1/me", { uid, json });
function shot(h: any, id: string, owner: string, o: { state?: string; key?: string | null; client?: string; expires?: string } = {}) {
  h.db.prepare("INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, full_key, tags_json, state) VALUES (?,?,?,?,?,?,?,?,?,?,?)")
    .run(id, owner, o.client ?? `client-${id}`, "2026-12-01T03:00:00.000Z", "2026-12-01", "2026-12-02T00:00:00.000Z", "2026-12-02T15:00:00.000Z", o.expires ?? "2026-12-08T03:00:00.000Z", o.key === undefined ? `full/${id}.jpg` : o.key, "[]", o.state ?? "posted");
}

test("カバー:自分が のせた 写真だけ 受けつける(ほかの 人・ない・のせて いない・自分だけ・ひらいただけ・消した 写真は カバーに しない・200 + coverRejected)", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  shot(h, "sa", "A"); shot(h, "sb", "B"); shot(h, "ss", "A", { state: "sealed" }); shot(h, "sd", "A", { state: "deleted" }); shot(h, "sn", "A", { key: null });
  shot(h, "sp", "A", { state: "private" }); shot(h, "so", "A", { state: "opened" });          // F-E-01:自分だけ・ひらいただけは カバーに できない
  for (const bad of ["sb", "nope", "ss", "sd", "sn", "sp", "so", "client-sp"]) {
    const r = await patch(h, "A", { coverPhotoId: bad });
    assert.equal(r.status, 200, bad); assert.deepEqual(await J(r), { ok: true, coverRejected: true }, bad);
    assert.equal(h.db.prepare("SELECT cover_shot_id FROM users WHERE uid = 'A'").get()!.cover_shot_id, null, bad);   // 今の カバーは そのまま
  }
  assert.deepEqual(await J(await patch(h, "A", { coverPhotoId: "sa" })), { ok: true });
  assert.deepEqual(await J(await patch(h, "A", { coverPhotoId: "sp" })), { ok: true, coverRejected: true });
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).coverPhotoId, "sa");                   // だめな 写真を 送っても 前の カバーは 消えない
  const me = await J(await call(h, "GET", "/v1/me", { uid: "A" }));
  assert.equal(me.coverPhotoId, "sa"); assert.match(me.coverUrl, /^https:\/\/api\.test\//);
  assert.equal((await patch(h, "A", { coverPhotoId: "client-sa" })).status, 200);            // アプリの 写真の ID(client_shot_id)でも
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).coverPhotoId, "sa");
  assert.equal((await patch(h, "A", { coverPhotoId: null })).status, 200);                    // はずす
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).coverUrl, null);
});

test("PATCH /v1/me:カバーが だめでも 絵文字・名前・タグは 保存する(1回の 送信で)", async () => {
  const h = makeEnv(); await signup(h, "A");
  shot(h, "sp", "A", { state: "private" });
  const r = await patch(h, "A", { nameEmoji: "🍋", display_name: "あかり", tags: [{ t: "旅" }], coverPhotoId: "sp" });
  assert.equal(r.status, 200); assert.deepEqual(await J(r), { ok: true, coverRejected: true });
  const me = await J(await call(h, "GET", "/v1/me", { uid: "A" }));
  assert.equal(me.nameEmoji, "🍋"); assert.equal(me.name, "あかり"); assert.deepEqual(me.tags, [{ t: "旅" }]);
  assert.equal(me.coverPhotoId, null); assert.equal(me.coverUrl, null);
});

test("名前の 絵文字:決まった 6つ と 空だけ", async () => {
  const h = makeEnv(); await signup(h, "A");
  for (const e of ["🌙", "🫧", "🍋", "📷", "🎧", "🌷", ""]) assert.equal((await patch(h, "A", { nameEmoji: e })).status, 200, e);
  for (const e of ["🔥", "abc", "🌙🌙", "<b>"]) { const r = await patch(h, "A", { nameEmoji: e }); assert.equal(r.status, 400, e); assert.equal((await J(r)).error, "bad_emoji"); }
  await patch(h, "A", { nameEmoji: "🍋" });
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).nameEmoji, "🍋");
});

test("カバー:本人と Friend だけに URL を 返す(知らない 人・申請中・申請を 受けた 側は null・ブロックは 404)。stats は Friend だけ", async () => {
  const h = makeEnv(); for (const u of ["A", "B", "C", "D", "E", "X"]) await signup(h, u);
  shot(h, "sa", "A"); shot(h, "sa2", "A", { state: "private" }); h.db.prepare("UPDATE shots SET kept_at = '2026-12-02T00:00:00.000Z' WHERE id = 'sa2'").run();
  await patch(h, "A", { coverPhotoId: "sa", nameEmoji: "🌷" });
  befriend(h, "A", "B");
  await call(h, "POST", "/v1/friend-requests", { uid: "D", json: { to_uid: "A" } });           // D → A に 申請中(D から 見て requested)
  await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "E" } });           // A → E に 申請中(E から 見て incoming)
  await call(h, "POST", "/v1/blocks", { uid: "A", json: { uid: "X" } });
  const view = async (v: string) => J(await call(h, "GET", "/v1/users/A", { uid: v }));

  const asFriend = await view("B");
  assert.equal(asFriend.relation, "friend"); assert.equal(asFriend.nameEmoji, "🌷"); assert.match(asFriend.coverUrl, /^https:\/\/api\.test\//); assert.ok(asFriend.coverTakenAt);
  assert.equal(asFriend.coverPhotoId, undefined);                                              // 自分の ID は 返さない
  assert.deepEqual(asFriend.stats, { shots: 2, kept: 1 });                                     // v161 の まま(F-E-09 は 質問3 の 答え待ち)
  const asMe = await view("A");
  assert.equal(asMe.relation, "me"); assert.ok(asMe.coverUrl); assert.equal(asMe.stats, undefined);
  assert.ok((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).coverUrl);                   // 自分の /v1/me には 出る
  for (const [v, rel] of [["C", "none"], ["D", "requested"], ["E", "incoming"]] as const) {
    const j = await view(v);
    assert.equal(j.relation, rel, v);
    assert.equal(j.coverUrl, null, v); assert.equal(j.coverTakenAt, null, v);                  // 形は 同じ(キーは ある)・値は null
    assert.equal(j.stats, undefined, v); assert.equal(j.pins, null, v);
    assert.equal(j.nameEmoji, "🌷", v);                                                         // 写真で ない 項目は 今までどおり
  }
  assert.equal((await call(h, "GET", "/v1/users/A", { uid: "X" })).status, 404);               // ブロックは「ない」と 同じ
});

test("カバー:前に えらんで いた 自分だけの 写真は だれにも(本人にも)出さない・ID も null・7日たっても 消さない(質問2 の 答え待ち)", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B"); befriend(h, "A", "B");
  shot(h, "sp", "A", { state: "private", expires: "2026-12-01T00:00:00.000Z" });
  h.db.prepare("UPDATE users SET cover_shot_id = 'sp' WHERE uid = 'A'").run();                // 古い サーバーで えらんだ もの
  assert.equal((await J(await call(h, "GET", "/v1/users/A", { uid: "B" }))).coverUrl, null);
  const me = await J(await call(h, "GET", "/v1/me", { uid: "A" }));
  assert.equal(me.coverUrl, null); assert.equal(me.coverPhotoId, null);                         // 見えない カバーを 指さない
  await runCron(h.env, new Date("2026-12-10T00:00:00.000Z"));
  assert.equal((h.db.prepare("SELECT state FROM shots WHERE id = 'sp'").get() as any).state, "private");   // データは 消さない
  assert.equal(h.db.prepare("SELECT cover_shot_id FROM users WHERE uid = 'A'").get()!.cover_shot_id, "sp");
  assert.equal((await J(await call(h, "GET", "/v1/users/A", { uid: "B" }))).coverUrl, null);  // それでも 見えない
});

test("カバーに して いる 写真は 7日たっても 消さない", async () => {
  const h = makeEnv(); await signup(h, "A");
  shot(h, "old", "A", { expires: "2026-12-01T00:00:00.000Z" }); shot(h, "cov", "A", { expires: "2026-12-01T00:00:00.000Z" });
  await patch(h, "A", { coverPhotoId: "cov" });
  await runCron(h.env, new Date("2026-12-10T00:00:00.000Z"));
  assert.equal((h.db.prepare("SELECT state FROM shots WHERE id = 'old'").get() as any).state, "deleted");
  assert.equal((h.db.prepare("SELECT state FROM shots WHERE id = 'cov'").get() as any).state, "posted");
});

// 段階96:カバーを 写真(端末の ライブラリ)から
const IOS_JPEG = new Uint8Array([0xff, 0xd8,
  0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x00, 0x00, 0x48, 0x00, 0x48, 0x00, 0x00,
  0xff, 0xe1, 0x00, 0x10, 0x45, 0x78, 0x69, 0x66, 0x00, 0x00, 0x4d, 0x4d, 0x00, 0x2a, 0x00, 0x00, 0x00, 0x08,
  0xff, 0xda, 0x00, 0x02, 0x12, 0x34, 0xff, 0xd9]);

test("段階96:PUT /v1/me/cover = 写真から えらんだ カバー(Exif なし ・ のせた 写真の カバーは はずれる ・ 本人と Friend だけ ・ 前の ファイルは 消える)", async () => {
  const h = makeEnv(); for (const u of ["A", "B", "C"]) await signup(h, u);
  shot(h, "sa", "A"); await patch(h, "A", { coverPhotoId: "sa" });
  befriend(h, "A", "B");
  const put = (raw: Uint8Array, type?: string) => call(h, "PUT", "/v1/me/cover", { uid: "A", raw, type });
  assert.equal((await put(IOS_JPEG, "image/png")).status, 400);
  assert.equal((await put(new Uint8Array([1, 2, 3]))).status, 400);
  assert.equal((await put(new Uint8Array(2_000_001).fill(0xff))).status, 413);
  assert.equal((await put(IOS_JPEG)).status, 200);
  const row = () => h.db.prepare("SELECT cover_key, cover_shot_id FROM users WHERE uid = 'A'").get() as any;
  const k1 = row().cover_key as string;
  assert.match(k1, /^covers\/A\/\d+\.jpg$/); assert.equal(row().cover_shot_id, null);
  const { hasExif } = await import("../src/exif.ts");
  assert.ok(h.store.has(k1) && !hasExif(h.store.get(k1)!));
  const me = await J(await call(h, "GET", "/v1/me", { uid: "A" }));
  assert.equal(me.coverUploaded, true); assert.equal(me.coverPhotoId, null); assert.match(me.coverUrl, /^https:\/\/api\.test\/m\//);
  assert.match((await J(await call(h, "GET", "/v1/users/A", { uid: "B" }))).coverUrl, /^https:\/\/api\.test\/m\//, "Friend には 出る");
  assert.equal((await J(await call(h, "GET", "/v1/users/A", { uid: "C" }))).coverUrl, null, "知らない 人には 出ない");
  // もう 1回 → 前の ファイルは 消える
  await new Promise((r) => setTimeout(r, 2));
  assert.equal((await put(IOS_JPEG)).status, 200);
  const k2 = row().cover_key as string;
  assert.notEqual(k1, k2); assert.equal(h.store.has(k1), false);
  // のせた 写真に もどす → 写真の カバーは 消える
  assert.deepEqual(await J(await patch(h, "A", { coverPhotoId: "sa" })), { ok: true });
  assert.equal(row().cover_key, null); assert.equal(row().cover_shot_id, "sa"); assert.equal(h.store.has(k2), false);
  // 絵文字 だけの PATCH は カバーに さわらない
  await put(IOS_JPEG); const k3 = row().cover_key;
  await patch(h, "A", { nameEmoji: "🍋" });
  assert.equal(row().cover_key, k3);
  // 退会で 消える
  assert.equal((await call(h, "DELETE", "/v1/me", { uid: "A" })).status, 204);
  assert.equal([...h.store.keys()].some((k) => k.startsWith("covers/A/")), false);
});
