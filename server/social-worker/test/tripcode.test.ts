import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { CODE_TAIL_ALPHABET, GRACE_MS, IP_LIMIT, SEAT_LIMIT, USER_LIMIT, WINDOW_MS, cleanDest, codeExpiry, formatCode, handleTripCode, newTail, normalizeCode } from "../src/tripcode.ts";

// D1 の かわりに node:sqlite(同じ SQL)
function makeDB() {
  const db = new DatabaseSync(":memory:");
  db.exec(readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
  const prep = (sql: string) => {
    let args: any[] = [];
    const o: any = {
      bind: (...a: any[]) => { args = a; return o; },
      first: async () => (db.prepare(sql).get(...args) as any) ?? null,
      all: async () => ({ results: db.prepare(sql).all(...args) }),
      run: async () => { const r = db.prepare(sql).run(...args); return { meta: { changes: Number(r.changes) } }; },
    };
    return o;
  };
  return { db, env: { DB: { prepare: prep } as any } };
}
const TRIP = "11111111-2222-3333-4444-555555555555";
const TRIP2 = "aaaaaaaa-2222-3333-4444-555555555555";
const call = async (env: any, path: string, body: any, uid = "uidA", now = 1_000_000_000_000, ip = "1.1.1.1") =>
  handleTripCode(new Request("https://w.test" + path, { method: "POST", headers: { "cf-connecting-ip": ip } }), new URL("https://w.test" + path), uid, body, env, now) as Promise<Response>;
const base = { tripId: TRIP, key: "maple24", groupName: "大阪", dates: "11/25〜11/27", dest: "OSA", endsAt: 1_000_000_000_000 + 3 * 86_400_000 };

test("code shape: dest 3 + tail 4, tail never has 0 O 1 I L", () => {
  assert.ok(!/[01OIL]/.test(CODE_TAIL_ALPHABET));
  for (let i = 0; i < 2000; i++) assert.match(newTail(), /^[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{4}$/);
  assert.equal(cleanDest("osa"), "OSA"); assert.equal(cleanDest("大阪"), "TRP"); assert.equal(cleanDest("OSAKA"), "TRP");
  assert.equal(formatCode("OSA7Q2K"), "OSA-7Q2K");
});
test("normalize: lowercase / no hyphen / spaces / full-width all pass; bad ones fail", () => {
  for (const s of ["OSA-7Q2K", "osa7q2k", "osa 7q2k", "ＯＳＡ－７Ｑ２Ｋ", " OSA–7Q2K "]) assert.equal(normalizeCode(s), "OSA7Q2K", s);
  for (const s of ["", "OSA-7Q2", "OSA-7Q2KK", "OSA-0Q2K", "OSA-IQ2K", "OSA-LQ2K", "12A-7Q2K", "meadow95"]) assert.equal(normalizeCode(s), null, s);
});
test("expiry: trip end + 1 day; default 14 days; capped", () => {
  const n = 1000;
  assert.equal(codeExpiry(n, n + 5000), n + 5000 + GRACE_MS);
  assert.equal(codeExpiry(n, undefined), n + 14 * 86_400_000 + GRACE_MS);
  assert.equal(codeExpiry(n, n + 999 * 86_400_000), n + 120 * 86_400_000 + GRACE_MS);
});

test("create returns a code; same trip gets the same code again; resolve gives the link + card", async () => {
  const { db, env } = makeDB();
  db.prepare("INSERT INTO users (uid, handle, name, updated_at) VALUES ('uidA','rena','れな',1)").run();
  const r = await call(env, "/v2/trip-code", { ...base, action: "create", members: 3 });
  assert.equal(r.status, 200);
  const { code } = await r.json() as any;
  assert.match(code, /^OSA-[A-Z2-9]{4}$/);
  const again = await (await call(env, "/v2/trip-code", { ...base, action: "create" })).json() as any;
  assert.equal(again.code, code);
  const res = await call(env, "/v2/trip-code/resolve", { code: code.toLowerCase().replace("-", "") }, "uidB");
  assert.equal(res.status, 200);
  const j = await res.json() as any;
  assert.match(j.link, /^https:\/\/w\.test\/t\/[A-Za-z0-9]{12}$/);
  assert.equal(j.groupName, "大阪"); assert.equal(j.dates, "11/25〜11/27"); assert.equal(j.fromName, "れな"); assert.equal(j.members, 3);
  // 返った リンクは 今の /v1/trip-links/<token> の 行と 同じ(KEY を 引ける)
  const link = db.prepare("SELECT key, expires_at FROM trip_links WHERE token = ?").get(j.token) as any;
  assert.equal(link.key, "maple24");
  // もう一度 引くと 同じ リンク(増えない)
  const j2 = await (await call(env, "/v2/trip-code/resolve", { code }, "uidB")).json() as any;
  assert.equal(j2.token, j.token);
  assert.equal((db.prepare("SELECT COUNT(*) n FROM trip_links").get() as any).n, 1);
});
test("codes never collide among live trips", async () => {
  const { db, env } = makeDB();
  const seen = new Set<string>();
  for (let i = 0; i < 300; i++) {
    const id = `00000000-0000-0000-0000-${String(i).padStart(12, "0")}`;
    const j = await (await call(env, "/v2/trip-code", { ...base, tripId: id, action: "create" }, `u${i}`, 1_000_000_000_000 + i)).json() as any;
    assert.ok(!seen.has(j.code)); seen.add(j.code);
  }
  assert.equal((db.prepare("SELECT COUNT(DISTINCT code) n FROM trip_codes").get() as any).n, 300);
});
test("collision: a taken code is retried with a new tail", async () => {
  const { db, env } = makeDB();
  const real = crypto.getRandomValues.bind(crypto); let calls = 0;
  // 先に 全部 同じ 乱数で 1つ 作り、2つめは 重なる → 引きなおして 別の コード
  (crypto as any).getRandomValues = (a: Uint8Array) => { calls++; if (calls <= 2) { a.fill(7); return a; } return real(a); };
  try {
    const a = await (await call(env, "/v2/trip-code", { ...base, action: "create" }, "uidA", 1_000_000_000_000, "9.9.9.1")).json() as any;
    calls = 0;
    const b = await (await call(env, "/v2/trip-code", { ...base, tripId: TRIP2, action: "create" }, "uidC", 1_000_000_000_000, "9.9.9.2")).json() as any;
    assert.notEqual(a.code, b.code);
  } finally { (crypto as any).getRandomValues = real; }
  assert.equal((db.prepare("SELECT COUNT(*) n FROM trip_codes").get() as any).n, 2);
});
test("regenerate: old code stops, new one works", async () => {
  const { env } = makeDB();
  const a = await (await call(env, "/v2/trip-code", { ...base, action: "create" })).json() as any;
  const b = await (await call(env, "/v2/trip-code", { ...base, action: "regenerate" })).json() as any;
  assert.notEqual(a.code, b.code);
  assert.equal((await call(env, "/v2/trip-code/resolve", { code: a.code }, "uidB")).status, 404);
  assert.equal((await call(env, "/v2/trip-code/resolve", { code: b.code }, "uidB")).status, 200);
});
test("revoke: same 404 as an unknown code; create does not bring it back; regenerate does", async () => {
  const { env } = makeDB();
  const a = await (await call(env, "/v2/trip-code", { ...base, action: "create" })).json() as any;
  const rv = await (await call(env, "/v2/trip-code", { ...base, action: "revoke" })).json() as any;
  assert.equal(rv.code, null);
  const stopped = await call(env, "/v2/trip-code/resolve", { code: a.code }, "uidB");
  const unknown = await call(env, "/v2/trip-code/resolve", { code: "ZZZ-2222" }, "uidB");
  assert.equal(stopped.status, 404); assert.equal(unknown.status, 404);
  assert.equal(await stopped.text(), await unknown.text());
  assert.equal(((await (await call(env, "/v2/trip-code", { ...base, action: "create" })).json()) as any).code, null);
  const c = await (await call(env, "/v2/trip-code", { ...base, action: "regenerate" })).json() as any;
  assert.match(c.code, /^OSA-/);
});
test("full trip (8 seats) looks exactly like not found", async () => {
  const { db, env } = makeDB();
  const a = await (await call(env, "/v2/trip-code", { ...base, action: "create" })).json() as any;
  for (let i = 0; i < SEAT_LIMIT - 1; i++) db.prepare("INSERT INTO trip_members (trip_id, uid, joined_at) VALUES (?,?,1)").run(TRIP, `m${i}`);
  assert.equal((await call(env, "/v2/trip-code/resolve", { code: a.code }, "uidB")).status, 200);
  db.prepare("INSERT INTO trip_members (trip_id, uid, joined_at) VALUES (?,?,1)").run(TRIP, "m7");
  const full = await call(env, "/v2/trip-code/resolve", { code: a.code }, "uidB", 1_000_000_000_000, "2.2.2.2");
  const unknown = await call(env, "/v2/trip-code/resolve", { code: "ZZZ-2222" }, "uidB", 1_000_000_000_000, "2.2.2.2");
  assert.equal(full.status, 404); assert.equal(await full.text(), await unknown.text());
});
test("TTL: expired the day after the trip ends; cron-style delete removes the row", async () => {
  const { db, env } = makeDB();
  const now = 1_000_000_000_000;
  const a = await (await call(env, "/v2/trip-code", { ...base, action: "create", endsAt: now + 86_400_000 }, "uidA", now)).json() as any;
  assert.equal((await call(env, "/v2/trip-code/resolve", { code: a.code }, "uidB", now + 86_400_000, "3.3.3.3")).status, 200);       // 終わりの 日
  assert.equal((await call(env, "/v2/trip-code/resolve", { code: a.code }, "uidB", now + 2 * 86_400_000 - 1, "3.3.3.3")).status, 200);
  assert.equal((await call(env, "/v2/trip-code/resolve", { code: a.code }, "uidB", now + 2 * 86_400_000 + 1, "3.3.3.3")).status, 404); // 次の 日が すぎた
  db.prepare("DELETE FROM trip_codes WHERE expires_at < ?").run(now + 3 * 86_400_000);
  assert.equal((db.prepare("SELECT COUNT(*) n FROM trip_codes").get() as any).n, 0);
});
test("rate limit: 10 per user per 10 min → 429; window resets; per-IP cap too; manage is limited too", async () => {
  const { env } = makeDB();
  const now = 5 * WINDOW_MS;
  for (let i = 0; i < USER_LIMIT; i++) assert.equal((await call(env, "/v2/trip-code/resolve", { code: "ZZZ-2222" }, "uidB", now, `10.0.0.${i}`)).status, 404);
  assert.equal((await call(env, "/v2/trip-code/resolve", { code: "ZZZ-2222" }, "uidB", now, "10.0.1.1")).status, 429);
  assert.equal((await call(env, "/v2/trip-code/resolve", { code: "ZZZ-2222" }, "uidB", now + WINDOW_MS, "10.0.1.1")).status, 404);
  // IP の 上限(ユーザーを かえても 同じ IP は 止まる)
  for (let i = 0; i < IP_LIMIT; i++) await call(env, "/v2/trip-code/resolve", { code: "ZZZ-2222" }, `user${i}`, now, "8.8.8.8");
  assert.equal((await call(env, "/v2/trip-code/resolve", { code: "ZZZ-2222" }, "fresh", now, "8.8.8.8")).status, 429);
  for (let i = 0; i < USER_LIMIT; i++) await call(env, "/v2/trip-code", { ...base, action: "create" }, "mgr", now);
  assert.equal((await call(env, "/v2/trip-code", { ...base, action: "create" }, "mgr", now)).status, 429);
});
test("only the maker can change a trip's code; bad input is rejected", async () => {
  const { env } = makeDB();
  await call(env, "/v2/trip-code", { ...base, action: "create" }, "uidA");
  assert.equal((await call(env, "/v2/trip-code", { ...base, action: "revoke" }, "uidEvil")).status, 403);
  assert.equal((await call(env, "/v2/trip-code", { ...base, action: "create", tripId: "nope" }, "uidA")).status, 400);
  assert.equal((await call(env, "/v2/trip-code", { ...base, action: "create", key: "" }, "uidA", 1_000_000_000_000, "4.4.4.4")).status, 400);
  assert.equal((await call(env, "/v2/trip-code", { ...base, action: "zzz" }, "uidA", 1_000_000_000_000, "4.4.4.4")).status, 400);
  assert.equal(await handleTripCode(new Request("https://w.test/v1/me", { method: "POST" }), new URL("https://w.test/v1/me"), "u", {}, env), null); // /v1 は さわらない
});
test("logs carry only uid and code (no names, no key)", async () => {
  const { env } = makeDB();
  const logs: string[] = []; const orig = console.log; console.log = (s: any) => { logs.push(String(s)); };
  try {
    const a = await (await call(env, "/v2/trip-code", { ...base, groupName: "ひみつの名前", action: "create" })).json() as any;
    await call(env, "/v2/trip-code/resolve", { code: a.code }, "uidB");
  } finally { console.log = orig; }
  const all = logs.join("\n");
  assert.ok(all.includes("uidA") && all.includes("OSA"));
  assert.ok(!all.includes("ひみつ") && !all.includes("maple24"));
});

// ---- 今の ルートは 前と 同じ 返事(足しただけ) ----
test("existing routes answer exactly as before", async () => {
  const { env } = makeDB();
  const mod = await import("../src/index.ts");
  const w = mod.default as any;
  const get = (p: string, init?: RequestInit) => w.fetch(new Request("https://w.test" + p, init), { ...env, FIREBASE_PROJECT_ID: "x", STORE_URL: "" }, { waitUntil() {} });
  const h = await get("/health"); assert.equal(await h.text(), "ok");
  const nf = await get("/v1/trip-links/abcdefghijkl"); assert.equal(nf.status, 404); assert.deepEqual(await nf.json(), { error: "expired" });
  const page = await get("/t/abcdefghijkl"); assert.equal(page.status, 200); assert.ok((await page.text()).includes("リンクの 期限が"));
  const un = await get("/v1/trip-links", { method: "POST", body: "{}" }); assert.equal(un.status, 401);
  const un2 = await get("/v2/trip-code", { method: "POST", body: "{}" }); assert.equal(un2.status, 401);    // 新しい 経路も 同じ 認証
  const aasa = await get("/.well-known/apple-app-site-association"); assert.deepEqual(JSON.parse(await aasa.text()).applinks.details[0].components.map((x: any) => x["/"]), ["/u/*", "/t/*", "/g/*"]);
});
