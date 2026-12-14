import type { Env } from "./types.ts";
import { iso } from "./types.ts";
import { deleteCards } from "./invite_card.ts";
import { pruneRateHits } from "./limits.ts";
import { backfillNameKeys } from "./namesearch.ts";
import { flushNightQueue, sendMomentPush } from "./push.ts";
import { runMomentCron } from "./moment.ts";
import { deleteDmImages } from "./routes/dm.ts";
import { deletePostSocial } from "./routes/post_social.ts";

// 毎時 5分。ひらかなかった 写真は 24:00 に 消え、7日を すぎた 写真・DM は 本当に 消える。
export async function runCron(env: Env, now: Date): Promise<Record<string, number>> {
  const t = iso(now);
  const out: Record<string, number> = {};
  const del = async (rows: { id: string; full_key: string | null; blur_key: string | null; video_key: string | null }[]) => {
    for (const r of rows) {
      const keys = [r.full_key, r.blur_key, r.video_key].filter((k): k is string => !!k);      // 動画の mp4 も
      if (keys.length) await env.MEDIA.delete(keys);
      await env.DB.prepare("UPDATE shots SET state = 'deleted', full_key = NULL, blur_key = NULL, video_key = NULL, pinned_at = NULL, deleted_at = ?2 WHERE id = ?1").bind(r.id, t).run();
    }
    return rows.length;
  };
  // ひらかなかった sealed(open_until を すぎた)
  out.sealedExpired = await del(((await env.DB.prepare("SELECT id, full_key, blur_key, video_key FROM shots WHERE state = 'sealed' AND open_until <= ?1").bind(t).all<any>()).results ?? []));
  // ひらいたけど えらばなかった opened → private(ぼかしを 消す)
  const opened = (await env.DB.prepare("SELECT id, blur_key FROM shots WHERE state = 'opened' AND open_until <= ?1").bind(t).all<any>()).results ?? [];
  for (const r of opened) { if (r.blur_key) await env.MEDIA.delete(r.blur_key); await env.DB.prepare("UPDATE shots SET state = 'private', blur_key = NULL WHERE id = ?1").bind(r.id).run(); }
  out.openedToPrivate = opened.length;
  // 1年のこす の 期限が きた → ふつうの 期限へ
  await env.DB.prepare("UPDATE shots SET kept_at = NULL, kept_until = NULL WHERE kept_until IS NOT NULL AND kept_until <= ?1").bind(t).run();
  // 7日を すぎた 写真(ピン・のこしている 間・カバーに して いる 写真は 除く)
  // 質問2 の 答え待ち:のせて いない(自分だけ・ひらいただけ)カバーも 今は 消さない(データを 失わない)。だれにも 見せないのは coverOf / coverForViewer が 守る
  out.expired = await del(((await env.DB.prepare("SELECT id, full_key, blur_key, video_key FROM shots WHERE state != 'deleted' AND expires_at <= ?1 AND pinned_at IS NULL AND (kept_until IS NULL OR kept_until <= ?1) AND id NOT IN (SELECT cover_shot_id FROM users WHERE cover_shot_id IS NOT NULL)").bind(t).all<any>()).results ?? []));
  // 段階95:切れた(9:00 を すぎた)・ ひらいた ・ 消えた 1枚の 予告
  out.teasers = Number((await env.DB.prepare("DELETE FROM teasers WHERE expires_at <= ?1 OR shot_id NOT IN (SELECT id FROM shots WHERE state = 'sealed')").bind(t).run()).meta?.changes ?? 0);
  // 段階91:消えた 投稿の コメント ・ シール
  await deletePostSocial(env, "state = 'deleted'");
  // 7日を すぎた DM は D1 から 消す(段階82:写真は 先に R2 から)
  out.messageImages = await deleteDmImages(env, "expires_at <= ?1", t);
  out.messages = Number((await env.DB.prepare("DELETE FROM messages WHERE expires_at <= ?1").bind(t).run()).meta?.changes ?? 0);
  // deleted から 30日
  out.purged = Number((await env.DB.prepare("DELETE FROM shots WHERE state = 'deleted' AND deleted_at <= ?1").bind(iso(new Date(now.getTime() - 30 * 86_400_000))).run()).meta?.changes ?? 0);
  // 招待が 切れたら・止めたら カードも 消す(R2 の og/i/<コード>.jpg)
  const goneInv = (await env.DB.prepare("SELECT code FROM invites WHERE expires_at <= ?1 OR revoked_at IS NOT NULL").bind(t).all<{ code: string }>()).results ?? [];
  if (goneInv.length) await deleteCards(env, goneInv.map((r) => r.code));
  out.inviteCards = goneInv.length;
  await env.DB.prepare("DELETE FROM invites WHERE expires_at <= ?1").bind(t).run();
  out.nameKeys = await backfillNameKeys(env).catch(() => 0);                       // 0014:前から いる 人の 名前の さがす 形(埋まれば 0)
  await pruneRateHits(env, now).catch(() => {});                                  // 回数の 窓ごとに 古い 行を 消す(片づけの しっぱいで 本体を 止めない)
  // 段階52:夜(0:00〜9:00)に ためた 申請 ・ 友だちに なった ・ フォローの 通知を、9:00 すぎの 回で 1人 1通に まとめて 送る
  out.nightDigest = await flushNightQueue(env, now).catch((e) => { console.error(JSON.stringify({ r: "night_digest_err", msg: String(e?.message ?? e).slice(0, 120) })); return 0; });
  return out;
}

/** S118L:5分ごとの cron。Same Minute の 10分が はじまった tz の 人へ 1回 だけ(本体の 片づけは 毎時 5分の runCron) */
export const MOMENT_CRON = "*/5 * * * *";
export async function runMomentTick(env: Env, now: Date): Promise<number> {
  try {
    const n = await runMomentCron(env, now, (uid, w) => sendMomentPush(env, uid, w));
    if (n) console.log(JSON.stringify({ r: "moment", sent: n }));
    return n;
  } catch (e: any) { console.error(JSON.stringify({ r: "moment_err", msg: String(e?.message ?? e).slice(0, 120) })); return 0; }
}

/** 予定の 1回(どの cron かで 分ける)。毎時 5分 = 片づけ ・ 5分ごと = Same Minute */
export async function runScheduled(env: Env, now: Date, cron: string): Promise<void> {
  if (cron === MOMENT_CRON) { await runMomentTick(env, now); return; }
  await runCron(env, now);
}
