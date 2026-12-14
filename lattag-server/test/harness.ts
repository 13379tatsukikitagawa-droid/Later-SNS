import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { createApp } from "../src/app.ts";
import { at } from "../src/clock.ts";
import { setNightHold, setPushSink } from "../src/push.ts";
import { setMomentFeatures } from "../src/moment.ts";
import type { Env } from "../src/types.ts";

export function makeEnv(envName: "test" | "production" | "unset" = "test") {
  const db = new DatabaseSync(":memory:");
  for (const f of ["0001_init.sql", "0002_trip_invites.sql", "0003_invites.sql", "0004_handle_changed.sql", "0005_cover.sql", "0006_invite_kind.sql", "0007_notif_prefs.sql", "0008_shot_video.sql", "0009_public_accounts.sql", "0010_safety_support.sql", "0011_suggestion_dismiss.sql", "0012_trip_friend_invites.sql", "0013_dm_images.sql", "0014_name_search.sql", "0015_post_social.sql", "0016_friend_post_pref.sql", "0017_dm_unsend.sql", "0018_teasers.sql", "0019_cover_upload.sql", "0020_shot_caption.sql", "0021_post_decos.sql", "0022_active_day.sql", "0023_same_minute_prompt.sql"]) db.exec(String(readFileSync(new URL(`../migrations/${f}`, import.meta.url) as any, { encoding: "utf8" })));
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
  const store = new Map<string, Uint8Array>();
  const types = new Map<string, string>();          // R2 の httpMetadata.contentType
  const MEDIA: any = {
    put: async (k: string, v: Uint8Array, o?: { httpMetadata?: { contentType?: string } }) => { store.set(k, new Uint8Array(v)); if (o?.httpMetadata?.contentType) types.set(k, o.httpMetadata.contentType); else types.delete(k); },
    get: async (k: string, o?: { range?: { offset: number; length: number } }) => {
      if (!store.has(k)) return null;
      const all = store.get(k)!;
      return { body: o?.range ? all.slice(o.range.offset, o.range.offset + o.range.length) : all, size: all.length };
    },
    head: async (k: string) => (store.has(k) ? { key: k, size: store.get(k)!.length, httpMetadata: types.has(k) ? { contentType: types.get(k) } : {} } : null),
    delete: async (k: string | string[]) => { for (const x of Array.isArray(k) ? k : [k]) store.delete(x); },
    list: async ({ prefix }: { prefix: string }) => ({ objects: [...store.keys()].filter((x) => x.startsWith(prefix)).map((key) => ({ key })), truncated: false }),
  };
  // D1 の batch:1つの トランザクション(1つでも 失敗したら 全部 もどす)
  const batch = async (stmts: { run: () => Promise<any> }[]) => {
    db.exec("BEGIN");
    try { const out = []; for (const s of stmts) out.push(await s.run()); db.exec("COMMIT"); return out; }
    catch (e) { db.exec("ROLLBACK"); throw e; }
  };
  const env = { DB: { prepare: prep, batch } as any, MEDIA, ENV: envName === "unset" ? undefined : envName, FIREBASE_PROJECT_ID: "p", APNS_BUNDLE_ID: "x", MEDIA_SIGNING_SECRET: "secret", ADMIN_TOKEN: "adm",
    API_ORIGIN: "https://api.test", INVITE_ORIGIN: "https://lattag.test" } as unknown as Env;
  const pushes: { to: string; kind: string; name: string }[] = [];
  setPushSink((to, kind, name) => pushes.push({ to, kind, name }));
  setMomentFeatures(false);                         // S118L:Same Minute の 印 ・ Sync ・ 10分の 間の 投稿通知の 止め も 本物の 時計で ゆれるので 切る。moment の テストだけ オン
  setNightHold(false);                              // 夜の ため(段階52)は 本物の 時計で 動く 古い テストを 夜中に 落とすので 切る。night-push の テストだけ オン
  return { db, env, store, pushes, app: createApp(async (t) => (t.startsWith("tok_") ? t.slice(4) : null)) };
}
export type H = ReturnType<typeof makeEnv>;

/** 日本時間の「day の hh:mm」 */
export const jst = (day: string, hhmm: string) => at(day, hhmm, "Asia/Tokyo");

export async function call(h: H, method: string, path: string, o: { uid?: string; json?: any; raw?: Uint8Array; type?: string; now?: Date; headers?: Record<string, string> } = {}) {
  const headers: Record<string, string> = { ...(o.headers ?? {}) };
  if (o.uid) headers.authorization = `Bearer tok_${o.uid}`;
  if (o.now) headers["x-debug-now"] = o.now.toISOString();
  let bodyInit: any;
  if (o.json !== undefined) { headers["content-type"] = "application/json"; bodyInit = JSON.stringify(o.json); }
  if (o.raw) { headers["content-type"] = o.type ?? "image/jpeg"; bodyInit = o.raw; }
  return h.app.fetch(new Request("https://api.test" + path, { method, headers, body: bodyInit }), h.env);
}
export const J = async (r: Response) => (await r.json()) as any;

export async function signup(h: H, uid: string, handle = `${uid.toLowerCase()}_user`, name = uid) {
  const r = await call(h, "POST", "/v1/me", { uid, json: { handle, display_name: name, tags: [], terms_version: "2026-12-01" } });
  if (r.status !== 201) throw new Error("signup failed " + r.status);
}
export function befriend(h: H, a: string, b: string, when = "2026-09-01T00:00:00.000Z") {
  const [x, y] = a < b ? [a, b] : [b, a];
  h.db.prepare("INSERT INTO friendships (uid_a, uid_b, created_at) VALUES (?, ?, ?)").run(x, y, when);
}

export const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x04, 0x00, 0x00, 0xff, 0xd9]);
export const JPEG_EXIF = new Uint8Array([0xff, 0xd8, 0xff, 0xe1, 0x00, 0x0a, 0x45, 0x78, 0x69, 0x66, 0x00, 0x00, 0x00, 0x00, 0xff, 0xd9]);

/** 撮って 写真・ぼかしまで 送る */
export async function shoot(h: H, uid: string, n: number, now: Date, tags: string[] = ["帰り道"]) {
  const r = await call(h, "POST", "/v1/shots", { uid, now, json: { client_shot_id: `${uid}-shot-${n}-${now.getTime()}`, tags, place_label: "目黒区" } });
  const j = await J(r);
  if (r.status !== 201) return { status: r.status, ...j };
  await call(h, "PUT", `/v1/shots/${j.shot_id}/full`, { uid, now, raw: JPEG });
  await call(h, "PUT", `/v1/shots/${j.shot_id}/blur`, { uid, now, raw: JPEG });
  return { status: 201, id: j.shot_id as string, unlock_at: j.unlock_at as string };
}
