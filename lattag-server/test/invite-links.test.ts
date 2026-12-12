import { test } from "node:test";
import assert from "node:assert/strict";
import { makeEnv, call, J, signup, befriend } from "./harness.ts";

const mk = async (h: any, uid: string, json: any = {}) => J(await call(h, "POST", "/v1/invites", { uid, json }));
const acc = (h: any, uid: string, code: string, now?: Date) => call(h, "POST", `/v1/invites/${code}/accept`, { uid, now });
const areF = (h: any, a: string, b: string) => !!h.db.prepare("SELECT 1 FROM friendships WHERE uid_a = ? AND uid_b = ?").get(...(a < b ? [a, b] : [b, a]));

test("リンクを 作る:12文字・同じ 人は 使える リンクを つかいまわす・作りなおすと 前は 止まる", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  const a = await mk(h, "A");
  assert.match(a.code, /^[A-Za-z0-9]{12}$/); assert.equal(a.url, `https://lattag.test/i/${a.code}`); assert.equal(a.remaining, 10);
  assert.equal((await mk(h, "A")).code, a.code);                                          // 同じ リンク
  const b = await mk(h, "A", { regenerate: true });
  assert.notEqual(b.code, a.code);
  assert.equal((await acc(h, "B", a.code)).status, 404);                                  // 前の リンクは 止まった
  assert.equal((await acc(h, "B", b.code)).status, 200);
});

/** 段階79:招待した 人が 来た 申請を 承認する */
const approve = async (h: any, owner: string, from: string) => {
  const inc = (await J(await call(h, "GET", "/v1/friend-requests?box=in", { uid: owner }))).requests;
  const r = inc.find((x: any) => x.user.uid === from);
  return J(await call(h, "POST", `/v1/friend-requests/${r.id}/accept`, { uid: owner }));
};

test("段階79:LINE ・ QR の リンク(direct)も 申請:招待した 本人に 申請の 通知 → 承認で Friend(両方に 出る)・回数が へる", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "あかり"); await signup(h, "B", "b_user", "ぼたん");
  const { code } = await mk(h, "A");
  const r = await acc(h, "B", code);
  assert.deepEqual(await J(r), { status: "requested" });
  assert.ok(!areF(h, "A", "B"), "承認 まで 友だちに ならない");
  assert.deepEqual(h.pushes, [{ to: "A", kind: "request", name: "ぼたん" }]);                // 申請の 通知は 招待した 本人へ
  assert.equal((await J(await call(h, "GET", "/v1/users/A", { uid: "B" }))).relation, "requested");
  assert.equal((await J(await call(h, "GET", "/v1/users/B", { uid: "A" }))).relation, "incoming");
  assert.equal((await mk(h, "A")).remaining, 9);
  assert.deepEqual(await J(await acc(h, "B", code)), { status: "requested" }); assert.equal(h.pushes.length, 1);   // もう一度 ひらいても 申請は 1つ・通知も 1回・回数も へらない
  assert.equal((await mk(h, "A")).remaining, 9);
  assert.deepEqual(await approve(h, "A", "B"), { status: "friends" });
  assert.ok(areF(h, "A", "B"));
  assert.deepEqual(h.pushes.at(-1), { to: "B", kind: "accepted", name: "あかり" });             // 申請した 人に「友だちに なった」
  for (const [me, other] of [["A", "B"], ["B", "A"]]) {
    assert.deepEqual((await J(await call(h, "GET", "/v1/friends", { uid: me }))).friends.map((u: any) => u.uid), [other]);
    assert.equal((await J(await call(h, "GET", `/v1/users/${other}`, { uid: me }))).relation, "friend");
  }
  assert.deepEqual(await J(await acc(h, "B", code)), { status: "friends" }); assert.equal(h.pushes.length, 2);    // 友だちの あとは 何度 押しても 友だち
});

test("段階79:相手が もう 申請して いた 時は リンク(direct)で すぐ Friend(おたがいに 申請)", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "あかり"); await signup(h, "B", "b_user", "ぼたん");
  await call(h, "POST", "/v1/friend-requests", { uid: "A", json: { to_uid: "B" } });              // リンクの 持ち主 A が 先に B へ 申請
  const { code } = await mk(h, "A");
  assert.deepEqual(await J(await acc(h, "B", code)), { status: "friends" });
  assert.ok(areF(h, "A", "B"));
  assert.deepEqual(h.pushes.at(-1), { to: "A", kind: "accepted", name: "ぼたん" });
});

test("招待した 本人は あとから Friend を 外せる・外された 人は 同じ リンクで もどれない", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  const { code } = await mk(h, "A");
  await acc(h, "B", code); await approve(h, "A", "B");
  assert.ok(areF(h, "A", "B"));
  assert.equal((await call(h, "DELETE", "/v1/friends/B", { uid: "A" })).status, 204);         // 今ある Friend 解除で 足りる
  assert.ok(!areF(h, "A", "B"));
  assert.equal((await acc(h, "B", code)).status, 404);                                        // 同じ 人は 1回だけ
  assert.ok(!areF(h, "A", "B"));
});

test("使える 回数・期限・止める・自分・ブロックは ぜんぶ 同じ 404", async () => {
  const h = makeEnv(); for (const u of ["A", "B", "C", "D", "E"]) await signup(h, u);
  const { code } = await mk(h, "A");
  h.db.prepare("UPDATE invites SET max_uses = 2 WHERE code = ?").run(code);
  assert.equal((await acc(h, "B", code)).status, 200); assert.equal((await acc(h, "C", code)).status, 200);
  assert.equal((await acc(h, "D", code)).status, 404);                                        // 回数 いっぱい
  const c2 = (await mk(h, "A", { regenerate: true })).code;
  assert.equal((await acc(h, "A", c2)).status, 404);                                          // 自分
  await call(h, "POST", "/v1/blocks", { uid: "D", json: { uid: "A" } });
  assert.equal((await acc(h, "D", c2)).status, 404);                                          // ブロック
  assert.equal((await acc(h, "E", c2, new Date(Date.now() + 8 * 86_400_000))).status, 404);   // 7日 すぎた
  assert.equal((await call(h, "DELETE", `/v1/invites/${c2}`, { uid: "B" })).status, 200);     // 作った 人でない 人は 止められない
  assert.equal((await acc(h, "E", c2)).status, 200);
  await call(h, "DELETE", `/v1/invites/${c2}`, { uid: "A" });
  h.db.prepare("UPDATE invites SET used_count = 0").run();
  assert.equal((await acc(h, "D", c2)).status, 404);                                          // 止めた
});

test("まちがいを 10回 すると 429(正しい リンクも しばらく 使えない)", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B");
  const { code } = await mk(h, "A");
  for (let i = 0; i < 10; i++) assert.equal((await acc(h, "B", "x".repeat(12))).status, 404);
  assert.equal((await acc(h, "B", code)).status, 429);
});

test("1人 5つまで(いま 使える リンク)", async () => {
  const h = makeEnv(); await signup(h, "A");
  for (let i = 0; i < 5; i++) h.db.prepare("INSERT INTO invites (code, owner_uid, created_at, expires_at, max_uses, used_count) VALUES (?, 'A', ?, ?, 0, 0)").run(`code${String(i).padStart(8, "0")}`, "2026-12-01T00:00:00.000Z", "2099-01-01T00:00:00.000Z");
  assert.equal((await call(h, "POST", "/v1/invites", { uid: "A", json: {} })).status, 201);   // 回数が 0 の リンクは 数えない
  for (let i = 0; i < 5; i++) h.db.prepare("INSERT INTO invites (code, owner_uid, created_at, expires_at, max_uses, used_count) VALUES (?, 'A', ?, ?, 10, 0)").run(`live${String(i).padStart(8, "0")}`, "2026-12-01T00:00:00.000Z", "2099-01-01T00:00:00.000Z");
  assert.equal((await call(h, "POST", "/v1/invites", { uid: "A", json: { regenerate: false } })).status, 200);   // 使える リンクが あれば それを かえす
  h.db.prepare("UPDATE invites SET revoked_at = NULL WHERE owner_uid = 'A'").run();
});

test("招待ページ:ログインなしで 見える・名前は エスケープ・期限切れは 404・noindex", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "<b>x</b>");
  const { code } = await mk(h, "A");
  const r = await call(h, "GET", `/i/${code}`);
  const html = await r.text();
  assert.equal(r.status, 200); assert.match(r.headers.get("content-type")!, /text\/html/);
  assert.match(r.headers.get("x-robots-tag")!, /noindex/);
  assert.ok(html.includes("&lt;b&gt;x&lt;/b&gt;") && !html.includes("<b>x</b>"));
  assert.ok(html.includes(`lattag://i/${code}`) && html.includes("準備中"));                  // App Store の リンクは まだ
  assert.equal((await call(h, "GET", "/i/not-a-code")).status, 404);
  assert.equal((await call(h, "GET", `/i/${code}`, { now: new Date(Date.now() + 8 * 86_400_000) })).status, 404);
  h.env.APP_STORE_URL = "https://apps.apple.com/app/id1";
  assert.ok((await (await call(h, "GET", `/i/${code}`)).text()).includes("https://apps.apple.com/app/id1"));
});

test("apple-app-site-association:/i/* だけ(/t/* は 前の 版の ため まだ 入れない)・application/json・リダイレクトなし", async () => {
  const h = makeEnv();
  const r = await call(h, "GET", "/.well-known/apple-app-site-association");
  assert.equal(r.status, 200); assert.match(r.headers.get("content-type")!, /application\/json/);
  const j = await J(r);
  assert.deepEqual(j.applinks.details[0].appIDs, ["G79GN2S2U5.com.tatsukikitagawa.laternew2"]);
  assert.deepEqual(j.applinks.details[0].components.map((c: any) => c["/"]), ["/i/*"]);       // /t/ は ページ + lattag://t/ の ボタンで ひらく(古い 版でも 動く)
});

test("Trip の 招待ページ /t/<KEY>:ログインなしで 見える・アプリで 開く(lattag://t/)・KEY の 形が ちがえば 404・noindex・og", async () => {
  const h = makeEnv();
  for (const key of ["maple24", "hikari-2741", "sora-umi-kaze-2345"]) {
    const r = await call(h, "GET", `/t/${key}`);
    const html = await r.text();
    assert.equal(r.status, 200); assert.match(r.headers.get("content-type")!, /text\/html/);
    assert.match(r.headers.get("x-robots-tag")!, /noindex/);
    assert.ok(html.includes(`lattag://t/${key}`) && html.includes("準備中"));
    assert.match(html, new RegExp(`og:url" content="https://lattag\\.test/t/${key}"`));
    assert.match(html, /<meta property="og:image" content="https:\/\/lattag\.test\/og\/invite\.jpg">/);
    assert.ok(!html.includes("firebaseapp.com") && !html.includes("later-social"));
  }
  for (const bad of ["<script>", "abc", "MAPLE"]) assert.equal((await call(h, "GET", `/t/${encodeURIComponent(bad)}`)).status, 404);
  h.env.APP_STORE_URL = "https://apps.apple.com/app/id1";
  assert.ok((await (await call(h, "GET", "/t/maple24")).text()).includes("https://apps.apple.com/app/id1"));
});

test("招待ページの 回数 制限(IP ごと 1分 60回)", async () => {
  const h = makeEnv();
  // 時刻を 止める(本物の 時計だと 62回の 間に 1分の 区切りを またいで まれに 落ちる。ほかの テストと 並んで 遅い 時)
  const now = new Date("2026-12-01T03:00:10.000Z");
  let last = 0; for (let i = 0; i < 62; i++) last = (await call(h, "GET", "/i/aaaaaaaaaaaa", { now })).status;
  assert.equal(last, 429);
});

test("招待ページに og:image(1200×630)・og:url・twitter:card が ある。/og/invite.jpg は JPEG を 返す(ログインなし)", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user");
  const lk = await J(await call(h, "POST", "/v1/invites", { uid: "A", json: {} }));
  const code = String(lk.url).split("/").pop()!;
  for (const [path, status] of [[`/i/${code}`, 200], ["/i/zzzzzzzzzzzz", 404]] as const) {
    const r = await call(h, "GET", path); assert.equal(r.status, status);
    const t = await r.text();
    assert.match(t, /<meta property="og:image" content="https:\/\/lattag\.test\/og\/invite\.jpg">/);
    assert.match(t, /og:image:width" content="1200"/); assert.match(t, /og:image:height" content="630"/);
    assert.match(t, new RegExp(`og:url" content="https://lattag\\.test${path}"`)); assert.match(t, /twitter:card" content="summary_large_image"/);
  }
  const img = await call(h, "GET", "/og/invite.jpg");
  assert.equal(img.status, 200); assert.equal(img.headers.get("content-type"), "image/jpeg");
  const b = new Uint8Array(await img.arrayBuffer());
  assert.equal(b[0], 0xff); assert.equal(b[1], 0xd8); assert.ok(b.length > 10_000 && b.length < 400_000);        // JPEG の はじまり・大きさ
  // 1200×630(SOF0/2 の 高さ・幅)
  let w = 0, hh = 0; for (let i = 2; i < b.length - 9; ) { if (b[i] !== 0xff) { i++; continue; } const m = b[i + 1]; if (m === 0xc0 || m === 0xc2) { hh = (b[i + 5] << 8) | b[i + 6]; w = (b[i + 7] << 8) | b[i + 8]; break; } i += 2 + ((b[i + 2] << 8) | b[i + 3]); }
  assert.deepEqual([w, hh], [1200, 630]);
});

test("招待で 友だちに なった 時の 通知の 文:「〇〇がLattagに来ました。友だちになりました」(文字列表 ・ つめて書く)", async () => {
  const { PUSH_TEXT } = await import("../src/push.ts");
  assert.deepEqual(PUSH_TEXT.invite_accepted("ぼたん"), { title: "Lattag", body: "ぼたんがLattagに来ました。友だちになりました" });
});

// ---- v165b:リンクの 種類(direct / story) ----
test("種類:direct と story は べつの リンク・同じ 種類は 使いまわす・今までの リンクは direct", async () => {
  const h = makeEnv(); await signup(h, "A");
  const d = await mk(h, "A"), s = await mk(h, "A", { kind: "story" });
  assert.equal(d.kind, "direct"); assert.equal(s.kind, "story"); assert.notEqual(d.code, s.code);
  assert.equal((await mk(h, "A")).code, d.code); assert.equal((await mk(h, "A", { kind: "story" })).code, s.code);        // 種類ごとに 使いまわす
  assert.equal((await mk(h, "A", { kind: "bad" })).kind, "direct");                                                       // 知らない 種類は direct
  const s2 = await mk(h, "A", { kind: "story", regenerate: true });                                                       // story の 作りなおしは direct を 止めない
  assert.notEqual(s2.code, s.code); assert.equal((await mk(h, "A")).code, d.code);
  assert.equal(h.db.prepare("SELECT kind FROM invites WHERE code = ?").get(d.code)!.kind, "direct");                      // 列の 初期値は direct(今までの リンク)
  const pv = await J(await call(h, "GET", `/v1/invites/${d.code}`)); assert.equal(pv.kind, "direct");
});

test("story の リンク:ひらいても 友だちに ならず 申請に なる・招待した 側に 通知・承認で Friend・同じ 人の 2回目は 申請ずみ", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "あかり"); await signup(h, "B", "b_user", "ぼたん");
  const s = await mk(h, "A", { kind: "story" });
  assert.equal((await J(await call(h, "GET", `/v1/invites/${s.code}`))).kind, "story");
  const r = await acc(h, "B", s.code); assert.equal(r.status, 200); assert.deepEqual(await J(r), { status: "requested" });
  assert.ok(!areF(h, "A", "B"));                                                                                          // まだ Friend じゃない
  assert.deepEqual(h.pushes.at(-1), { to: "A", kind: "request", name: "ぼたん" });                                        // 「〇〇から申請が来ました」
  const inc = (await J(await call(h, "GET", "/v1/friend-requests?box=in", { uid: "A" }))).requests;
  assert.equal(inc.length, 1); assert.equal(inc[0].user.handle, "b_user");
  assert.deepEqual(await J(await acc(h, "B", s.code)), { status: "requested" }); assert.equal(h.pushes.length, 1);        // 2回目は 申請ずみ・通知は 1回
  assert.equal((await call(h, "POST", `/v1/friend-requests/${inc[0].id}/accept`, { uid: "A" })).status, 200);
  assert.ok(areF(h, "A", "B")); assert.equal(h.pushes.at(-1)?.kind, "accepted");                                          // 承認 → Friend・申請した 人に 通知
});

test("段階79:direct の リンクも 申請(承認 まで つながらない)・story で 相手が すでに 申請して いたら すぐ Friend", async () => {
  const h = makeEnv(); await signup(h, "A"); await signup(h, "B"); await signup(h, "C");
  const d = await mk(h, "A"); assert.deepEqual(await J(await acc(h, "B", d.code)), { status: "requested" }); assert.ok(!areF(h, "A", "B"));
  await call(h, "POST", "/v1/friend-requests", { uid: "C", json: { to_uid: "A" } });                                      // C(リンクの 持ち主)が 先に A へ 申請 していた
  const s = await mk(h, "C", { kind: "story" });
  assert.deepEqual(await J(await acc(h, "A", s.code)), { status: "friends" }); assert.ok(areF(h, "A", "C"));
});

test("story の リンクは 承認まで つながらない:申請中は カバー・ピンを 見せない・ことわられたら 同じ リンクで もどれない・作りなおした story も 申請制", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "あかり"); await signup(h, "B", "b_user", "ぼたん"); await signup(h, "C");
  h.db.prepare("INSERT INTO shots (id, owner_uid, client_shot_id, taken_at, taken_day, unlock_at, open_until, expires_at, full_key, tags_json, state, pinned_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)")
    .run("cov", "A", "client-cov", "2026-12-01T03:00:00.000Z", "2026-12-01", "2026-12-02T00:00:00.000Z", "2026-12-02T15:00:00.000Z", "2099-12-08T03:00:00.000Z", "full/cov.jpg", "[]", "posted", "2026-12-02T00:00:00.000Z");
  await call(h, "PATCH", "/v1/me", { uid: "A", json: { coverPhotoId: "cov" } });
  const s = await mk(h, "A", { kind: "story" });
  assert.deepEqual(await J(await acc(h, "B", s.code)), { status: "requested" });
  assert.ok(!areF(h, "A", "B"));
  const p = await J(await call(h, "GET", "/v1/users/A", { uid: "B" }));
  assert.equal(p.relation, "requested"); assert.equal(p.coverUrl, null); assert.equal(p.pins, null);           // 友だち前は 写真を 見せない
  const inc = (await J(await call(h, "GET", "/v1/friend-requests?box=in", { uid: "A" }))).requests;
  assert.equal((await call(h, "POST", `/v1/friend-requests/${inc[0].id}/decline`, { uid: "A" })).status, 200);
  assert.equal((await acc(h, "B", s.code)).status, 404); assert.ok(!areF(h, "A", "B"));                       // ことわられた あと 同じ リンクで 友だちに ならない
  const s2 = await mk(h, "A", { kind: "story", regenerate: true });
  assert.deepEqual(await J(await acc(h, "C", s2.code)), { status: "requested" }); assert.ok(!areF(h, "A", "C"));
  assert.equal((await acc(h, "C", s.code)).status, 404);                                                        // 作りなおす 前の story は 止まった
});

test("F-Z-13:招待ページの「App Store で 入手」は 押した 時に この 招待の リンクを コピーする(貼りつけ 1回で ひらく)・準備中の 時は コピーしない", async () => {
  const h = makeEnv(); await signup(h, "A", "a_user", "あ");
  const { code } = await mk(h, "A");
  const before = await (await call(h, "GET", `/i/${code}`)).text();
  assert.ok(!before.includes("data-copy") && !before.includes("lattagCopyThenGo"));
  h.env.APP_STORE_URL = "https://apps.apple.com/app/id1";
  const html = await (await call(h, "GET", `/i/${code}`)).text();
  assert.ok(html.includes(`data-copy="${h.env.INVITE_ORIGIN}/i/${code}"`));
  assert.ok(html.includes("onclick=\"return lattagCopyThenGo(this)\"") && html.includes("function lattagCopyThenGo"));
  assert.ok(html.includes("入れたら、このリンクをもう一度押してね"));
});
