// v148 S8(足すだけ):Trip の コード(OSA-7Q2K)。
// 行き先 3文字 + ランダム 4文字(0 O 1 I L を 使わない)。コード → 今の 招待リンク(trip_links の トークン)。
// 今の /v1/* の 経路は 1行も 変えない。ここは 新しい /v2/trip-code と /v2/trip-code/resolve だけ。

export const CODE_TAIL_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; // 31字。0 O 1 I L は 無い
export const SEAT_LIMIT = 8;                       // 席が うまった Trip は 「見つかりません」
export const WINDOW_MS = 10 * 60_000;              // 回数の 制限の 窓(10分)
export const USER_LIMIT = 10;                      // 1人 10分 10回
export const IP_LIMIT = 30;                        // 1つの IP 10分 30回
export const LINK_TTL_MS = 24 * 3600 * 1000;       // 招待リンクの 期限(今の /v1/trip-links と 同じ)
export const DEFAULT_TRIP_MS = 14 * 86_400_000;    // 終わりの 日が わからない 時
export const MAX_TRIP_MS = 120 * 86_400_000;
export const GRACE_MS = 86_400_000;                // Trip が 終わった 次の 日に 消える

type RndFn = (n: number) => Uint8Array;
const defaultRnd: RndFn = (n) => crypto.getRandomValues(new Uint8Array(n));

/** 暗号用の 乱数から 4文字(かたよりが 出ない よう 範囲外は 捨てる) */
export function newTail(rnd: RndFn = defaultRnd): string {
  const a = CODE_TAIL_ALPHABET;
  const limit = 256 - (256 % a.length);
  let out = "";
  while (out.length < 4) { for (const b of rnd(8)) { if (b < limit && out.length < 4) out += a[b % a.length]; } }
  return out;
}

/** 行き先の 3文字(A-Z だけ)。ふさわしく なければ TRP */
export function cleanDest(s: unknown): string {
  const t = String(s ?? "").toUpperCase().replace(/[^A-Z]/g, "");
  return t.length === 3 ? t : "TRP";
}

/** 入力の ゆれを そろえる:全角 / 小文字 / ハイフン / 空白。そろわなければ null。返りは ハイフンなし 7文字 */
export function normalizeCode(input: unknown): string | null {
  const s = String(input ?? "").normalize("NFKC").toUpperCase().replace(/[\s\-‐‑–—_]/g, "");
  return /^[A-Z]{3}[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{4}$/.test(s) ? s : null;
}
export function formatCode(c: string): string { return `${c.slice(0, 3)}-${c.slice(3)}`; }

/** Trip が 終わった 次の 日(endsAt が 無ければ 14日 あと)。作ってから 120日 まで */
export function codeExpiry(now: number, endsAt: unknown): number {
  const e = Number(endsAt);
  const end = Number.isFinite(e) && e > now ? e : now + DEFAULT_TRIP_MS;
  return Math.min(end, now + MAX_TRIP_MS) + GRACE_MS;
}

export function validTripId(id: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(id);
}

const LINK_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
function linkToken(len = 12): string {
  const limit = 256 - (256 % LINK_ALPHABET.length);
  let out = "";
  while (out.length < len) { for (const b of crypto.getRandomValues(new Uint8Array(len * 2))) { if (b < limit && out.length < len) out += LINK_ALPHABET[b % LINK_ALPHABET.length]; } }
  return out;
}

export interface TripCodeEnv { DB: D1Database }
const json = (data: unknown, status = 200) => new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });
const err = (status: number, code: string) => json({ error: code }, status);
/** 「ない」「止めた」「席が うまった」「期限切れ」は ぜんぶ 同じ 返事(ちがいを 教えない) */
const notFound = () => err(404, "not_found");

async function hit(env: TripCodeEnv, scope: string, id: string, now: number, limit: number): Promise<boolean> {
  const bucket = Math.floor(now / WINDOW_MS);
  const row = await env.DB.prepare("INSERT INTO code_hits (scope, id, bucket, n) VALUES (?1, ?2, ?3, 1) ON CONFLICT(scope, id, bucket) DO UPDATE SET n = n + 1 RETURNING n")
    .bind(scope, id, bucket).first<{ n: number }>();
  return (row?.n ?? 1) <= limit;
}

/** /v2/trip-code と /v2/trip-code/resolve。ログイン ずみの 経路(認証は 今の Worker と 同じ)。対象外の パスは null */
export async function handleTripCode(req: Request, url: URL, me: string, body: Record<string, any>, env: TripCodeEnv, now = Date.now()): Promise<Response | null> {
  const p = url.pathname;
  if (p !== "/v2/trip-code" && p !== "/v2/trip-code/resolve") return null;
  if (req.method !== "POST") return err(405, "method");
  const ip = req.headers.get("cf-connecting-ip") ?? "unknown";

  if (p === "/v2/trip-code/resolve") {
    const okUser = await hit(env, "ru", me, now, USER_LIMIT);
    const okIp = await hit(env, "ri", ip, now, IP_LIMIT);
    if (!okUser || !okIp) { console.log(JSON.stringify({ r: "resolve", uid: me, limited: true })); return err(429, "rate_limited"); }
    const code = normalizeCode(body.code);
    console.log(JSON.stringify({ r: "resolve", uid: me, code: code ?? "(bad)" }));
    if (!code) return notFound();
    const row = await env.DB.prepare("SELECT trip_id, uid, key, group_name, dates, members FROM trip_codes WHERE code = ?1 AND revoked = 0 AND expires_at > ?2").bind(code, now).first<any>();
    if (!row) return notFound();
    const cnt = await env.DB.prepare("SELECT COUNT(*) n FROM trip_members WHERE trip_id = ?1").bind(row.trip_id).first<{ n: number }>();
    const joined = cnt?.n ?? 0;
    if (joined >= SEAT_LIMIT) return notFound();
    // 今の 招待リンク:つくった 人の まだ 1時間以上 のこる リンクが あれば それを、なければ 新しく(24時間)
    let token = (await env.DB.prepare("SELECT token FROM trip_links WHERE uid = ?1 AND key = ?2 AND expires_at > ?3 ORDER BY expires_at DESC LIMIT 1").bind(row.uid, row.key, now + 3_600_000).first<{ token: string }>())?.token;
    const from = (await env.DB.prepare("SELECT name FROM users WHERE uid = ?1").bind(row.uid).first<{ name: string }>())?.name ?? "";
    const members = Math.max(joined, Number(row.members) || 0);
    if (!token) {
      token = linkToken();
      await env.DB.prepare("INSERT INTO trip_links (token, uid, group_name, from_name, dates, members, key, created_at, expires_at) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9)")
        .bind(token, row.uid, row.group_name, String(from).slice(0, 24), row.dates, Math.min(99, members), row.key, now, now + LINK_TTL_MS).run();
    }
    return json({ link: `https://${url.host}/t/${token}`, token, groupName: row.group_name, dates: row.dates, fromName: from, members });
  }

  // POST /v2/trip-code:{action: create | regenerate | revoke, tripId, key, groupName, dates, dest, endsAt, members}
  if (!(await hit(env, "mu", me, now, USER_LIMIT))) { console.log(JSON.stringify({ r: "manage", uid: me, limited: true })); return err(429, "rate_limited"); }
  const action = String(body.action ?? "create");
  const tripId = String(body.tripId ?? "").toLowerCase();
  if (!["create", "regenerate", "revoke"].includes(action)) return err(400, "bad_action");
  if (!validTripId(tripId)) return err(400, "bad_trip");

  const mine = await env.DB.prepare("SELECT code, revoked, expires_at FROM trip_codes WHERE trip_id = ?1 AND uid = ?2").bind(tripId, me).first<{ code: string; revoked: number; expires_at: number }>();
  // 別の 人が 作った Trip の コードは さわれない(作った 人だけ)
  const other = await env.DB.prepare("SELECT 1 x FROM trip_codes WHERE trip_id = ?1 AND uid != ?2 LIMIT 1").bind(tripId, me).first();
  if (other && !mine) return err(403, "not_owner");

  if (action === "revoke") {
    console.log(JSON.stringify({ r: "revoke", uid: me, code: mine?.code ?? null }));
    if (mine) await env.DB.prepare("UPDATE trip_codes SET revoked = 1 WHERE trip_id = ?1 AND uid = ?2").bind(tripId, me).run();
    return json({ code: null, stopped: true });
  }

  const key = String(body.key ?? "").replace(/^#/, "").slice(0, 40);
  if (!key) return err(400, "bad_key");
  const groupName = String(body.groupName ?? "").slice(0, 40);
  const dates = String(body.dates ?? "").slice(0, 24);
  const members = Math.max(0, Math.min(99, Number(body.members ?? 0) | 0));
  const exp = codeExpiry(now, body.endsAt);

  if (action === "create" && mine) {
    if (mine.revoked) return json({ code: null, stopped: true });          // 止めた あとは 自動で 作らない
    if (mine.expires_at > now) {
      await env.DB.prepare("UPDATE trip_codes SET key = ?3, group_name = ?4, dates = ?5, members = MAX(members, ?6), expires_at = ?7 WHERE trip_id = ?1 AND uid = ?2").bind(tripId, me, key, groupName, dates, members, exp).run();
      return json({ code: formatCode(mine.code), expiresAt: exp });
    }
  }
  // create(まだ 無い / 期限切れ)・ regenerate:古い 行を 消して 新しい コード
  const dest = cleanDest(body.dest);
  await env.DB.prepare("DELETE FROM trip_codes WHERE trip_id = ?1 AND uid = ?2").bind(tripId, me).run();
  await env.DB.prepare("DELETE FROM trip_codes WHERE expires_at <= ?1").bind(now).run();
  for (let i = 0; i < 12; i++) {
    const code = dest + newTail();
    try {
      await env.DB.prepare("INSERT INTO trip_codes (code, trip_id, uid, key, group_name, dates, members, revoked, created_at, expires_at) VALUES (?1,?2,?3,?4,?5,?6,?7,0,?8,?9)")
        .bind(code, tripId, me, key, groupName, dates, members, now, exp).run();
      console.log(JSON.stringify({ r: action, uid: me, code }));
      return json({ code: formatCode(code), expiresAt: exp });
    } catch { /* 動いている コードと 重なった → 4文字を 引きなおす */ }
  }
  return err(503, "busy");
}
