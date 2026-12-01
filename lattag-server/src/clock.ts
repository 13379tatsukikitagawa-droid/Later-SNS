// 時刻は すべて ここ。now() は テストで 差しかえる。v1 は Asia/Tokyo だけ だが、関数は tz を 受けとる(あとで 人ごとに できる)。
export const DAY_MS = 86_400_000;

/** その tz の UTC との ずれ(ミリ秒)。instant の 時点の もの(夏時間にも 対応) */
export function offsetMs(instant: Date, tz: string): number {
  const f = new Intl.DateTimeFormat("en-US", { timeZone: tz, hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit" });
  const p: Record<string, string> = {};
  for (const x of f.formatToParts(instant)) p[x.type] = x.value;
  const asUTC = Date.UTC(+p.year, +p.month - 1, +p.day, +p.hour, +p.minute, +p.second);
  return asUTC - Math.floor(instant.getTime() / 1000) * 1000;
}

export function localParts(instant: Date, tz: string) {
  const d = new Date(instant.getTime() + offsetMs(instant, tz));
  return { year: d.getUTCFullYear(), month: d.getUTCMonth() + 1, day: d.getUTCDate(), hour: d.getUTCHours(), minute: d.getUTCMinutes() };
}

/** YYYY-MM-DD(その tz の 日付) */
export function dayOf(instant: Date, tz: string): string {
  const p = localParts(instant, tz);
  return `${p.year}-${String(p.month).padStart(2, "0")}-${String(p.day).padStart(2, "0")}`;
}

export function addDays(day: string, n: number): string {
  const [y, m, d] = day.split("-").map(Number);
  const t = new Date(Date.UTC(y, m - 1, d + n));
  return `${t.getUTCFullYear()}-${String(t.getUTCMonth() + 1).padStart(2, "0")}-${String(t.getUTCDate()).padStart(2, "0")}`;
}

/** tz の「day の hh:mm」を UTC の Date に。"24:00" は 次の日の 0:00 */
export function at(day: string, hhmm: string, tz: string): Date {
  let [h, m] = hhmm.split(":").map(Number);
  let d = day;
  if (h >= 24) { d = addDays(day, Math.floor(h / 24)); h = h % 24; }
  const [y, mo, da] = d.split("-").map(Number);
  const guess = new Date(Date.UTC(y, mo - 1, da, h, m));
  // guess は「その 時刻を UTC と みなした」値。tz の ずれ分 だけ 戻す(2回で 収束)
  let t = new Date(guess.getTime() - offsetMs(guess, tz));
  t = new Date(guess.getTime() - offsetMs(t, tz));
  return t;
}

/** 撮れる 窓:毎日 9:00〜24:00 */
export function isShootingWindow(instant: Date, tz: string): boolean { return localParts(instant, tz).hour >= 9; }
