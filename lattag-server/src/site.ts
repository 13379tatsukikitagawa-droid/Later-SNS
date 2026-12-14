import type { Env } from "./types.ts";

// 2026-12-04:lattag.app の トップに LP(静的ファイル `site/`)を 出す。
// Worker が ぜんぶの リクエストを 先に 受ける(wrangler.toml の run_worker_first)。ここで「LP に 回す か」だけを 決める。
// 回さない もの(今まで どおり Worker が 返す):
//   ・api.lattag.app と workers.dev(= INVITE_ORIGIN の ホスト いがい)
//   ・予約パス:/i/ /t/ /v1/ /v2/ /m/ /og/ /admin /health /.well-known/ /apple-app-site-association(招待・AASA・API・写真)
//   ・GET / HEAD いがい
const RESERVED_PREFIXES = ["/i/", "/t/", "/v1/", "/v2/", "/m/", "/og/", "/admin/", "/.well-known/"];
const RESERVED_EXACT = ["/i", "/t", "/v1", "/v2", "/m", "/og", "/admin", "/health", "/apple-app-site-association"];

export function isReservedPath(pathname: string): boolean {
  const p = pathname.toLowerCase();
  return RESERVED_EXACT.includes(p) || RESERVED_PREFIXES.some((x) => p.startsWith(x));
}

export function shouldServeSite(req: Request, env: Pick<Env, "INVITE_ORIGIN" | "ASSETS">): boolean {
  if (!env.ASSETS) return false;                                           // dev など 静的ファイルを 持たない 環境
  if (req.method !== "GET" && req.method !== "HEAD") return false;
  const url = new URL(req.url);
  let siteHost: string;
  try { siteHost = new URL(env.INVITE_ORIGIN).host.toLowerCase(); } catch { return false; }
  if (url.host.toLowerCase() !== siteHost) return false;                   // lattag.app だけ(api.lattag.app・workers.dev は 回さない)
  return !isReservedPath(url.pathname);
}
