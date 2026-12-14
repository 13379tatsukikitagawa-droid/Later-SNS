import type { Env } from "./types.ts";
import { sendPushDetailed, type PushNote } from "./apns.ts";
import { wantsPush } from "./prefs.ts";
import { copy } from "./copy.ts";
import { userRow, type UserRow } from "./profile.ts";
import { signedUrl, URL_TTL_SEC } from "./signing.ts";
import type { Ctx } from "./util.ts";
import { iso } from "./types.ts";
import { isShootingWindow } from "./clock.ts";
import { areFriends, isBlockedEither } from "./policy.ts";
import { mutesPostNow, type MomentWindow } from "./moment.ts";
import en from "./copy.en.json" with { type: "json" };

// 通知は 6つだけ:申請が 来た / 友だちに なった / 招待から 友だちに なった / DM が 来た / 公開垢が フォローされた / Trip に 招待された(段階80)。
// 文面に 写真・場所を 入れない。DM だけは 段階82 から 本文を 入れる(ほかの メッセージアプリと 同じ ・ 本人の 希望 ・ v103 の「本文なし」を 上書き)。
// DM の 通知は 題 = 相手の 名前 ・ 本文 = メッセージ(200字まで ・ 写真は「写真」)・ 相手ごとに まとめる ・ mutable-content で 端末の 拡張が 相手の 顔を つける。
// 段階91:友だちの 投稿(post)・ 自分の 投稿への コメント(comment)を 足した。
// 人から 来る 通知は ぜんぶ 同じ 形(sendFriendPush):題 = 相手の 名前 ・ 本文 = 中身 ・ mutable-content で 端末の 拡張が 相手の 顔を つける(通信通知)。
export type PushKind = "request" | "accepted" | "invite_accepted" | "dm" | "follow" | "trip_invite" | "post" | "comment" | "deco";

// 文は 文字列表(copy.ja.json)から 出す。アプリと 同じ 表(F-Z-05)。
export const PUSH_TEXT: Record<PushKind, (name: string) => { title: string; body: string }> = {
  request: (n) => ({ title: copy("push.title"), body: copy("push.request", { name: n }) }),
  accepted: (n) => ({ title: copy("push.title"), body: copy("friend.became", { name: n }) }),      // アプリの 中の 文と 同じ
  invite_accepted: (n) => ({ title: copy("push.title"), body: copy("push.inviteAccepted", { name: n }) }),
  dm: (n) => ({ title: copy("push.title"), body: copy("push.dm", { name: n }) }),
  follow: (n) => ({ title: copy("push.title"), body: copy("push.follow", { name: n }) }),
  trip_invite: (n) => ({ title: copy("push.title"), body: copy("push.tripInvite", { name: n }) }),      // Trip の 名前は 入れない
  post: (n) => ({ title: n, body: copy("push.f.post") }),
  comment: (n) => ({ title: n, body: copy("push.f.comment") }),
  deco: (n) => ({ title: n, body: copy("push.f.deco") }),            // 段階109:デコられた
};

/** 段階91:人の 通知の 本文(題は 相手の 名前)。写真 ・ 場所は 入れない */
export const FRIEND_PUSH_BODY: Record<PushKind, () => string> = {
  request: () => copy("push.f.request"),
  accepted: () => copy("push.f.accepted"),
  invite_accepted: () => copy("push.f.inviteAccepted"),
  dm: () => copy("push.f.dm"),
  follow: () => copy("push.f.follow"),
  trip_invite: () => copy("push.f.tripInvite"),
  post: () => copy("push.f.post"),
  comment: () => copy("push.f.comment"),
  deco: () => copy("push.f.deco"),
};

/** 夜の まとめ(段階52)。押すと アプリが ひらく だけ(fromUid なし) */
export const NIGHT_DIGEST_KIND = "night_digest";
/** S118L:First Take(1日 1回 ・ みんな 同じ 10分)。人から では ない ・ 押すと 撮る 画面 */
export const MOMENT_KIND = "moment";
export type SentKind = PushKind | typeof NIGHT_DIGEST_KIND | typeof MOMENT_KIND;

/** テスト用:通知の 送り先を 差しかえる(本番では 使わない)。fromUid = 押した 時に 開く 相手(F-F-09)・ note = 端末に 送る 中身 */
let sink: ((toUid: string, kind: SentKind, fromName: string, fromUid?: string, note?: PushNote) => void) | null = null;
export function setPushSink(f: typeof sink) { sink = f; }

/**
 * 段階52:夜(受ける 人の 0:00〜9:00)は 鳴らさず ためて、9:00 すぎの cron で 1通に まとめる 種類。
 * DM は 会話 なので 今までどおり すぐ(段階81:アプリの 入口を ひらいた ・ 設定の「メッセージ」で 止まる)。
 */
export const NIGHT_HOLD_KINDS: ReadonlySet<PushKind> = new Set<PushKind>(["request", "accepted", "invite_accepted", "follow", "trip_invite"]);
/** 段階91:夜(受ける 人の 0:00〜9:00)は 送らない 種類(朝に まとめても もう 古い = ためない)。友だちの 投稿 */
export const NIGHT_DROP_KINDS: ReadonlySet<PushKind> = new Set<PushKind>(["post"]);
/** 段階91:受ける 人が ミュートした 相手からは 送らない 種類(ミュート = その 人の 投稿が 見えない) */
export const MUTE_KINDS: ReadonlySet<PushKind> = new Set<PushKind>(["post", "comment", "deco"]);
/** 段階91:端末の 拡張が 顔を とる URL の 期限(APNs が 少し おくれて 届いても とれる ように 1時間。中身は 友だちに 見える アイコン だけ) */
export const PUSH_AVATAR_TTL_MS = 60 * 60_000;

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
export interface PushExtra { text?: { title: string; body: string }; threadId?: string; mutable?: boolean; data?: Record<string, string>; expiresAt?: number }

/** 段階82:DM の 通知の 本文の 上限(字 ・ 絵文字も 1字) */
export const DM_PUSH_MAX = 200;

/** 段階82:DM の 通知の 文。題 = 相手の 名前 ・ 本文 = メッセージ(200字で 切って「…」)・ 写真 だけ = 「写真」 */
export function dmPushText(name: string, text: string | null): { title: string; body: string } {
  const t = (text ?? "").trim();
  if (!t) return { title: name, body: copy("push.dmPhoto") };
  const chars = Array.from(t);
  return { title: name, body: chars.length > DM_PUSH_MAX ? chars.slice(0, DM_PUSH_MAX - 1).join("") + "…" : t };
}

/** 段階82:DM の 通知の 中身(相手ごとに まとめる ・ 拡張が 顔を つける)。段階91 から friendPushExtra の 1つ */
export async function dmPushExtra(env: Env, from: UserRow | null, fromUid: string, text: string | null, now: Date): Promise<PushExtra> {
  return friendPushExtra(env, from, { kind: "dm", fromUid, body: dmPushText(from?.display_name ?? "Friend", text).body }, now);
}

/** 段階91:人から 来る 通知の 中身(sendFriendPush に わたす 物) */
export interface FriendPushOpts {
  kind: PushKind;
  fromUid: string;
  /** 本文(省略 = 種類ごとの 決まった 文)。200字で 切る。写真 ・ 場所は 入れない */
  body?: string | null;
  /** まとめる 単位 = 会話(省略 = DM は dm.<相手> ・ ほかは p.<相手>) */
  threadId?: string;
  /** グループの 会話の 名前(Trip の 名前 など)。ある 時は 端末で グループの 通信通知 */
  group?: string;
  /** 押した 時の 行き先に 使う 値(shotId ・ tripId など)。aps の 外に 入る */
  data?: Record<string, string>;
}

/** 段階91:本文を 200字で 切る(絵文字も 1字) */
export function clipPushBody(t: string): string {
  const chars = Array.from(t.trim());
  return chars.length > DM_PUSH_MAX ? chars.slice(0, DM_PUSH_MAX - 1).join("") + "…" : chars.join("");
}

/** 段階91:会話の 印(DM は 前と 同じ dm.<相手>) */
export function friendThreadId(kind: PushKind, fromUid: string): string {
  return kind === "dm" ? `dm.${fromUid}` : `p.${fromUid}`;
}

/**
 * 段階91:人から 来る 通知の 中身。題 = 相手の 名前 ・ 本文 ・ mutable-content ・ 拡張が 読む lt.* の 値
 *  lt.kind ・ lt.from(相手の uid)・ lt.name ・ lt.avatar(1時間の 署名つき URL ・ アイコンが 無い 人は なし)・ lt.thread ・ lt.group(グループ名)
 *  DM は 古い アプリの ために senderName ・ senderAvatar も 入れる(段階82)
 */
export async function friendPushExtra(env: Env, from: UserRow | null, o: FriendPushOpts, now: Date): Promise<PushExtra> {
  const name = from?.display_name ?? "Friend";
  const avatar = from?.avatar_key ? await signedUrl(env.API_ORIGIN, env.MEDIA_SIGNING_SECRET, from.avatar_key, new Date(now.getTime() + PUSH_AVATAR_TTL_MS - URL_TTL_SEC * 1000)) : null;
  const thread = o.threadId ?? friendThreadId(o.kind, o.fromUid);
  const body = o.body && o.body.trim() ? clipPushBody(o.body) : FRIEND_PUSH_BODY[o.kind]();
  const data: Record<string, string> = { ...(o.data ?? {}), "lt.kind": o.kind, "lt.from": o.fromUid, "lt.name": name, "lt.thread": thread };
  if (avatar) data["lt.avatar"] = avatar;
  if (o.group && o.group.trim()) data["lt.group"] = Array.from(o.group.trim()).slice(0, 60).join("");
  if (o.kind === "dm") { data.senderName = name; if (avatar) data.senderAvatar = avatar; }
  return { text: { title: name, body }, threadId: thread, mutable: true, data };
}

export async function notify(env: Env, toUid: string, kind: PushKind, fromName: string, fromUid?: string, now: Date = new Date(), extra?: PushExtra): Promise<void> {
  if (!(await wantsPush(env, toUid, kind))) return;                       // F-G-02:設定で オフに した 種類は 送らない
  if (NIGHT_DROP_KINDS.has(kind)) {
    const tz = await tzOfUser(env, toUid);
    if (!isShootingWindow(now, tz)) return;                                   // 段階91:夜の 投稿通知は 送らない
    if (kind === "post" && mutesPostNow(now, tz)) return;                     // S118L:First Take の 10分の 間は「投稿しました」を 鳴らさない(みんな 撮って いる)
  }
  // 段階52:夜は ためる(同じ 人 ・ 同じ 種類は 1つ)。9:00 すぎの cron(flushNightQueue)が 送る
  if (nightHold && fromUid && NIGHT_HOLD_KINDS.has(kind) && !isShootingWindow(now, await tzOfUser(env, toUid))) {
    await env.DB.prepare("INSERT OR IGNORE INTO push_queue (to_uid, kind, from_uid, created_at) VALUES (?1,?2,?3,?4)").bind(toUid, kind, fromUid, iso(now)).run();
    return;
  }
  await deliver(env, toUid, kind, extra?.text ?? PUSH_TEXT[kind](fromName), fromName, fromUid, extra);
}

/**
 * S118L:First Take の 通知(題 = First Take ・ 本文は 日本語。英語の 端末は 拡張が lt.en の 文に かえる)。
 * 押すと 撮る 画面。10分が おわったら 届けない(apns-expiration)。集中モードは やぶらない(time-sensitive に しない)
 */
export async function sendMomentPush(env: Env, toUid: string, w: MomentWindow): Promise<void> {
  await deliver(env, toUid, MOMENT_KIND, { title: copy("s118_moment.title"), body: copy("s118_moment.push") }, "", undefined, {
    threadId: MOMENT_KIND, mutable: true, expiresAt: Math.floor(w.end.getTime() / 1000),
    data: { "lt.en.title": (en as Record<string, string>)["s118_moment.title"], "lt.en.body": (en as Record<string, string>)["s118_moment.push"], "lt.moment.end": w.end.toISOString() },
  });
}

/** 端末に 送る(テストでは sink へ)。text は もう 文に した 物 */
async function deliver(env: Env, toUid: string, kind: SentKind, text: { title: string; body: string }, fromName: string, fromUid?: string, extra?: PushExtra): Promise<void> {
  const note: PushNote = { ...text, kind, fromUid, ...(extra?.threadId ? { threadId: extra.threadId } : {}), ...(extra?.mutable ? { mutable: true } : {}), ...(extra?.data ? { data: extra.data } : {}), ...(extra?.expiresAt ? { expiresAt: extra.expiresAt } : {}) };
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
  // 段階82:DM は 本文(写真 だけの 1通は dmText = null →「写真」)。段階91:ほかも 同じ 人の 通知の 形
  const body = kind === "dm" && "dmText" in opts ? dmPushText("", opts.dmText ?? null).body : undefined;
  await sendFriendPush(c, toUid, { kind, fromUid, body });
}

/**
 * 段階91:人から 来る 通知を 送る(1つの 入口)。返事の あとに 回す(waitUntil)・ しっぱいしても 本体を こわさない。
 * 自分 ・ ブロック(どちらから でも)・ 退会 ・ BAN の 相手からは 送らない。投稿 ・ コメント ・ ステッカーは ミュートした 相手からも 送らない。
 * 設定の オフ ・ 夜の ため(申請 など)・ 夜は 送らない(投稿)は notify が 見る。
 * 例:await sendFriendPush(c, ownerUid, { kind: "comment", fromUid: me, body: text, data: { shotId } })
 */
export async function sendFriendPush(c: Ctx, toUid: string, o: FriendPushOpts): Promise<void> {
  await later(c, o.kind, () => friendPushNow(c.env, toUid, o, nowOf(c)));
}

/** 段階91:友だちが 1枚 のせた → 友だち みんなへ(写真は 入れない ・ 本文は「First Takeを投稿しました」/「First Takeの動画を投稿しました」(S117F)) */
export async function notifyFriendsPosted(c: Ctx, ownerUid: string, shot: { id: string; kind?: string | null }): Promise<void> {
  await later(c, "post", async () => {
    const now = nowOf(c);
    const rows = (await c.env.DB.prepare("SELECT CASE WHEN uid_a = ?1 THEN uid_b ELSE uid_a END AS uid FROM friendships WHERE uid_a = ?1 OR uid_b = ?1").bind(ownerUid).all<{ uid: string }>()).results ?? [];
    const body = copy(shot.kind === "video" ? "push.f.postVideo" : "push.f.post");
    for (const r of rows) {
      try { await friendPushNow(c.env, r.uid, { kind: "post", fromUid: ownerUid, body, threadId: `post.${ownerUid}`, data: { shotId: shot.id } }, now); }
      catch (e) { console.error(pushErrorLine("post", e)); }
    }
  });
}

async function friendPushNow(env: Env, toUid: string, o: FriendPushOpts, now: Date): Promise<void> {
  if (!toUid || toUid === o.fromUid) return;
  if (await isBlockedEither(env, toUid, o.fromUid)) return;
  if (MUTE_KINDS.has(o.kind) && (await env.DB.prepare("SELECT 1 x FROM mutes WHERE muter = ?1 AND muted = ?2").bind(toUid, o.fromUid).first())) return;
  const from = await userRow(env, o.fromUid);
  if (!from) return;                                                        // 退会 ・ BAN
  await notify(env, toUid, o.kind, from.display_name, o.fromUid, now, await friendPushExtra(env, from, o, now));
}

/** F-D-17:Worker では waitUntil で 後ろに 回す。executionCtx が ない 所(テスト)では その場で 待つ */
async function later(c: Ctx, kind: string, f: () => Promise<void>): Promise<void> {
  const job = (async () => { try { await f(); } catch (e) { console.error(pushErrorLine(kind, e)); } })();     // 通知の しっぱいで 本体を こわさない ・ 1行 のこす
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
        const from = await userRow(env, one.from_uid);
        const extra = await friendPushExtra(env, from, { kind: one.kind, fromUid: one.from_uid }, now);      // 段階91:朝の 1件も 相手の 顔 + 名前
        await deliver(env, to_uid, one.kind, extra.text!, from?.display_name ?? "Friend", one.from_uid, extra);
      } else {
        await deliver(env, to_uid, NIGHT_DIGEST_KIND, { title: copy("push.title"), body: copy("s52_push.nightDigest") }, "");
      }
      sent++;
    } catch (e) { console.error(pushErrorLine(NIGHT_DIGEST_KIND, e)); }
  }
  return sent;
}
