import type { Env } from "./types.ts";

// 回数の 制限。Rate Limiting バインディングの かわりに D1 で 数える(窓ごとに 1行)。
export const LIMITS = {
  request: { max: 30, windowMs: 86_400_000 },          // 申請 30/日
  byHandle: { max: 60, windowMs: 3_600_000 },          // by-handle 60/時
  report: { max: 20, windowMs: 86_400_000 },
  invite: { max: 20, windowMs: 86_400_000 },
  upload: { max: 20, windowMs: 3_600_000 },
  dmDay: { max: 300, windowMs: 86_400_000 },
  dmMinute: { max: 20, windowMs: 60_000 },
  migrate: { max: 10, windowMs: 86_400_000 },
} as const;
export type LimitName = keyof typeof LIMITS;

/** 1回 数える。上限を こえたら false */
export async function hit(env: Env, name: LimitName, uid: string, now: Date): Promise<boolean> {
  const { max, windowMs } = LIMITS[name];
  const bucket = Math.floor(now.getTime() / windowMs);
  const row = await env.DB.prepare("INSERT INTO rate_hits (scope, id, bucket, n) VALUES (?1, ?2, ?3, 1) ON CONFLICT(scope, id, bucket) DO UPDATE SET n = n + 1 RETURNING n")
    .bind(name, uid, bucket).first<{ n: number }>();
  return (row?.n ?? 1) <= max;
}
