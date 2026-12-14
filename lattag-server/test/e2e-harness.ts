// 通しテスト(e2e-*.test.ts)の 共通の 部品:本物の Worker を ローカルで 動かして、アプリと 同じ ヘッダーで 呼ぶ。
// ・`wrangler dev --env dev --local`。D1 は `wrangler d1 migrations apply --local` で migrations を 全部 当てた
//   使い捨ての 置き場(--persist-to)、R2 も ローカル。本番 ・ dev の workers.dev には 一切 つながない(起動の あとに 確かめる)
// ・本人は ENV dev / test だけで 効く X-Dev-Uid(+ X-Admin-Token)、時刻は X-Debug-Now
// ・返事を `LaterTests/Fixtures/e2e/e2e_<name>.json` に 書き出す(日付は 2026-12-01 起点に ずらし、ID ・ 署名は 決まった 値に 置きかえる)
// 1つの テストファイルが 1つ 作る(ファイルごとに 別の ポート ・ 別の 置き場 なので、node --test が 並べて 動かしても ぶつからない)
import assert from "node:assert/strict";
import { spawn, execFile, type ChildProcess } from "node:child_process";
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

// workers-types の URL と node の URL の 型が ちがう ので、ファイルの 場所は 文字列で 持つ(harness.ts と 同じく as any)
export const here = (p: string) => fileURLToPath(new URL(p, import.meta.url) as any);
const ROOT = here("..");
const WRANGLER = join(ROOT, "node_modules", ".bin", "wrangler");
export const FIXTURES = here("../../LaterTests/Fixtures/e2e/");
export const ADMIN = "adm_e2e_local_only";
export const TZ = "Asia/Tokyo";
export const FIXED_DAY = "2026-12-01";

const UUID_RE = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/g;
export const b64u = (s: string) => Buffer.from(s, "utf8").toString("base64url");

/** APP1(Exif / XMP)を 取りのぞく(アプリの ShotImagePrep が 焼きなおして メタデータを 落とすのと 同じ 結果) */
export function stripApp1(b: Uint8Array): Uint8Array {
  const out: number[] = [0xff, 0xd8];
  let i = 2;
  while (i + 4 <= b.length && b[i] === 0xff) {
    const marker = b[i + 1];
    if (marker === 0xda) break;                                                       // ここから 画像データ
    const len = (b[i + 2] << 8) | b[i + 3];
    if (marker !== 0xe1) for (let k = i; k < i + 2 + len; k++) out.push(b[k]);
    i += 2 + len;
  }
  for (let k = i; k < b.length; k++) out.push(b[k]);
  return new Uint8Array(out);
}

async function freePort(): Promise<number> {
  return await new Promise((res, rej) => { const s = createServer(); s.once("error", rej); s.listen(0, "127.0.0.1", () => { const p = (s.address() as any).port; s.close(() => res(p)); }); });
}

export interface CallOpts { now: Date; json?: unknown; raw?: Uint8Array; type?: string }

/** ローカルの Worker 1つ と、それを 呼ぶ 道具 */
export class LocalWorker {
  base = "";
  log = "";
  private proc: ChildProcess | null = null;
  private persist = "";
  private uuidMap = new Map<string, string>();
  private normalize: (v: unknown) => unknown = (v) => v;
  readonly written: string[] = [];

  async start() {
    this.persist = mkdtempSync(join(tmpdir(), "lattag-e2e-"));
    const env = { ...process.env, WRANGLER_SEND_METRICS: "false", NO_COLOR: "1" };
    // migrations を 全部(ローカルの D1 だけ。--local を 必ず つける)
    const m = await promisify(execFile)(WRANGLER, ["d1", "migrations", "apply", "lattag-dev", "--local", "--env", "dev", "--persist-to", this.persist], { cwd: ROOT, env, maxBuffer: 4 << 20 });
    assert.match(m.stdout, /Executing on local database/, "migrations が ローカルに 当たって いない");
    assert.doesNotMatch(m.stdout + m.stderr, /--remote\b.*Executing|Executing on remote/i);
    const port = await freePort(), inspector = await freePort();
    this.base = `http://127.0.0.1:${port}`;
    const proc = spawn(WRANGLER, ["dev", "--env", "dev", "--local", "--ip", "127.0.0.1", "--port", String(port), "--inspector-port", String(inspector),
      "--persist-to", this.persist, "--test-scheduled", "--show-interactive-dev-session=false",
      "--var", `ADMIN_TOKEN:${ADMIN}`, "--var", "MEDIA_SIGNING_SECRET:e2e_local_secret", "--var", `API_ORIGIN:${this.base}`, "--var", `INVITE_ORIGIN:${this.base}`],
      { cwd: ROOT, env, stdio: ["ignore", "pipe", "pipe"] });
    this.proc = proc;
    proc.stdout!.on("data", (d) => { this.log += String(d); });
    proc.stderr!.on("data", (d) => { this.log += String(d); });
    for (let i = 0; i < 120; i++) {
      try { const r = await fetch(`${this.base}/health`); if (r.ok) break; } catch { /* まだ */ }
      if (proc.exitCode !== null) throw new Error("wrangler dev が 止まった\n" + this.log.slice(-2000));
      await new Promise((r) => setTimeout(r, 250));
    }
    // つながって いる 先が ローカルだけ である こと(remote の 束縛が 1つでも あれば 止める)
    assert.match(this.log, /env\.DB \(lattag-dev\)\s+D1 Database\s+local/);
    assert.match(this.log, /env\.MEDIA \(lattag-media-dev\)\s+R2 Bucket\s+local/);
    assert.doesNotMatch(this.log, /\s(remote)\s*$/m, "remote の 束縛が ある");
  }

  stop() {
    if (this.proc && this.proc.exitCode === null) this.proc.kill("SIGTERM");
    this.proc = null;
    if (this.persist) rmSync(this.persist, { recursive: true, force: true });
  }

  // ---- 呼び出し(アプリと 同じ ヘッダー)----
  async api(uid: string | null, method: string, path: string, o: CallOpts) {
    const headers: Record<string, string> = { "x-debug-now": o.now.toISOString() };
    if (uid) { headers["x-admin-token"] = ADMIN; headers["x-dev-uid"] = uid; }
    let body: BodyInit | undefined;
    if (o.json !== undefined) { headers["content-type"] = "application/json"; body = JSON.stringify(o.json); }
    if (o.raw) { headers["content-type"] = o.type ?? "image/jpeg"; body = o.raw as unknown as BodyInit; }
    return await fetch(this.base + path, { method, headers, body });
  }
  async json(uid: string, method: string, path: string, o: CallOpts, status = 200): Promise<any> {
    const r = await this.api(uid, method, path, o);
    const text = await r.text();
    assert.equal(r.status, status, `${method} ${path} → ${r.status} ${text.slice(0, 200)}`);
    return text ? JSON.parse(text) : null;
  }
  /** 段階79:招待リンクで つながる(リンクも 申請制):guest が ひらいて 申請 → owner が 承認 → Friend */
  async inviteFriend(owner: string, guest: string, code: string, now: Date): Promise<void> {
    assert.deepEqual(await this.json(guest, "POST", `/v1/invites/${code}/accept`, { now, json: {} }), { status: "requested" }, "リンクは 申請");
    const inbox = await this.json(owner, "GET", "/v1/friend-requests?box=in", { now });
    const req = inbox.requests.find((r: any) => r.user.uid === guest);
    assert.ok(req, "招待した 人の 申請の 一覧に 出る");
    assert.deepEqual(await this.json(owner, "POST", `/v1/friend-requests/${req.id}/accept`, { now, json: {} }), { status: "friends" });
  }
  /** 署名つき URL の 画像(ログイン なし ・ 時刻は その時点)。ローカルの Worker 以外は 取りに 行かない */
  async media(url: string, now: Date): Promise<{ status: number; bytes: Uint8Array }> {
    assert.ok(url.startsWith(this.base + "/m/"), `ローカル 以外の URL: ${url.slice(0, 40)}`);
    const r = await fetch(url, { headers: { "x-debug-now": now.toISOString() } });
    return { status: r.status, bytes: new Uint8Array(await r.arrayBuffer()) };
  }
  /** R2(ローカル)の 中身を 直接 見る(wrangler dev の ローカル エクスプローラー) */
  async r2Keys(prefix: string): Promise<string[]> {
    const r = await fetch(`${this.base}/cdn-cgi/local/explorer/api/r2/buckets/lattag-media-dev/objects?prefix=${encodeURIComponent(prefix)}`);
    assert.equal(r.status, 200);
    const j: any = await r.json();
    const list = j.result?.objects ?? j.result ?? [];
    return list.map((o: any) => o.key as string).filter((k: string) => k.startsWith(prefix));
  }
  async r2Get(key: string): Promise<Uint8Array | null> {
    const r = await fetch(`${this.base}/cdn-cgi/local/explorer/api/r2/buckets/lattag-media-dev/objects/${encodeURIComponent(key)}`);
    return r.status === 200 ? new Uint8Array(await r.arrayBuffer()) : null;
  }
  /** 本物の scheduled(cron)を ローカルで 起こす */
  async scheduled(cron: string) { return await fetch(`${this.base}/__scheduled?cron=${encodeURIComponent(cron)}`); }

  // ---- 書き出し(決まった 値に ならす)----
  private placeholder = (u: string) => { if (!this.uuidMap.has(u)) this.uuidMap.set(u, `00000000-0000-4000-8000-${String(this.uuidMap.size + 1).padStart(12, "0")}`); return this.uuidMap.get(u)!; };
  /** 物語の 日(storyDay)を FIXED_DAY に ずらす。URL の 署名 ・ ポート ・ UUID も 決まった 値に */
  normalizeFrom(storyDay: string) {
    const base = this.base;
    const shift = Date.parse(`${FIXED_DAY}T00:00:00Z`) - Date.parse(`${storyDay}T00:00:00Z`);
    const isoShift = (s: string) => new Date(Date.parse(s) + shift).toISOString();
    this.normalize = (value: unknown): unknown => {
      let s = JSON.stringify(value, null, 2);
      s = s.replace(new RegExp(`${base.replace(/[.:/]/g, "\\$&")}/m/([A-Za-z0-9_-]+)\\?e=(\\d+)&s=[A-Za-z0-9_-]+`, "g"), (_m, k: string, e: string) => {
        const key = Buffer.from(k, "base64url").toString("utf8").replace(UUID_RE, this.placeholder);
        return `https://api.lattag.test/m/${b64u(key)}?e=${Number(e) + shift / 1000}&s=signature`;
      });
      s = s.split(base).join("https://api.lattag.test");
      s = s.replace(/\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z/g, isoShift);
      s = s.replace(/"(\d{4}-\d{2}-\d{2})"/g, (_m, d: string) => `"${new Date(Date.parse(`${d}T00:00:00Z`) + shift).toISOString().slice(0, 10)}"`);
      s = s.replace(UUID_RE, this.placeholder);
      return JSON.parse(s);
    };
  }
  /** 返事を ならして 書き出す(アプリ側の テストが 読む) */
  fixture(name: string, value: unknown) {
    mkdirSync(FIXTURES, { recursive: true });
    writeFileSync(join(FIXTURES, `e2e_${name}.json`), JSON.stringify(this.normalize(value), null, 2) + "\n");
    this.written.push(name);
  }
}
