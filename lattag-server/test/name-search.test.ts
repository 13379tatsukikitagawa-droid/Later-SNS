import { test } from "node:test";
import assert from "node:assert/strict";
import { befriend, call, J, makeEnv, signup } from "./harness.ts";
import { LIMITS } from "../src/limits.ts";
import { nameKey, likeEscape, minQueryLength } from "../src/namesearch.ts";
import { runCron } from "../src/cron.ts";

// 0014:名前 か @ID で さがす(GET /v1/users/search)・「名前で 見つかる」(discoverable)
const S = (h: any, uid: string, q: string) => call(h, "GET", `/v1/users/search?q=${encodeURIComponent(q)}`, { uid });
const names = async (h: any, uid: string, q: string) => (await J(await S(h, uid, q))).users.map((u: any) => u.handle);

test("nameKey:全角 ・ 大文字 ・ カタカナ ・ 空白を そろえる。LIKE の 記号は 字に する。ラテンは 2字 ・ 日本語は 1字 から", () => {
  assert.equal(nameKey("ＴＡＴＳＵＫＩ"), "tatsuki");
  assert.equal(nameKey("タツキ"), "たつき");
  assert.equal(nameKey("北川 たつき"), "北川たつき");
  assert.equal(nameKey("ﾀﾂｷ"), "たつき");                         // 半角カナも
  assert.equal(likeEscape("a_b%c\\"), "a\\_b\\%c\\\\");
  assert.equal(minQueryLength("t"), 2);
  assert.equal(minQueryLength("た"), 1);
});

test("名前で 見つかる:ひらがな ・ カタカナ ・ 大文字 ・ 中ほど。返す 項目は カード + relation + match ・ 合計は 返さない", async () => {
  const h = makeEnv();
  await signup(h, "me");
  await signup(h, "a", "tatsu_k", "北川タツキ");
  await signup(h, "b", "yoko_1118", "Yoko Ono");
  for (const q of ["たつき", "タツキ", "北川", "ﾀﾂｷ"]) assert.deepEqual(await names(h, "me", q), ["tatsu_k"], q);
  assert.deepEqual(await names(h, "me", "YOKO"), ["yoko_1118"]);
  assert.deepEqual(await names(h, "me", "ono"), ["yoko_1118"]);                     // 中ほど(2字 から)
  const r = await J(await S(h, "me", "たつき"));
  assert.deepEqual(Object.keys(r), ["users"]);
  assert.deepEqual(Object.keys(r.users[0]).sort(), ["avatarUrl", "handle", "match", "name", "relation", "tags", "uid"]);
  assert.equal(r.users[0].relation, "none"); assert.equal(r.users[0].match, "name");
});

test("@ID:ぴったりが 先頭 ・ 前方一致(2字 から)・ @ から 打つと @ID だけ ・ _ は 字(なんでも に しない)", async () => {
  const h = makeEnv();
  await signup(h, "me");
  await signup(h, "a", "yui_0412", "ゆい");
  await signup(h, "b", "yuina", "ゆいな");
  await signup(h, "c", "yu1x0412", "yu_name");
  assert.deepEqual(await names(h, "me", "yuina"), ["yuina"]);
  const all = await J(await S(h, "me", "yui"));
  assert.deepEqual(all.users.map((u: any) => [u.handle, u.match]), [["yui_0412", "handle"], ["yuina", "handle"]]);
  assert.deepEqual((await J(await S(h, "me", "yuina"))).users[0].match, "exact");
  assert.deepEqual(await names(h, "me", "@ゆい"), []);                             // @ から = @ID だけ
  assert.deepEqual(await names(h, "me", "ゆい"), ["yui_0412", "yuina"]);
  assert.deepEqual(await names(h, "me", "yui_"), ["yui_0412"]);                    // _ は 1字の なんでも では ない(yu1x0412 は 出ない)
});

test("みじかい 入力は さがさない(数えない)・ 1回 20人 まで", async () => {
  const h = makeEnv();
  await signup(h, "me");
  for (let i = 0; i < 25; i++) await signup(h, `u${i}`, `same_${String(i).padStart(2, "0")}`, `さくら${i}`);
  assert.deepEqual(await J(await S(h, "me", "s")), { users: [], tooShort: true });
  assert.deepEqual(await J(await S(h, "me", "  ")), { users: [], tooShort: true });
  assert.equal((h.db.prepare("SELECT COUNT(*) n FROM rate_hits WHERE scope = 'userSearch'").get() as any).n, 0);
  assert.equal((await names(h, "me", "さ")).length, 20);                          // 日本語は 1字 から
});

test("名前で 見つかる が オフ:名前 ・ 前方一致では 出ない ・ @ID ぴったり では 出る。切りかえは 本人 だけ", async () => {
  const h = makeEnv();
  await signup(h, "me"); await signup(h, "a", "hana_99", "はなこ");
  assert.deepEqual(await J(await call(h, "GET", "/v1/me/discoverable", { uid: "a" })), { discoverable: true });   // 初期 オン
  assert.equal((await call(h, "PUT", "/v1/me/discoverable", { uid: "a", json: { discoverable: "no" } })).status, 400);
  assert.deepEqual(await J(await call(h, "PUT", "/v1/me/discoverable", { uid: "a", json: { discoverable: false } })), { discoverable: false });
  assert.deepEqual(await J(await call(h, "GET", "/v1/me/discoverable", { uid: "a" })), { discoverable: false });
  assert.deepEqual(await names(h, "me", "はなこ"), []);
  assert.deepEqual(await names(h, "me", "hana"), []);
  assert.deepEqual(await names(h, "me", "hana_99"), ["hana_99"]);
  assert.deepEqual(await names(h, "me", "@hana_99"), ["hana_99"]);
  await call(h, "PUT", "/v1/me/discoverable", { uid: "a", json: { discoverable: true } });
  assert.deepEqual(await names(h, "me", "はなこ"), ["hana_99"]);
});

test("自分 ・ ブロック(どちら から でも)・ 退会 ・ BAN は 出ない。関係(友だち ・ 申請中 ・ 来た)と タグは 友だち だけ", async () => {
  const h = makeEnv();
  for (const [u, hd] of [["me", "me_user"], ["f", "mika_f"], ["o", "mika_o"], ["i", "mika_i"], ["x", "mika_x"], ["y", "mika_y"], ["d", "mika_d"], ["z", "mika_z"]]) await signup(h, u, hd, "みか" + u);
  h.db.prepare("UPDATE users SET tags_json = ? WHERE uid = 'f'").run(JSON.stringify([{ t: "ひみつ" }]));
  h.db.prepare("UPDATE users SET tags_json = ? WHERE uid = 'o'").run(JSON.stringify([{ t: "ひみつ" }]));
  befriend(h, "me", "f");
  await call(h, "POST", "/v1/friend-requests", { uid: "me", json: { to_uid: "o" } });
  await call(h, "POST", "/v1/friend-requests", { uid: "i", json: { to_uid: "me" } });
  await call(h, "POST", "/v1/blocks", { uid: "me", json: { uid: "x" } });
  await call(h, "POST", "/v1/blocks", { uid: "y", json: { uid: "me" } });
  h.db.prepare("UPDATE users SET deleted_at = '2026-12-01' WHERE uid = 'd'").run();
  h.db.prepare("UPDATE users SET banned_at = '2026-12-01' WHERE uid = 'z'").run();
  await signup(h, "me2", "mika_me", "みかme");
  const r = (await J(await S(h, "me", "みか"))).users;
  assert.deepEqual(r.map((u: any) => [u.handle, u.relation]).sort(), [["mika_f", "friend"], ["mika_i", "incoming"], ["mika_me", "none"], ["mika_o", "requested"]]);
  assert.deepEqual(r.find((u: any) => u.handle === "mika_f").tags, [{ t: "ひみつ" }]);
  assert.deepEqual(r.find((u: any) => u.handle === "mika_o").tags, []);
  assert.ok(!(await names(h, "me", "me_user")).includes("me_user"));               // 自分は 出ない(アプリが「これはあなたのIDです」)
  assert.deepEqual(await names(h, "x", "me_user"), []);                             // ブロックされた 側から ブロックした 人は 見えない…
  assert.deepEqual(await names(h, "me", "mika_x"), []);
  assert.deepEqual(await names(h, "me", "mika_y"), []);                             // …ブロックした 人も ID ぴったりで 出ない
  assert.deepEqual(await names(h, "me", "mika_d"), []);
});

test("名前を 変えると さがす 形も 変わる ・ 0014 より 前の 人は lower(display_name)で さがせて、cron が 埋める", async () => {
  const h = makeEnv();
  await signup(h, "me"); await signup(h, "a", "aki_1", "アキ");
  assert.equal((await call(h, "PATCH", "/v1/me", { uid: "a", json: { display_name: "ハルカ" } })).status, 200);
  assert.deepEqual(await names(h, "me", "はるか"), ["aki_1"]);
  assert.deepEqual(await names(h, "me", "あき"), []);
  h.db.prepare("UPDATE users SET name_key = NULL, display_name = 'Kenta Old' WHERE uid = 'a'").run();
  assert.deepEqual(await names(h, "me", "kenta"), ["aki_1"]);                       // まだ 埋まって いない 行
  const out = await runCron(h.env, new Date("2026-12-01T03:05:00Z"));
  assert.ok(out.nameKeys >= 1);
  assert.equal((h.db.prepare("SELECT name_key FROM users WHERE uid = 'a'").get() as any).name_key, "kentaold");
});

test("回数の 制限(userSearch)で 429", async () => {
  const h = makeEnv(); await signup(h, "me"); await signup(h, "a", "abc_1", "あい");
  for (let i = 0; i < LIMITS.userSearch.max; i++) assert.equal((await S(h, "me", "あい")).status, 200);
  assert.equal((await S(h, "me", "あい")).status, 429);
});

test("/users/search は /users/:uid に 食われない(search と いう uid の プロフィールに ならない)", async () => {
  const h = makeEnv(); await signup(h, "me");
  const r = await J(await S(h, "me", "zz"));
  assert.deepEqual(r, { users: [] });
});
