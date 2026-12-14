// 動画(mp4)の 中身を 確かめる。写真の exif.ts と 同じ 考え:位置の メタデータが まざって いたら 断る。
// ・mp4 か:さいしょの 箱が ftyp
// ・位置:QuickTime の ©xyz(udta)・ 3GPP の loci ・ mdta の com.apple.quicktime.location.ISO6709 ・ XMP の GPS。
//   画像データ(mdat)の 中は 見ない(ただの 数字の 並びが たまたま 同じに なる ことが ある ため)。ほかの 箱(moov ・ meta ・ uuid …)は ぜんぶ 見る
export function isMp4(b: Uint8Array): boolean {
  return b.length >= 12 && b[4] === 0x66 && b[5] === 0x74 && b[6] === 0x79 && b[7] === 0x70;    // "ftyp"
}

const enc = new TextEncoder();
const NEEDLES: Uint8Array[] = [
  new Uint8Array([0xa9, 0x78, 0x79, 0x7a]),                 // ©xyz
  enc.encode("loci"),
  enc.encode("location.ISO6709"),
  enc.encode("exif:GPS"),
];

function contains(b: Uint8Array, from: number, to: number, needle: Uint8Array): boolean {
  outer: for (let i = from; i + needle.length <= to; i++) {
    for (let k = 0; k < needle.length; k++) if (b[i + k] !== needle[k]) continue outer;
    return true;
  }
  return false;
}

/** 位置の メタデータが ある(または 箱の 並びが こわれて いて 見きれない)なら true */
export function hasMp4Location(b: Uint8Array): boolean {
  let i = 0;
  while (i + 8 <= b.length) {
    let size = ((b[i] << 24) >>> 0) + (b[i + 1] << 16) + (b[i + 2] << 8) + b[i + 3];
    const type = String.fromCharCode(b[i + 4], b[i + 5], b[i + 6], b[i + 7]);
    let header = 8;
    if (size === 1) {                                         // 64bit の 大きさ
      if (i + 16 > b.length) return true;
      const hi = ((b[i + 8] << 24) >>> 0) + (b[i + 9] << 16) + (b[i + 10] << 8) + b[i + 11];
      const lo = ((b[i + 12] << 24) >>> 0) + (b[i + 13] << 16) + (b[i + 14] << 8) + b[i + 15];
      size = hi * 2 ** 32 + lo;
      header = 16;
    } else if (size === 0) size = b.length - i;               // 最後まで
    if (size < header || i + size > b.length) return true;    // こわれた 箱 = 見きれない → 断る
    if (type !== "mdat" && type !== "free" && type !== "skip") {
      for (const n of NEEDLES) if (contains(b, i + header, i + size, n)) return true;
    }
    i += size;
  }
  return i !== b.length;                                      // 箱の 外に 半端な バイトが のこる = 断る
}
