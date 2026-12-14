// JPEG の 中の Exif(APP1 "Exif")を 見つける。位置情報が まざらない ように、あったら 断る。
export function isJpeg(b: Uint8Array): boolean { return b.length > 4 && b[0] === 0xff && b[1] === 0xd8; }

/**
 * 段階86:JPEG の 縦横(SOF の 値)。見つからなければ null(SOF の ない JPEG は 絵に ならない)。
 * 「まだ」の ぼかしの 絵が 小さい(32px 以下)ことを サーバーで 確かめる ため
 */
export function jpegSize(b: Uint8Array): { w: number; h: number } | null {
  if (!isJpeg(b)) return null;
  let i = 2;
  while (i + 8 < b.length) {
    if (b[i] !== 0xff) return null;
    const m = b[i + 1];
    if (m === 0xff) { i++; continue; }
    if (m === 0xda || m === 0xd9) return null;
    const len = (b[i + 2] << 8) | b[i + 3];
    if (m >= 0xc0 && m <= 0xcf && m !== 0xc4 && m !== 0xc8 && m !== 0xcc) return { h: (b[i + 5] << 8) | b[i + 6], w: (b[i + 7] << 8) | b[i + 8] };
    if (len < 2) return null;
    i += 2 + len;
  }
  return null;
}

export function hasExif(b: Uint8Array): boolean {
  let i = 2;
  while (i + 4 < b.length) {
    if (b[i] !== 0xff) return false;
    const marker = b[i + 1];
    if (marker === 0xda || marker === 0xd9) return false;           // 画像データ(SOS)に 入ったら おわり
    if (marker === 0xff) { i++; continue; }
    const len = (b[i + 2] << 8) | b[i + 3];
    if (marker === 0xe1 && b[i + 4] === 0x45 && b[i + 5] === 0x78 && b[i + 6] === 0x69 && b[i + 7] === 0x66) return true;   // "Exif"
    i += 2 + len;
  }
  return false;
}

/**
 * 段階79:JPEG の APP1(Exif ・ XMP)と APP13(IPTC)を 取りのぞく(アイコン 用)。画像の 中身(DQT ・ SOF ・ SOS …)・ JFIF ・ ICC は そのまま。
 * iOS の ImageIO / UIImage.jpegData は 何も わたさなくても 小さな Exif(寸法など)を 足す ので、アイコンは 断らずに ここで 取る
 * (写真 ・ shots は 今までどおり Exif つきを 断る)。形が こわれて いて 読めない 時は null
 */
export function stripJpegMetadata(b: Uint8Array): Uint8Array | null {
  if (!isJpeg(b)) return null;
  const out: number[] = [0xff, 0xd8];
  let i = 2;
  while (i + 4 <= b.length) {
    if (b[i] !== 0xff) return null;
    const m = b[i + 1];
    if (m === 0xff) { i++; continue; }
    if (m === 0xda || m === 0xd9) break;                            // ここから あとは 画像データ
    const len = (b[i + 2] << 8) | b[i + 3];
    if (len < 2 || i + 2 + len > b.length) return null;
    if (m !== 0xe1 && m !== 0xed) for (let k = i; k < i + 2 + len; k++) out.push(b[k]);
    i += 2 + len;
  }
  const head = Uint8Array.from(out), rest = b.subarray(i);
  const r = new Uint8Array(head.length + rest.length);
  r.set(head, 0); r.set(rest, head.length);
  return r;
}
