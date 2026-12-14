// 写真を 見る 署名つき URL(10分)。URL を 出すのは 権限チェックを 通った 時だけ。
const enc = new TextEncoder();
export const URL_TTL_SEC = 600;

const b64url = (b: ArrayBuffer | Uint8Array) => {
  const u = b instanceof Uint8Array ? b : new Uint8Array(b);
  let s = ""; for (const c of u) s += String.fromCharCode(c);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};
const fromB64url = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(s.length / 4) * 4, "=")), (c) => c.charCodeAt(0));

async function hmac(secret: string, msg: string) {
  const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(msg)));
}

/** 時間が 一定に なる 比較 */
export function safeEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let r = 0; for (let i = 0; i < a.length; i++) r |= a[i] ^ b[i];
  return r === 0;
}

export async function signedUrl(origin: string, secret: string, key: string, now: Date): Promise<string> {
  const e = Math.floor(now.getTime() / 1000) + URL_TTL_SEC;
  const s = b64url(await hmac(secret, `${key}\n${e}`));
  return `${origin}/m/${b64url(enc.encode(key))}?e=${e}&s=${s}`;
}

/** 正しければ R2 の キー、だめなら null(期限切れ・改ざん) */
export async function verifyMedia(secret: string, keyB64: string, e: string | undefined, s: string | undefined, now: Date): Promise<string | null> {
  if (!e || !s || !/^\d+$/.test(e)) return null;
  if (Number(e) < Math.floor(now.getTime() / 1000)) return null;
  let key: string;
  try { key = new TextDecoder().decode(fromB64url(keyB64)); } catch { return null; }
  let sig: Uint8Array;
  try { sig = fromB64url(s); } catch { return null; }
  return safeEqual(await hmac(secret, `${key}\n${e}`), sig) ? key : null;
}
