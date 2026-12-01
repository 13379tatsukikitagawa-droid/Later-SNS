// JPEG の 中の Exif(APP1 "Exif")を 見つける。位置情報が まざらない ように、あったら 断る。
export function isJpeg(b: Uint8Array): boolean { return b.length > 4 && b[0] === 0xff && b[1] === 0xd8; }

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
