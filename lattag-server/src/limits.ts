import type { Env } from "./types.ts";

// 回数の 制限。Rate Limiting バインディングの かわりに D1 で 数える(窓ごとに 1行)。
export const LIMITS = {
  request: { max: 30, windowMs: 86_400_000 },          // 申請 30/日
  byHandle: { max: 60, windowMs: 3_600_000 },          // by-handle 60/時
  userSearch: { max: 120, windowMs: 3_600_000 },       // 名前 か @ID で さがす 120/時(0014 ・ 打つ 間は アプリが 0.3秒 待って 1回)
  report: { max: 20, windowMs: 86_400_000 },
  invite: { max: 20, windowMs: 86_400_000 },
  upload: { max: 20, windowMs: 3_600_000 },
  dmDay: { max: 300, windowMs: 86_400_000 },
  dmMinute: { max: 20, windowMs: 60_000 },
  dmImage: { max: 60, windowMs: 3_600_000 },              // 段階82:DM の 写真 60枚/時(dmDay ・ dmMinute にも 数える)
  tripResolveFailUser: { max: 10, windowMs: 3_600_000 },   // 合言葉の まちがい 10回/時(ユーザー)
  tripResolveFailIp: { max: 30, windowMs: 3_600_000 },     // 同じ IP 30回/時
  tripManage: { max: 60, windowMs: 3_600_000 },
  inviteFailUser: { max: 10, windowMs: 3_600_000 },        // 招待コードの まちがい 10回/時(ユーザー)
  inviteFailIp: { max: 30, windowMs: 3_600_000 },          // 同じ IP 30回/時
  inviteCard: { max: 30, windowMs: 3_600_000 },            // カードの アップロード 30回/時(ユーザー)
  invitePage: { max: 60, windowMs: 60_000 },               // 招待ページを 見る 回数(IP ごと 1分 60回)
  migrate: { max: 10, windowMs: 86_400_000 },
  // 公開垢(0009)
  visibility: { max: 6, windowMs: 86_400_000 },            // 鍵 / 公開の 切りかえ 6回/日
  follow: { max: 100, windowMs: 86_400_000 },              // フォロー 100回/日
  publicProfile: { max: 120, windowMs: 3_600_000 },        // 友だちで ない 人が 公開垢の プロフィールを 見る 120回/時
  followNotify: { max: 1, windowMs: 86_400_000 },          // 同じ 2人の フォロー通知 1日 1回(id = follower|followee)
  // 段階52
  profileEdit: { max: 20, windowMs: 86_400_000 },          // 名前 ・ タグを 変える 20回/日(同じ 値の 送りなおしは 数えない)
  reply: { max: 60, windowMs: 3_600_000 },                 // #返し 60回/時
  support: { max: 5, windowMs: 86_400_000 },               // 問い合わせ 5通/日
  // おすすめの 友だち(0011)
  suggest: { max: 60, windowMs: 3_600_000 },               // 一覧を 読む 60回/時
  suggestDismiss: { max: 200, windowMs: 86_400_000 },      // ×で 消す 200回/日
  discover: { max: 60, windowMs: 3_600_000 },              // S116:Lattag に いる 人を 読む 60回/時(1回 20人)
  // 段階91:投稿の コメント
  comment: { max: 120, windowMs: 3_600_000 },              // コメント 120/時
  commentMinute: { max: 10, windowMs: 60_000 },            // 10/分(送りつけを 止める)
  deco: { max: 60, windowMs: 3_600_000 },                 // 段階109:デコを 送る 60回/時(1回に 3つ まで)
  decoMinute: { max: 10, windowMs: 60_000 },               // 10/分
  teaser: { max: 30, windowMs: 86_400_000 },               // 段階95:予告を のせる 30回/日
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

/**
 * 古い 窓の 行を 消す(cron)。hit / used が 見るのは 今の 窓 だけ なので、窓ごとに「1つ 前 より 古い」行を 消す。
 * (前は 分単位の 1本の 線で 消して いたので、時の 窓は 毎時 0 に もどり、一覧に 書いた 日の 窓は ずっと 残って いた)
 */
export async function pruneRateHits(env: Env, now: Date): Promise<void> {
  for (const [name, { windowMs }] of Object.entries(LIMITS)) {
    await env.DB.prepare("DELETE FROM rate_hits WHERE scope = ?1 AND bucket < ?2").bind(name, Math.floor(now.getTime() / windowMs) - 1).run();
  }
}

/** 数えずに 今の 回数だけ 見る(まちがった 時だけ 数える 制限用) */
export async function used(env: Env, name: LimitName, id: string, now: Date): Promise<number> {
  const { windowMs } = LIMITS[name];
  const bucket = Math.floor(now.getTime() / windowMs);
  const row = await env.DB.prepare("SELECT n FROM rate_hits WHERE scope = ?1 AND id = ?2 AND bucket = ?3").bind(name, id, bucket).first<{ n: number }>();
  return row?.n ?? 0;
}
