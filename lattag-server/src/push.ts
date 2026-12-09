import type { Env } from "./types.ts";
import { sendPushDetailed, type PushNote } from "./apns.ts";
import { wantsPush } from "./prefs.ts";
import { copy } from "./copy.ts";
import { userRow, type UserRow } from "./profile.ts";
import { signedUrl } from "./signing.ts";
import type { Ctx } from "./util.ts";
import { iso } from "./types.ts";
import { isShootingWindow } from "./clock.ts";
import { areFriends, isBlockedEither } from "./policy.ts";

// 通知は 6つだけ:申請が 来た / 友だちに なった / 招待から 友だちに なった / DM が 来た / 公開垢が フォローされた / Trip に 招待された(段階80)。
// 文面に 写真・場所を 入れない。DM だけは 段階82 から 本文を 入れる(ほかの メッセージアプリと 同じ ・ 本人の 希望 ・ v103 の「本文なし」を 上書き)。
// DM の 通知は 題 = 相手の 名前 ・ 本文 = メッセージ(200字まで ・ 写真は「写真」)・ 相手ごとに まとめる ・ mutable-content で 端末の 拡張が 相手の 顔を つける。
export type PushKind = "request" | "accepted" | "invite_accepted" | "dm" | "follow" | "trip_invite";

// 文は 文字列表(copy.ja.json)から 出す。アプリと 同じ 表(F-Z-05)。
export const PUSH_TEXT: Record<PushKind, (name: string) => { title: string; body: string }> = {
  request: (n) => ({ title: copy("push.title"), body: copy("push.request", { name: n }) }),
  accepted: (n) => ({ title: copy("push.title"), body: copy("friend.became", { name: n }) }),      // アプリの 中の 文と 同じ
  invite_accepted: (n) => ({ title: copy("push.title"), body: copy("push.inviteAccepted", { name: n }) }),
  dm: (n) => ({ title: copy("push.title"), body: copy("push.dm", { name: n }) }),
  follow: (n) => ({ title: copy("push.title"), body: copy("push.follow", { name: n }) }),
  trip_invite: (n) => ({ title: copy("push.title"), body: copy("push.tripInvite", { name: n }) }),      // Trip の 名前は 入れない
};

/** 夜の まとめ(段階52)。押すと アプリが ひらく だけ(fromUid なし) */
export const NIGHT_DIGEST_KIND = "night_digest";
export type SentKind = PushKind | typeof NIGHT_DIGEST_KIND;

/** テスト用:通知の 送り先を 差しかえる(本番では 使わない)。fromUid = 押した 時に 開く 相手(F-F-09)・ note = 端末に 送る 中身 */
let sink: ((toUid: string, kind: SentKind, fromName: string, fromUid?: string, note?: PushNote) => void) | null = null;
export function setPushSink(f: typeof sink) { sink = f; }

/**
 * 段階52:夜(受ける 人の 0:00〜9:00)は 鳴らさず ためて、9:00 すぎの cron で 1通に まとめる 種類。
 * DM は 会話 なので 今までどおり すぐ(段階81:アプリの 入口を ひらいた ・ 設定の「メッセージ」で 止まる)。
 */
export const NIGHT_HOLD_KINDS: ReadonlySet<PushKind> = new Set<PushKind>(["request", "accepted", "invite_accepted", "follow", "trip_invite"]);
/** テスト用:夜の ためを 止める(本物の 時計で 動く 古い テストが 夜中に 落ちない ように harness が 切る)。本番は いつも オン */
let nightHold = true;
export function setNightHold(on: boolean) { nightHold = on; }

async function tzOfUser(env: Env, uid: string): Promise<string> {
  return (await env.DB.prepare("SELECT tz FROM users WHERE uid = ?1").bind(uid).first<{ tz: string }>())?.tz ?? "Asia/Tokyo";
}

/** 申告と ちがう 宛先(開発用 ↔ 本番用)で 通った 時だけ、端末の env を 正しい 方に 直す */
export async function healDeviceEnv(env: Env, uid: string, token: string, claimed: string, used: string): Promise<boolean> {
  if (!used || used === claimed) return false;
  await env.DB.prepare("UPDATE devices SET env = ?3 WHERE uid = ?1 AND token = ?2").bind(uid, token, used).run();
  return true;
}

/** 段階82:DM の 通知に 足す 物(文 ・ まとめる 単位 ・ 拡張を 通す ・ 拡張が 読む 名前と 顔) */
export interface PushExtra { text?: { title: string; body: string }; threadId?: string; mutable?: boolean; data?: Record<string, string> }

/** 段階82:DM の 通知の 本文の 上限(字 ・ 絵文字も 1字) */
export const DM_PUSH_MAX = 200;

/** 段階82:DM の 通知の 文。題 = 相手の 名前 ・ 本文 = メッセージ(200字で 切って「…」)・ 写真 だけ = 「写真」 */
export function dmPushText(name: string, text: string | null): { title: string; body: string } {
  const t = (text ?? "").trim();
  if (!t) return { title: name, body: copy("push.dmPhoto") };
  const chars = Array.from(t);
  return { title: name, body: chars.length > DM_PUSH_MAX ? chars.slice(0, DM_PUSH_MAX - 1).join("") + "…" : t };
}

/** 段階82:DM の 通知の 中身(相手ごとに まとめる ・ 拡張が 顔を つける)。顔の URL は 10分の 署名つき(アイコンが 無い 人は 入れない) */
export async function dmPushExtra(env: Env, from: UserRow | null, fromUid: string, text: string | null, now: Date): Promise<PushExtra> {
  const name = from?.display_name ?? "Friend";
  const avatar = from?.avatar_key ? await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, from.avatar_key, now) : null;
  return { text: dmPushText(name, text), threadId: `dm.${fromUid}`, mutable: true, data: { senderName: name, ...(avatar ? { senderAvatar: avatar } : {}) } };
}

export async function notify(env: Env, toUid: string, kind: PushKind, fromName: string, fromUid?: string, now: Date = new Date(), extra?: PushExtra): Promise<void> {
  if (!(await wantsPush(env, toUid, kind))) return;                       // F-G-02:設定で オフに した 種類は 送らない
  // 段階52:夜は ためる(同じ 人 ・ 同じ 種類は 1つ)。9:00 すぎの cron(flushNightQueue)が 送る
  if (nightHold && fromUid && NIGHT_HOLD_KINDS.has(kind) && !isShootingWindow(now, await tzOfUser(env, toUid))) {
    await env.DB.prepare("INSERT OR IGNORE INTO push_queue (to_uid, kind, from_uid, created_at) VALUES (?1,?2,?3,?4)").bind(toUid, kind, fromUid, iso(now)).run();
    return;
  }
  await deliver(env, toUid, kind, extra?.text ?? PUSH_TEXT[kind](fromName), fromName, fromUid, extra);
}

/** 端末に 送る(テストでは sink へ)。text は もう 文に した 物 */
async function deliver(env: Env, toUid: string, kind: SentKind, text: { title: string; body: string }, fromName: string, fromUid?: string, extra?: PushExtra): Promise<void> {
  const note: PushNote = { ...text, kind, fromUid, ...(extra?.threadId ? { threadId: extra.threadId } : {}), ...(extra?.mutable ? { mutable: true } : {}), ...(extra?.data ? { data: extra.data } : {}) };
  if (sink) { sink(toUid, kind, fromName, fromUid, note); return; }
  const rows = await env.DB.prepare("SELECT token, env FROM devices WHERE uid = ?1").bind(toUid).all<{ token: string; env: string }>();
  // F-D-17:端末ごとに 同時に 送る(1台ずつ 待たない)。1台の しっぱいで ほかを 止めない
  await Promise.all((rows.results ?? []).map(async (d) => {
    try {
      const r = await sendPushDetailed(env, d, note);
      console.log(JSON.stringify({ r: "push", kind, to: toUid.slice(0, 6), env: d.env, result: r.result, reason: r.reason, status: r.status }));      // 届いたか あとで 見られる(トークンは 出さない)
      if (r.result === "gone") await env.DB.prepare("DELETE FROM devices WHERE uid = ?1 AND token = ?2").bind(toUid, d.token).run();
      // 申告と ちがう 宛先で 通った(開発用 ↔ 本番用)→ 次から 正しい 宛先に する
      else if (r.result === "ok") await healDeviceEnv(env, toUid, d.token, d.env, r.usedEnv);
    } catch (e) { console.error(pushErrorLine(kind, e)); }                 // 通知の しっぱい(時間切れ も)で 本体を こわさない ・ 1行 のこす
  }));
}

/** 通知の しっぱいの 1行(種類と 短い 理由 だけ。トークン ・ 端末 ・ uid は 入れない) */
export function pushErrorLine(kind: string, e: unknown): string {
  const name = e instanceof Error ? e.name : "Error";
  const msg = String(e instanceof Error ? e.message : e).slice(0, 120);
  return JSON.stringify({ r: "push_err", kind, err: name, msg });
}

/**
 * F-D-17:通知は 返事の あとに 送る(押した 人を APNs の 遅さで 待たせない)。
 * Worker では waitUntil で 後ろに 回す。executionCtx が ない 所(テスト)では その場で 待つ。
 */
export async function notifyLater(c: Ctx, toUid: string, kind: PushKind, fromUid: string, opts: { dmText?: string | null } = {}): Promise<void> {
  const job = (async () => {
    try {
      const now = nowOf(c), from = await userRow(c.env, fromUid);
      // 段階82:DM は 本文 ・ 相手の 名前と 顔(写真 だけの 1通は dmText = null →「写真」)
      const extra = kind === "dm" && "dmText" in opts ? await dmPushExtra(c.env, from, fromUid, opts.dmText ?? null, now) : undefined;
      await notify(c.env, toUid, kind, from?.display_name ?? "Friend", fromUid, now, extra);
    }
    catch (e) { console.error(pushErrorLine(kind, e)); }                   // 通知の しっぱいで 本体を こわさない ・ 1行 のこす
  })();
  let ctx: { waitUntil(p: Promise<unknown>): void } | null = null;
  try { ctx = c.executionCtx; } catch { ctx = null; }
  if (ctx) ctx.waitUntil(job); else await job;
}

/** リクエストの 時刻(X-Debug-Now を 通した 物)。テストで 作る { env } だけの c では 本物の 時刻 */
function nowOf(c: Ctx): Date {
  try { const n = c.get("now"); if (n instanceof Date) return n; } catch { /* c.get が ない */ }
  return new Date();
}

/** ためた 1件が 今も 本当か(朝までに 取り消し ・ ブロック ・ 退会 ・ 鍵に した 物は 送らない = うそを 言わない) */
async function stillTrue(env: Env, toUid: string, kind: string, fromUid: string): Promise<boolean> {
  if (!(await userRow(env, fromUid))) return false;                                        // 退会 ・ BAN
  if (await isBlockedEither(env, toUid, fromUid)) return false;
  if (kind === "request") return !!(await env.DB.prepare("SELECT 1 x FROM friend_requests WHERE from_uid = ?1 AND to_uid = ?2 AND status = 'pending'").bind(fromUid, toUid).first());
  if (kind === "accepted" || kind === "invite_accepted") return await areFriends(env, toUid, fromUid);
  if (kind === "follow") return !!(await env.DB.prepare("SELECT 1 x FROM follows WHERE follower = ?1 AND followee = ?2").bind(fromUid, toUid).first());
  if (kind === "trip_invite") return (await areFriends(env, toUid, fromUid)) && !!(await env.DB.prepare("SELECT 1 x FROM trip_friend_invites WHERE from_uid = ?1 AND to_uid = ?2 LIMIT 1").bind(fromUid, toUid).first());
  return false;
}

/**
 * 段階52:夜に ためた 通知を 朝に 送る(cron)。受ける 人の 時間で 9:00 を すぎた 人の 分だけ。
 * 1件 → ふつうの 文(名前 ・ 押すと その 人へ)、2件 以上 → まとめの 1通(数も 名前も 出さない)。送った 通知の 数を 返す
 */
export async function flushNightQueue(env: Env, now: Date): Promise<number> {
  const people = (await env.DB.prepare("SELECT DISTINCT to_uid FROM push_queue").all<{ to_uid: string }>()).results ?? [];
  let sent = 0;
  for (const { to_uid } of people) {
    if (!isShootingWindow(now, await tzOfUser(env, to_uid))) continue;                       // まだ 夜(ちがう 時間帯の 人)
    const items = (await env.DB.prepare("SELECT kind, from_uid FROM push_queue WHERE to_uid = ?1 ORDER BY created_at").bind(to_uid).all<{ kind: PushKind; from_uid: string }>()).results ?? [];
    await env.DB.prepare("DELETE FROM push_queue WHERE to_uid = ?1").bind(to_uid).run();      // 先に 消す(しっぱいしても 2回 鳴らさない)
    if (!(await userRow(env, to_uid))) continue;                                              // 退会 ・ BAN
    const live: { kind: PushKind; from_uid: string }[] = [];
    for (const it of items) if (NIGHT_HOLD_KINDS.has(it.kind) && (await wantsPush(env, to_uid, it.kind)) && (await stillTrue(env, to_uid, it.kind, it.from_uid))) live.push(it);
    if (!live.length) continue;
    try {
      if (live.length === 1) {
        const one = live[0];
        const name = (await userRow(env, one.from_uid))?.display_name ?? "Friend";
        await deliver(env, to_uid, one.kind, PUSH_TEXT[one.kind](name), name, one.from_uid);
      } else {
        await deliver(env, to_uid, NIGHT_DIGEST_KIND, { title: copy("push.title"), body: copy("s52_push.nightDigest") }, "");
      }
      sent++;
    } catch (e) { console.error(pushErrorLine(NIGHT_DIGEST_KIND, e)); }
  }
  return sent;
}
