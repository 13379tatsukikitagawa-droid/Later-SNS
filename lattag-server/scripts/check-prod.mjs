// 本番(production)を デプロイする 前の 点検。wrangler.toml の [env.production] に dev の 値が まざって いない か 見る。
import { readFileSync } from "node:fs";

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

if (bad.length) { console.error("✖ 本番の 点検に 失敗:"); for (const b of bad) console.error("  - " + b); process.exit(1); }
console.log("✔ wrangler.toml の production の 点検 OK");
