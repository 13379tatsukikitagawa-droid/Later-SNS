import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup } from "./harness.ts";

const adm = { "x-admin-token": "adm" };
const post = (h: any, path: string, json: any = {}, headers: any = adm, now?: Date) => call(h, "POST", path, { json, headers, now });

/** 撮れる 時間(9:00〜24:00 JST)の「いま」。0:00〜9:00 に テストを 回すと feed が lights_off に なって 落ちる ので、その 時だけ 今日の 12:00 JST に する。
 *  署名つき URL の 期限(10分)は 本物の 時計で 見る ので、過去には しない(12:00 は 0:00〜9:00 から 見て 未来)。 */
function openNow(): Date {
  const now = new Date();
  const jst = new Date(now.getTime() + 9 * 3_600_000);
  if (jst.getUTCHours() >= 9) return now;
  return new Date(Date.UTC(jst.getUTCFullYear(), jst.getUTCMonth(), jst.getUTCDate(), 3, 0, 0));   // 12:00 JST = 03:00 UTC
}

test("admin トークンが ないと 403・production では 404", async () => {
  const h = makeEnv();
  assert.equal((await post(h, "/admin/dev/bot", {}, {})).status, 403);
  const p = makeEnv("production");
  assert.equal((await post(p, "/admin/dev/bot")).status, 404);
  assert.equal((await post(p, "/admin/dev/bot/shoot")).status, 404);
});

test("testbot を 作る → Friend に なる → 写真を のせる → feed に 出る", async () => {
  const h = makeEnv(); await signup(h, "A");
  assert.equal((await post(h, "/admin/dev/bot")).status, 200);
  assert.equal((await post(h, "/admin/dev/bot")).status, 200);                       // 2回 呼んでも 同じ
  assert.equal((await post(h, "/admin/dev/bot/befriend", { to_uid: "A" })).status, 200);
  const day = openNow();                                   // 撮れる 時間の「いま」(署名つき URL の 期限は 本物の 時計で 見る ので 過去に しない)
  assert.equal((await post(h, "/admin/dev/bot/shoot", { mode: "posted", tag: "雨" }, adm, day)).status, 200);
  assert.equal((await post(h, "/admin/dev/bot/shoot", { mode: "pending" }, adm, day)).status, 200);
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: day }));
  assert.equal(f.posted.length, 1); assert.equal(f.posted[0].owner.handle, "testbot"); assert.deepEqual(f.posted[0].tags, ["雨"]);
  assert.match(f.posted[0].url, /\/m\//);
  assert.equal(f.pending.length, 1); assert.ok(f.pending[0].takenAt); assert.equal(f.pending[0].url, undefined);   // 段階86:時刻は 見せる ・ 写真の url は 出さない
  const img = await call(h, "GET", new URL(f.posted[0].url).pathname + new URL(f.posted[0].url).search);
  assert.equal(img.status, 200);
});

test("Friend でない 人の feed には 出ない・申請を 送らせて 承認できる", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  await post(h, "/admin/dev/bot/befriend", { to_uid: "A" });
  const day = openNow();                                   // 撮れる 時間の「いま」(署名つき URL の 期限は 本物の 時計で 見る ので 過去に しない)
  await post(h, "/admin/dev/bot/shoot", { mode: "posted" }, adm, day);
  assert.equal((await J(await call(h, "GET", "/v1/feed", { uid: "B", now: day }))).posted.length, 0);
  await post(h, "/admin/dev/bot/request", { to_uid: "B" });
  const reqs = await J(await call(h, "GET", "/v1/friend-requests", { uid: "B" }));
  assert.equal(reqs.requests.length, 1);
  assert.equal((await call(h, "POST", `/v1/friend-requests/${reqs.requests[0].id}/accept`, { uid: "B" })).status, 200);
  assert.equal((await J(await call(h, "GET", "/v1/feed", { uid: "B", now: day }))).posted.length, 1);
});

test("友だちは 何人でも(bot の 名前を わたす)・名前が 変なら testbot", async () => {
  const h = makeEnv(); await signup(h, "A");
  await post(h, "/admin/dev/bot/befriend", { to_uid: "A" });
  await post(h, "/admin/dev/bot/befriend", { to_uid: "A", bot: "mio2" });
  await post(h, "/admin/dev/bot/befriend", { to_uid: "A", bot: "NG name!" });               // 形が ちがう → testbot の まま
  const day = openNow();                                   // 撮れる 時間の「いま」(署名つき URL の 期限は 本物の 時計で 見る ので 過去に しない)
  await post(h, "/admin/dev/bot/shoot", { mode: "posted", bot: "mio2" }, adm, day);
  await post(h, "/admin/dev/bot/shoot", { mode: "pending", bot: "mio2" }, adm, day);
  const fr = await J(await call(h, "GET", "/v1/friends", { uid: "A" }));
  assert.deepEqual(fr.friends.map((x: any) => x.handle).sort(), ["mio2", "testbot"]);
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: day }));
  assert.equal(f.posted[0].owner.handle, "mio2");
});
