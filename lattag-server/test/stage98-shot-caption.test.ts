import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, JPEG, jst, makeEnv, signup, type H } from "./harness.ts";
import { CAPTION_MAX, cleanCaption } from "../src/routes/shots.ts";

// 段階98:撮る 時の ひとこと(caption)。1行 ・ 140字 ・ 制御文字 なし。
// フィードの のせた 投稿 ・ まだの カードに タグ ・ 曲と 同じく 出す。無い 時は キーを 付けない(古い アプリの 返事を 変えない)。
// 今日の のぞき見(today-preview)には 出さない。

const D = "2026-12-09", D1 = "2026-12-10";
let seq = 0;

async function world() {
  const h = makeEnv();
  for (const u of ["A", "B", "X"]) await signup(h, u, `${u.toLowerCase()}_user`, `${u}さん`);
  befriend(h, "A", "B");                                   // X は A の 友だち でない
  return h;
}

async function shootWith(h: H, uid: string, caption?: unknown, now = jst(D, "20:00")) {
  const json: Record<string, unknown> = { client_shot_id: `cap-${uid}-${++seq}-aaaa`, tags: ["夕焼け"], place_label: "目黒区" };
  if (caption !== undefined) json.caption = caption;
  const r = await call(h, "POST", "/v1/shots", { uid, now, json });
  if (r.status !== 201) return { status: r.status, id: "" };
  const { shot_id } = await J(r);
  await call(h, "PUT", `/v1/shots/${shot_id}/full`, { uid, now, raw: JPEG });
  await call(h, "PUT", `/v1/shots/${shot_id}/blur`, { uid, now, raw: JPEG });
  return { status: 201, id: shot_id as string };
}
const captionOf = (h: H, id: string) => (h.db.prepare("SELECT caption FROM shots WHERE id = ?").get(id) as any)?.caption ?? null;

test("cleanCaption:制御文字を けす ・ 改行は 空白 ・ 前後の 空白を けす ・ 140字で 切る ・ 空は null", () => {
  assert.equal(cleanCaption("  夕焼け\u0007 きれい\n\nだった  "), "夕焼け きれい だった");
  assert.equal(cleanCaption("   \n\t "), null);
  assert.equal(cleanCaption(undefined), null);
  assert.equal(cleanCaption("あ".repeat(200)), "あ".repeat(CAPTION_MAX));
  assert.equal(Array.from(cleanCaption("😀".repeat(150))!).length, CAPTION_MAX);   // 字 = コードポイント(サロゲートを 切らない)
});

test("撮る 時に 送った ひとことを のこす(送らない 古い アプリは NULL ・ 長すぎる 生の 字は 断る)", async () => {
  const h = await world();
  const a = await shootWith(h, "A", "  夕焼けが\nきれいだった\u0000 ");
  assert.equal(a.status, 201); assert.equal(captionOf(h, a.id), "夕焼けが きれいだった");
  const old = await shootWith(h, "A");
  assert.equal(old.status, 201); assert.equal(captionOf(h, old.id), null);
  const blank = await shootWith(h, "A", "   ");
  assert.equal(captionOf(h, blank.id), null);
  assert.equal((await shootWith(h, "B", "あ".repeat(CAPTION_MAX * 4 + 1))).status, 400);
  assert.equal((await shootWith(h, "B", 12)).status, 400);
});

test("フィード:まだの カード ・ のせた 投稿の 両方に ひとこと(無い 1枚は キーなし)・ 自分の 1枚にも", async () => {
  const h = await world();
  const withCap = await shootWith(h, "A", "夕焼けがきれいだった", jst(D, "20:00"));
  const noCap = await shootWith(h, "A", undefined, jst(D, "21:00"));
  // 9:30:まだ ひらいて いない(pending)
  const f = await J(await call(h, "GET", "/v1/feed", { uid: "B", now: jst(D1, "09:30") }));
  const p = Object.fromEntries(f.pending.map((x: any) => [x.id, x]));
  assert.equal(p[withCap.id].caption, "夕焼けがきれいだった");
  assert.equal("caption" in p[noCap.id], false);
  assert.equal("url" in p[withCap.id], false);                                 // 写真は まだ 見せない まま
  // のせた(posted)
  h.db.prepare("UPDATE shots SET state = 'posted', opened_at = ?2, posted_at = ?2 WHERE id = ?1").run(withCap.id, jst(D1, "10:00").toISOString());
  const g = await J(await call(h, "GET", "/v1/feed", { uid: "B", now: jst(D1, "12:00") }));
  assert.equal(g.posted.length, 1);
  assert.equal(g.posted[0].id, withCap.id); assert.equal(g.posted[0].caption, "夕焼けがきれいだった");
  // 持ち主の きのうの 分(me)にも
  const mine = await J(await call(h, "GET", "/v1/feed", { uid: "A", now: jst(D1, "12:00") }));
  assert.equal(mine.me.find((x: any) => x.id === withCap.id).caption, "夕焼けがきれいだった");
  assert.equal("caption" in mine.me.find((x: any) => x.id === noCap.id), false);
  // 友だちで ない 人の フィードには 出ない
  const x = await J(await call(h, "GET", "/v1/feed", { uid: "X", now: jst(D1, "12:00") }));
  assert.ok(!JSON.stringify(x).includes("夕焼けがきれいだった"));
});

test("today-preview(友だちで ない 人にも 出る ぼかし)には ひとことを 出さない", async () => {
  const h = await world();
  await shootWith(h, "A", "ひみつのひとこと", jst(D1, "11:00"));
  for (const viewer of ["X", "B"]) {
    const r = await call(h, "GET", "/v1/users/A/today-preview", { uid: viewer, now: jst(D1, "12:00") });
    assert.equal(r.status, 200);
    assert.ok(!JSON.stringify(await J(r)).includes("ひみつのひとこと"));
  }
});
