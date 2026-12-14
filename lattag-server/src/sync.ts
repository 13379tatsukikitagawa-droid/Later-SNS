// S118L:Sync(友だちと 3分 以内に 撮った 2枚を 9:00 に 並べる)。フィードで taken_at から 計算する(列は ふやさない)。
// 人数 ・ 場所は 出さない。

/** Sync:友だちと 3分 以内に 撮った ・ 1日に 2人まで */
export const SYNC_WINDOW_MS = 180_000;
export const SYNC_MAX_FRIENDS = 2;

/**
 * Sync の 組みあわせ。mine = 自分の きのうの 写真(ひらいた 物 だけ)・ friends = 友だちの のせた 写真。
 * 友だち 1人に つき いちばん 近い 1枚 → 近い 順に 2人まで。返す 値:友だちの 写真の id → 自分の 写真
 */
export function syncPairs(mine: { id: string; taken_at: string }[], friends: { id: string; owner_uid: string; taken_at: string }[]): Map<string, { id: string; taken_at: string }> {
  const best = new Map<string, { shot: string; mine: { id: string; taken_at: string }; dt: number }>();
  for (const f of friends) {
    const ft = new Date(f.taken_at).getTime();
    for (const m of mine) {
      const dt = Math.abs(new Date(m.taken_at).getTime() - ft);
      if (dt > SYNC_WINDOW_MS) continue;
      const cur = best.get(f.owner_uid);
      if (!cur || dt < cur.dt) best.set(f.owner_uid, { shot: f.id, mine: m, dt });
    }
  }
  const out = new Map<string, { id: string; taken_at: string }>();
  for (const b of [...best.values()].sort((a, b) => a.dt - b.dt).slice(0, SYNC_MAX_FRIENDS)) out.set(b.shot, b.mine);
  return out;
}

/** テスト用:Sync を 切る(本物の 時計で 動く 古い テストを ゆらさない。harness が 切る)。本番は いつも オン */
let featuresOn = true;
export function setSyncFeatures(on: boolean) { featuresOn = on; }
export function syncFeaturesOn(): boolean { return featuresOn; }
