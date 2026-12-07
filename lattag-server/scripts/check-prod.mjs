// 本番(production)を デプロイする 前の 点検。wrangler.toml の [env.production] に dev の 値が まざって いない か 見る。
import { readFileSync, existsSync } from "node:fs";

const toml = readFileSync(new URL("../wrangler.toml", import.meta.url), "utf8");
const start = toml.indexOf("[env.production]");
if (start < 0) { console.error("✖ [env.production] が ない"); process.exit(1); }
const prod = toml.slice(start).split("\n").map((l) => l.replace(/\s+#.*$/, "")).filter((l) => !l.trim().startsWith("#")).join("\n");
const dev = toml.slice(toml.indexOf("[env.dev]"), start);
const devId = (dev.match(/database_id\s*=\s*"([^"]+)"/) ?? [])[1];

const bad = [];
const must = (cond, msg) => { if (!cond) bad.push(msg); };
must(/ENV\s*=\s*"production"/.test(prod), 'ENV が "production" で ない');
must(/APNS_ENVIRONMENT\s*=\s*"production"/.test(prod), 'APNS_ENVIRONMENT が "production" で ない');
must(!/PROD_DATABASE_ID_HERE/.test(prod), "D1 の database_id が 仮の まま(`wrangler d1 create lattag-prod` の ID を 入れる)");
must(!devId || !prod.includes(devId), "dev の D1 の ID が production に まざって いる");
must(!/lattag-dev|lattag-media-dev|lattag-api-dev/.test(prod), "dev の 名前(lattag-dev / lattag-media-dev / lattag-api-dev)が production に まざって いる");
must(/database_name\s*=\s*"lattag-prod"/.test(prod), "D1 の 名前が lattag-prod で ない");
must(/bucket_name\s*=\s*"lattag-media-prod"/.test(prod), "R2 の バケットが lattag-media-prod で ない");
must(/name\s*=\s*"lattag-api"\s*\n/.test(prod), 'Worker の 名前が "lattag-api" で ない');
must(!/X-Debug-Now|DEBUG_NOW|DEV_UID/i.test(prod), "dev 用の 設定が production に ある");
const origins = [...prod.matchAll(/(API_ORIGIN|INVITE_ORIGIN)\s*=\s*"([^"]+)"/g)];
must(origins.length === 2, "API_ORIGIN / INVITE_ORIGIN が ない");
for (const [, k, v] of origins) must(v.startsWith("https://") && !v.includes("-dev"), `${k} が https で ない か dev の アドレス: ${v}`);

// LP(site/)は production だけ。dev には 入れない・予約パスの 名前の ものを site/ に 置かない
must(/\[env\.production\.assets\]\s*\n\s*directory\s*=\s*"\.\/site"/.test(prod), "production に [env.production.assets](directory = \"./site\")が ない");
must(/run_worker_first\s*=\s*true/.test(prod), "run_worker_first = true が ない(AASA・招待より 先に 静的ファイルが 返る おそれ)");
must(/binding\s*=\s*"ASSETS"/.test(prod), 'assets の binding が "ASSETS" で ない');
must(!/\[env\.dev\.assets\]/.test(dev), "dev に assets が ある(dev には 入れない)");
for (const f of ["index.html", "privacy.html", "terms.html", "404.html"]) must(existsSync(new URL(`../site/${f}`, import.meta.url)), `site/${f} が ない`);
for (const r of ["i", "t", "v1", "v2", "m", "og", "admin", ".well-known", "health", "apple-app-site-association"]) must(!existsSync(new URL(`../site/${r}`, import.meta.url)), `site/${r} は 予約パス(Worker が 返す)`);

if (bad.length) { console.error("✖ 本番の 点検に 失敗:"); for (const b of bad) console.error("  - " + b); process.exit(1); }
console.log("✔ wrangler.toml の production の 点検 OK");
console.log("  ↳ deploy の 前に `npx wrangler d1 migrations list DB --env production --remote` で 未適用の migration が 0 か 確かめる(列が 無いと 500。docs/production.md の 段階52)");
