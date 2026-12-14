// APNs(トークン方式)。.p8 は `wrangler secret put APNS_PRIVATE_KEY`。ログに 出さない。
function b64url(buf: ArrayBuffer | Uint8Array): string {
  const b = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
  let s = ""; for (const c of b) s += String.fromCharCode(c);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
function pemToDer(pem: string): Uint8Array<ArrayBuffer> {
  const b = atob(pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, ""));
  return Uint8Array.from(b, (c) => c.charCodeAt(0)) as Uint8Array<ArrayBuffer>;
}

let jwtCache: { token: string; at: number } | null = null;

export interface ApnsEnv { APNS_KEY_ID?: string; APNS_TEAM_ID?: string; APNS_PRIVATE_KEY?: string; APNS_BUNDLE_ID: string }

async function providerToken(env: ApnsEnv): Promise<string | null> {
  if (!env.APNS_KEY_ID || !env.APNS_TEAM_ID || !env.APNS_PRIVATE_KEY) return null;
  if (jwtCache && Date.now() - jwtCache.at < 40 * 60_000) return jwtCache.token;
  const key = await crypto.subtle.importKey("pkcs8", pemToDer(env.APNS_PRIVATE_KEY), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const head = b64url(new TextEncoder().encode(JSON.stringify({ alg: "ES256", kid: env.APNS_KEY_ID })));
  const body = b64url(new TextEncoder().encode(JSON.stringify({ iss: env.APNS_TEAM_ID, iat: Math.floor(Date.now() / 1000) })));
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${head}.${body}`));
  const token = `${head}.${body}.${b64url(sig)}`;
  jwtCache = { token, at: Date.now() };
  return token;
}

export type PushResult = "ok" | "gone" | "skip" | "fail";
export interface PushOutcome { result: PushResult; usedEnv: "development" | "production"; status?: number; reason?: string }

export interface PushNote {
  title: string; body: string; kind: string; collapseId?: string; fromUid?: string;
  /** 段階82:まとめる 単位(DM は 相手ごと)。無ければ 種類ごと */
  threadId?: string;
  /** 段階82:Notification Service Extension を 通す(DM:相手の 顔 + 本文の 通信通知) */
  mutable?: boolean;
  /** 段階82:アプリの 拡張が 読む 値(DM:senderName ・ senderAvatar)。aps の 外に 入れる */
  data?: Record<string, string>;
  /** S118L:この 時刻(UNIX 秒)を すぎたら APNs は 届けない(Same Minute の 10分の おわり) */
  expiresAt?: number;
}

/** 人に 届く 5つの 通知(+ 公開垢の フォロー)。押した 時に 開いて 取りなおす ので、裏で アプリを 起こさない(F-F-09) */
const PERSON_KINDS = new Set(["request", "accepted", "invite_accepted", "dm", "follow", "trip_invite", "post", "comment", "deco", "night_digest", "moment"]);   // S118L:moment = Same Minute(裏で 起こさない ・ 押すと 撮る 画面)   // night_digest = 夜の まとめ(段階52)・ 段階91:Trip の 招待 ・ 投稿 ・ コメント
/** APNs への 時間切れ(F-D-17)。おそい APNs で Worker を 止めない */
export const APNS_TIMEOUT_MS = 5000;

/**
 * 通知の 中身(F-F-09):
 * - fromUid = 相手の uid(押すと その人 / その行へ 開く)
 * - thread-id = 種類ごとに まとめる(DM は 相手ごと = dm.<相手の uid>)
 * - DM は mutable-content(端末の 拡張が 相手の 顔を つけた 通信通知に する)。本文 ・ 名前 ・ 顔の URL は 段階82 から 入れる
 * - 申請・承認・招待・DM には content-available を つけない(届く たびに 裏で 起こさない)
 */
export function apnsPayload(n: PushNote): Record<string, unknown> {
  const person = PERSON_KINDS.has(n.kind);
  const aps: Record<string, unknown> = { alert: { title: n.title, body: n.body }, sound: "default" };
  if (person) aps["thread-id"] = n.threadId ?? (n.kind === "invite_accepted" ? "accepted" : n.kind);
  else aps["content-available"] = 1;
  if (n.mutable) aps["mutable-content"] = 1;
  if (n.kind === "moment") aps["interruption-level"] = "active";         // S118L:ふつうの 通知(time-sensitive に しない = 集中モードを やぶらない)
  return { aps, ...(n.data ?? {}), kind: n.kind, ...(n.fromUid ? { fromUid: n.fromUid } : {}), ...(n.collapseId ? { tripId: n.collapseId } : {}) };
}

async function post(host: string, jwt: string, env: ApnsEnv, token: string, n: PushNote) {
  const r = await fetch(`https://${host}/3/device/${token}`, {
    method: "POST",
    headers: { authorization: `bearer ${jwt}`, "apns-topic": env.APNS_BUNDLE_ID, "apns-push-type": "alert", "apns-priority": "10", "content-type": "application/json", ...(n.collapseId ? { "apns-collapse-id": n.collapseId.slice(0, 64) } : {}), ...(n.expiresAt ? { "apns-expiration": String(n.expiresAt) } : {}) },
    body: JSON.stringify(apnsPayload(n)),
    signal: AbortSignal.timeout(APNS_TIMEOUT_MS),
  });
  const text = r.ok ? "" : await r.text();
  return { ok: r.ok, status: r.status, reason: (() => { try { return JSON.parse(text).reason as string | undefined; } catch { return undefined; } })() };
}

/**
 * 端末が 申告した 開発用 / 本番用 の 宛先へ 送る。BadDeviceToken なら もう 一方へ 1回 だけ ためす
 * (Xcode から 入れた Release は 本番の 見た目でも トークンは 開発用、など)。通った 方を usedEnv で 返す。
 * 'gone'(トークンが 無効 → 消す)| 'skip'(キー 未設定)| 'fail'
 */
export async function sendPushDetailed(env: ApnsEnv, device: { token: string; env: string }, n: PushNote): Promise<PushOutcome> {
  const first = device.env === "development" ? "development" : "production";
  const jwt = await providerToken(env);
  if (!jwt) return { result: "skip", usedEnv: first };
  const hostOf = (e: string) => (e === "development" ? "api.sandbox.push.apple.com" : "api.push.apple.com");
  let used: "development" | "production" = first;
  let r = await post(hostOf(first), jwt, env, device.token, n);
  if (!r.ok && r.reason === "BadDeviceToken") {
    const other = first === "development" ? "production" : "development";
    const r2 = await post(hostOf(other), jwt, env, device.token, n);
    if (r2.ok) { r = r2; used = other; }
  }
  if (r.ok) return { result: "ok", usedEnv: used };
  if (r.status === 410 || r.reason === "BadDeviceToken" || r.reason === "Unregistered") return { result: "gone", usedEnv: used, status: r.status, reason: r.reason };
  return { result: "fail", usedEnv: used, status: r.status, reason: r.reason };
}

export async function sendPush(env: ApnsEnv, device: { token: string; env: string }, n: PushNote): Promise<PushResult> {
  return (await sendPushDetailed(env, device, n)).result;
}
