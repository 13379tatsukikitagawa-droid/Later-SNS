import { test } from "node:test";
import assert from "node:assert/strict";
import { call, J, JPEG, jst, makeEnv, signup } from "./harness.ts";

// F-G-01:日を またいで 届いた 写真の 扱い。電波の ない 所で 24:00 の 近くに 撮った 1枚が、黙って 消えない こと。
const D1 = "2026-12-04", D2 = "2026-12-05";

test("日をまたいで届いた写真:24:00 前に 作れた shot の 送りなおしは 0:00 すぎでも 同じ shot(lights_off で 消えない)", async () => {
  const h = makeEnv(); await signup(h, "a");
  const first = await call(h, "POST", "/v1/shots", { uid: "a", now: jst(D1, "23:59"), json: { client_shot_id: "ls-late-00000001", tags: [] } });
  assert.equal(first.status, 201);
  const { shot_id } = await J(first);
  // 返事が 届かず、アプリが 0:01 に 送りなおした
  const again = await call(h, "POST", "/v1/shots", { uid: "a", now: jst(D2, "00:01"), json: { client_shot_id: "ls-late-00000001", tags: [] } });
  assert.equal(again.status, 200);
  assert.equal((await J(again)).shot_id, shot_id);
  // 画像は 0:00 すぎでも 送れる(撮れる 時間は 作る 時だけ 見る)
  assert.equal((await call(h, "PUT", `/v1/shots/${shot_id}/full`, { uid: "a", now: jst(D2, "00:02"), raw: JPEG })).status, 200);
  assert.equal((await call(h, "PUT", `/v1/shots/${shot_id}/blur`, { uid: "a", now: jst(D2, "00:02"), raw: JPEG })).status, 200);
  // 撮った 日は 前の 日のまま(あしたの 9:00 に ひらく 1枚)
  const row = h.db.prepare("SELECT taken_day FROM shots WHERE id = ?").get(shot_id) as { taken_day: string };
  assert.equal(row.taken_day, D1);
});

test("日をまたいで届いた写真:サーバーに まだ ない 1枚は 0:00 すぎ 409 lights_off(アプリは 理由を 1行で 知らせる。少しの 遅れを 受けつけるかは 質問10 の あと)", async () => {
  const h = makeEnv(); await signup(h, "a");
  const late = await call(h, "POST", "/v1/shots", { uid: "a", now: jst(D2, "00:01"), json: { client_shot_id: "ls-late-00000002", tags: [] } });
  assert.equal(late.status, 409);
  assert.equal((await J(late)).error, "lights_off");
});

test("日をまたいで届いた写真:送りなおしでも 1日 3枚の 数は ふえない", async () => {
  const h = makeEnv(); await signup(h, "a");
  for (let i = 1; i <= 3; i++) {
    assert.equal((await call(h, "POST", "/v1/shots", { uid: "a", now: jst(D1, `2${i}:00`), json: { client_shot_id: `ls-late-1000000${i}`, tags: [] } })).status, 201);
  }
  // 3枚目の 送りなおし(0:00 すぎ)は 同じ shot・4枚目には ならない
  assert.equal((await call(h, "POST", "/v1/shots", { uid: "a", now: jst(D2, "00:05"), json: { client_shot_id: "ls-late-10000003", tags: [] } })).status, 200);
  const n = (h.db.prepare("SELECT COUNT(*) n FROM shots WHERE owner_uid = ?").get("a") as { n: number }).n;
  assert.equal(n, 3);
});
