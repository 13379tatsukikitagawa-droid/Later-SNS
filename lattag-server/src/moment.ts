// S118L:First Take(みんな 同じ 10分 ・ Lattag の まんなか)。1日 1回 ・ その 地域(tz)の 全員が 同じ 10分。
// 時刻は 日付 + tz から 決まる(サーバーと アプリが 同じ 計算 = Shared/SameMinuteS118.swift。テストの 見本の 値も 同じ)。
// 未成年への 配慮:平日は 16:00〜21:30(授業中を さける)・ 土日祝 ・ 年末年始は 11:00〜21:30。夜 ・ 朝は 来ない。
// 撮れる 枚数は ふえない(1日 3枚の うちの 1枚)・ 遅れの 表示(Late)は 出さない ・ 人数は 出さない。
import { addDays, at, dayOf } from "./clock.ts";
import type { Env } from "./types.ts";
import { iso } from "./types.ts";

export const MOMENT_MINUTES = 10;
/** はじまりは 5分 きざみ(cron の 5分ごとと そろう) */
export const MOMENT_STEP_MIN = 5;
/** はじまりの 範囲(分 ・ その 日の 0:00 から)。おわりは 21:30 まで → いちばん おそい はじまりは 21:20 */
export const WEEKDAY_FIRST = 16 * 60, REST_FIRST = 11 * 60, LAST_START = 21 * 60 + 20;
export const MOMENT_SEED = "lattag.sameminute.v1";

/** 日本の 祝日(2026〜2028 ・ 振替休日 ・ 国民の休日 を ふくむ)。アプリの SameMinuteS118.jpHolidays と 同じ */
export const JP_HOLIDAYS: ReadonlySet<string> = new Set([
  "2026-01-01", "2026-01-12", "2026-02-11", "2026-02-23", "2026-03-20", "2026-04-29", "2026-05-03", "2026-05-04", "2026-05-05", "2026-05-06",
  "2026-07-20", "2026-08-11", "2026-09-21", "2026-09-22", "2026-09-23", "2026-10-12", "2026-11-03", "2026-11-23",
  "2027-01-01", "2027-01-11", "2027-02-11", "2027-02-23", "2027-03-21", "2027-03-22", "2027-04-29", "2027-05-03", "2027-05-04", "2027-05-05",
  "2027-07-19", "2027-08-11", "2027-09-20", "2027-09-23", "2027-10-11", "2027-11-03", "2027-11-23",
  "2028-01-01", "2028-01-10", "2028-02-11", "2028-02-23", "2028-03-20", "2028-04-29", "2028-05-03", "2028-05-04", "2028-05-05",
  "2028-07-17", "2028-08-11", "2028-09-18", "2028-09-22", "2028-10-09", "2028-11-03", "2028-11-23",
]);

/** 休みの 日か(土日 ・ 日本の tz では 祝日 と 年末年始 12/29〜1/3) */
export function isRestDay(day: string, tz: string): boolean {
  const [y, m, d] = day.split("-").map(Number);
  const wd = new Date(Date.UTC(y, m - 1, d)).getUTCDay();
  if (wd === 0 || wd === 6) return true;
  if (tz !== "Asia/Tokyo") return false;
  if (JP_HOLIDAYS.has(day)) return true;
  return (m === 12 && d >= 29) || (m === 1 && d <= 3);
}

/** 32bit の ハッシュ(FNV-1a + murmur3 の 仕上げ)。UTF-8 の バイトで 計算(Swift と 同じ) */
export function momentHash(s: string): number {
  let h = 0x811c9dc5;
  for (const b of new TextEncoder().encode(s)) { h ^= b; h = Math.imul(h, 0x01000193) >>> 0; }
  h ^= h >>> 16; h = Math.imul(h, 0x85ebca6b) >>> 0;
  h ^= h >>> 13; h = Math.imul(h, 0xc2b2ae35) >>> 0;
  h ^= h >>> 16;
  return h >>> 0;
}

/** その 日の はじまり(分 ・ 0:00 から) */
export function momentStartMinute(day: string, tz: string): number {
  const first = isRestDay(day, tz) ? REST_FIRST : WEEKDAY_FIRST;
  const slots = (LAST_START - first) / MOMENT_STEP_MIN + 1;
  return first + (momentHash(`${MOMENT_SEED}|${day}|${tz}`) % slots) * MOMENT_STEP_MIN;
}

export interface MomentWindow { day: string; hhmm: string; start: Date; end: Date }

export function momentWindow(day: string, tz: string): MomentWindow {
  const min = momentStartMinute(day, tz);
  const hhmm = `${String(Math.floor(min / 60)).padStart(2, "0")}:${String(min % 60).padStart(2, "0")}`;
  const start = at(day, hhmm, tz);
  return { day, hhmm, start, end: new Date(start.getTime() + MOMENT_MINUTES * 60_000) };
}

/** いま 10分の 中か(その tz の 今日) */
export function momentNow(now: Date, tz: string): MomentWindow | null {
  try {
    const w = momentWindow(dayOf(now, tz), tz);
    return now >= w.start && now < w.end ? w : null;
  } catch { return null; }                                                   // 読めない tz
}

/** 撮った 時刻が その 日の 10分の 中か */
export function takenInMoment(takenAt: string, takenDay: string, tz: string): boolean {
  try {
    const w = momentWindow(takenDay, tz), t = new Date(takenAt);
    return t >= w.start && t < w.end;
  } catch { return false; }
}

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

/** テスト用:First Take の 印 ・ Sync ・ 10分の 間の 投稿通知の 止め を 切る(本物の 時計で 動く 古い テストを ゆらさない。harness が 切る)。本番は いつも オン */
let featuresOn = true;
export function setMomentFeatures(on: boolean) { featuresOn = on; }
export function momentFeaturesOn(): boolean { return featuresOn; }

/** 10分の 間に 来た 友だちの「投稿しました」は 送らない(みんな 撮って いる 時に 一斉に 鳴らさない) */
export function mutesPostNow(now: Date, tz: string): boolean { return featuresOn && !!momentNow(now, tz); }

/** 通知を 受ける 人(その tz ・ 退会 / BAN で ない ・ 端末が ある ・ 設定 オン ・ 今日 まだ 3枚 撮って いない) */
export async function momentRecipients(env: Env, tz: string, day: string): Promise<string[]> {
  const rows = (await env.DB.prepare(`SELECT u.uid FROM users u WHERE u.tz = ?1 AND u.deleted_at IS NULL AND u.banned_at IS NULL
      AND EXISTS (SELECT 1 FROM devices d WHERE d.uid = u.uid)
      AND COALESCE((SELECT p.moment FROM notif_prefs p WHERE p.uid = u.uid), 1) != 0
      AND (SELECT COUNT(*) FROM shots s WHERE s.owner_uid = u.uid AND s.taken_day = ?2) < 3`).bind(tz, day).all<{ uid: string }>()).results ?? [];
  return rows.map((r) => r.uid);
}

/**
 * cron(5分ごと):10分が はじまった tz の 人へ 1回 だけ 送る(moment_sent で 2回 送らない)。
 * cron が おくれても 10分の 中 なら 送る(おわった あとは 送らない)。送った 人の 数を 返す(ログ用)
 */
export async function runMomentCron(env: Env, now: Date, send: (uid: string, w: MomentWindow) => Promise<void>): Promise<number> {
  const tzs = (await env.DB.prepare("SELECT DISTINCT tz FROM users WHERE deleted_at IS NULL AND banned_at IS NULL").all<{ tz: string }>()).results ?? [];
  let sent = 0;
  for (const { tz } of tzs) {
    const w = momentNow(now, tz);
    if (!w) continue;
    const ins = await env.DB.prepare("INSERT OR IGNORE INTO moment_sent (day, tz, sent_at) VALUES (?1, ?2, ?3)").bind(w.day, tz, iso(now)).run();
    if (!Number(ins.meta?.changes ?? 0)) continue;                          // もう 送った
    const people = await momentRecipients(env, tz, w.day);
    for (let i = 0; i < people.length; i += 20) {                            // 20人 ずつ 同時に(APNs を 待ちすぎない)
      await Promise.all(people.slice(i, i + 20).map(async (uid) => { try { await send(uid, w); sent++; } catch { /* 1人の しっぱいで 止めない */ } }));
    }
  }
  // 古い 記録を 片づける(7日 より 前)
  await env.DB.prepare("DELETE FROM moment_sent WHERE day < ?1").bind(addDays(dayOf(now, "UTC"), -7)).run();
  return sent;
}
