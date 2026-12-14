// 段階79:アイコンが どこでも 出る(友だちの 前 ・ 申請中 ・ 承認の 直後 ・ リンクの カード)と、アイコンの 印(avatarSrc)・ 運営が 消した 印(avatarCleared)
import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, JPEG } from "./harness.ts";
import { hasExif, stripJpegMetadata } from "../src/exif.ts";
import { avatarSrcHeader, avatarSrcOf } from "../src/routes/me.ts";

/** iOS の UIImage.jpegData と 同じ 形:JFIF の あとに 小さな Exif(寸法)が 入った JPEG */
const IOS_JPEG = new Uint8Array([0xff, 0xd8,
  0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x00, 0x00, 0x48, 0x00, 0x48, 0x00, 0x00,
  0xff, 0xe1, 0x00, 0x10, 0x45, 0x78, 0x69, 0x66, 0x00, 0x00, 0x4d, 0x4d, 0x00, 0x2a, 0x00, 0x00, 0x00, 0x08,
  0xff, 0xda, 0x00, 0x02, 0x12, 0x34, 0xff, 0xd9]);
const SRC = "0123456789abcdef0123456789abcdef";

test("Exif を 取る:APP1 だけ 消え、JFIF と 画像の データは のこる", () => {
  assert.ok(hasExif(IOS_JPEG));
  const s = stripJpegMetadata(IOS_JPEG)!;
  assert.ok(s && !hasExif(s));
  assert.deepEqual([...s.subarray(0, 4)], [0xff, 0xd8, 0xff, 0xe0]);
  assert.deepEqual([...s.subarray(s.length - 8)], [...IOS_JPEG.subarray(IOS_JPEG.length - 8)]);   // SOS から あとは そのまま
  assert.equal(s.length, IOS_JPEG.length - 18);
  assert.equal(stripJpegMetadata(new Uint8Array([1, 2, 3])), null);
});

test("iOS の JPEG(小さな Exif つき)の アイコンが のる ・ 印(X-Avatar-Src)が GET /me に 出る ・ 形が ちがう 印は 無視", async () => {
  const h = makeEnv(); await signup(h, "A");
  const r = await call(h, "PUT", "/v1/me/avatar", { uid: "A", raw: IOS_JPEG, headers: { "x-avatar-src": SRC.toUpperCase() } });
  assert.equal(r.status, 200);
  assert.deepEqual(await J(r), { ok: true, avatarSrc: SRC });
  const me = await J(await call(h, "GET", "/v1/me", { uid: "A" }));
  assert.ok(me.avatarUrl);
  assert.equal(me.avatarSrc, SRC);
  assert.equal(me.avatarCleared, false);
  const key = (h.db.prepare("SELECT avatar_key FROM users WHERE uid = 'A'").get() as any).avatar_key as string;
  assert.ok(!hasExif(h.store.get(key)!));
  await call(h, "PUT", "/v1/me/avatar", { uid: "A", raw: JPEG, headers: { "x-avatar-src": "../../etc" } });
  const me2 = await J(await call(h, "GET", "/v1/me", { uid: "A" }));
  assert.equal(me2.avatarSrc, null);                                                             // 印 なし(古い アプリ)
  assert.equal(h.store.has(key), false, "前の アイコンは 消える");
  assert.equal(avatarSrcHeader(" " + SRC + " "), SRC);
  assert.equal(avatarSrcHeader("xyz"), null);
  assert.equal(avatarSrcOf(`avatars/A/1765000000000-${SRC}.jpg`), SRC);
  assert.equal(avatarSrcOf("avatars/A/1765000000000.jpg"), null);
  assert.equal(avatarSrcOf(null), null);
});

test("まだ のせて いない 人は avatarCleared = false ・ 運営が 消した あとは true(同じ 絵を 自動で 送りなおさない ため)", async () => {
  const h = makeEnv(); await signup(h, "A");
  assert.equal((await J(await call(h, "GET", "/v1/me", { uid: "A" }))).avatarCleared, false);
  await call(h, "PUT", "/v1/me/avatar", { uid: "A", raw: JPEG, headers: { "x-avatar-src": SRC } });
  assert.deepEqual(await J(await call(h, "POST", "/admin/users/A/reset-profile", { headers: { "x-admin-token": "adm" }, json: { name: false } })), { ok: true, name: false, avatar: true });
  const me = await J(await call(h, "GET", "/v1/me", { uid: "A" }));
  assert.equal(me.avatarUrl, null); assert.equal(me.avatarSrc, null); assert.equal(me.avatarCleared, true);
});

test("アイコンは 関係に かかわらず 出る:知らない 人 ・ 申請中 ・ 来た 申請 ・ 承認の 直後 ・ 友だちの 一覧 ・ 招待の カード", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "あかり"); await signup(h, "B", "b_user", "ぼたん"); await signup(h, "C", "c_user", "ちか");
  assert.equal((await call(h, "PUT", "/v1/me/avatar", { uid: "A", raw: IOS_JPEG })).status, 200);
  const has = (u: any) => typeof u?.avatarUrl === "string" && u.avatarUrl.startsWith("https://api.test/m/");
  assert.ok(has(await J(await call(h, "GET", "/v1/users/A", { uid: "C" }))), "知らない 人の プロフィール");
  assert.ok(has(await J(await call(h, "GET", "/v1/users/by-handle/a_user", { uid: "C" }))), "@ID で さがす");
  const { code } = await J(await call(h, "POST", "/v1/invites", { uid: "A", json: {} }));
  assert.ok(has(await J(await call(h, "GET", `/v1/invites/${code}`))), "ログイン なしの 招待の カード");
  assert.match(await (await call(h, "GET", `/i/${code}`)).text(), /<img class="av" src="https:\/\/api\.test\/m\//, "招待ページ");
  assert.deepEqual(await J(await call(h, "POST", `/v1/invites/${code}/accept`, { uid: "B" })), { status: "requested" });
  assert.ok(has(await J(await call(h, "GET", "/v1/users/A", { uid: "B" }))), "申請中");
  const out = (await J(await call(h, "GET", "/v1/friend-requests?box=out", { uid: "B" }))).requests;
  assert.ok(has(out[0].user), "出した 申請の 一覧");
  // A 側:B は アイコン なし → null(頭文字)。A の アイコンは B の 来た 申請に 出る(逆向きで たしかめる)
  assert.equal((await call(h, "PUT", "/v1/me/avatar", { uid: "B", raw: JPEG })).status, 200);
  const inc = (await J(await call(h, "GET", "/v1/friend-requests?box=in", { uid: "A" }))).requests;
  assert.ok(has(inc[0].user), "来た 申請の 一覧");
  assert.deepEqual(await J(await call(h, "POST", `/v1/friend-requests/${inc[0].id}/accept`, { uid: "A" })), { status: "friends" });
  assert.ok(has(await J(await call(h, "GET", "/v1/users/A", { uid: "B" }))), "承認の 直後(B から A)");
  assert.ok(has(await J(await call(h, "GET", "/v1/users/B", { uid: "A" }))), "承認の 直後(A から B)");
  assert.ok(has((await J(await call(h, "GET", "/v1/friends", { uid: "B" }))).friends[0]), "友だちの 一覧");
});
