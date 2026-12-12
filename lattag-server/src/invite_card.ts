import type { Env } from "./types.ts";

// 招待のカード(LINE などの プレビューの 絵)。アプリが 描いた 1200×630 の JPEG を R2 に 置く。コードごとに 1枚(上書き)
export const CARD_MAX_BYTES = 400 * 1024;
export const CARD_W = 1200, CARD_H = 630;
export const cardKey = (code: string) => `og/i/${code}.jpg`;

/** JPEG の 先頭から 幅・高さを 読む(SOF)。JPEG で なければ null */
export function jpegSize(b: Uint8Array): { w: number; h: number } | null {
  if (b.length < 4 || b[0] !== 0xff || b[1] !== 0xd8) return null;
  let i = 2;
  while (i + 9 < b.length) {
    if (b[i] !== 0xff) return null;
    let m = b[i + 1];
    while (m === 0xff && i + 2 < b.length) { i++; m = b[i + 1]; }          // 詰め物の 0xFF
    if (m === 0xd8 || (m >= 0xd0 && m <= 0xd7) || m === 0x01) { i += 2; continue; }
    if (m === 0xd9 || m === 0xda) return null;                              // SOF の 前に 終わった
    const len = (b[i + 2] << 8) | b[i + 3];
    if (m >= 0xc0 && m <= 0xcf && m !== 0xc4 && m !== 0xc8 && m !== 0xcc) return { h: (b[i + 5] << 8) | b[i + 6], w: (b[i + 7] << 8) | b[i + 8] };
    if (len < 2) return null;
    i += 2 + len;
  }
  return null;
}

/** カードを 消す(ない 時は 何も しない) */
export async function deleteCards(env: Pick<Env, "MEDIA">, codes: string[]): Promise<void> {
  const keys = codes.map(cardKey);
  for (let i = 0; i < keys.length; i += 500) await env.MEDIA.delete(keys.slice(i, i + 500));
}
