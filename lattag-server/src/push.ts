import type { Env } from "./types.ts";
import { sendPushDetailed } from "./apns.ts";
import { wantsPush } from "./prefs.ts";
import { copy } from "./copy.ts";

// 通知は 4つだけ:申請が 来た / 友だちに なった / 招待から 友だちに なった / DM が 来た。
// 文面に 写真・場所・DM の 本文を 入れない(ロック画面で 人に 読まれない ように)。
export type PushKind = "request" | "accepted" | "invite_accepted" | "dm";

// 文は 文字列表(copy.ja.json)から 出す。アプリと 同じ 表(F-Z-05)。
export const PUSH_TEXT: Record<PushKind, (name: string) => { title: string; body: string }> = {
  request: (n) => ({ title: copy("push.title"), body: copy("push.request", { name: n }) }),
  accepted: (n) => ({ title: copy("push.title"), body: copy("friend.became", { name: n }) }),      // アプリの 中の 文と 同じ
  invite_accepted: (n) => ({ title: copy("push.title"), body: copy("push.inviteAccepted", { name: n }) }),
  dm: (n) => ({ title: copy("push.title"), body: copy("push.dm", { name: n }) }),
};

/** テスト用:通知の 送り先を 差しかえる(本番では 使わない) */
let sink: ((toUid: string, kind: PushKind, fromName: string) => void) | null = null;
export function setPushSink(f: typeof sink) { sink = f; }

/** 申告と ちがう 宛先(開発用 ↔ 本番用)で 通った 時だけ、端末の env を 正しい 方に 直す */
export async function healDeviceEnv(env: Env, uid: string, token: string, claimed: string, used: string): Promise<boolean> {
  if (!used || used === claimed) return false;
  await env.DB.prepare("UPDATE devices SET env = ?3 WHERE uid = ?1 AND token = ?2").bind(uid, token, used).run();
  return true;
}

export async function notify(env: Env, toUid: string, kind: PushKind, fromName: string): Promise<void> {
  if (!(await wantsPush(env, toUid, kind))) return;                       // F-G-02:設定で オフに した 種類は 送らない
  if (sink) { sink(toUid, kind, fromName); return; }
  const rows = await env.DB.prepare("SELECT token, env FROM devices WHERE uid = ?1").bind(toUid).all<{ token: string; env: string }>();
  const text = PUSH_TEXT[kind](fromName);
  for (const d of rows.results ?? []) {
    try {
      const r = await sendPushDetailed(env, d, { ...text, kind });
      console.log(JSON.stringify({ r: "push", kind, to: toUid.slice(0, 6), env: d.env, result: r.result, reason: r.reason, status: r.status }));      // 届いたか あとで 見られる(トークンは 出さない)
      if (r.result === "gone") await env.DB.prepare("DELETE FROM devices WHERE uid = ?1 AND token = ?2").bind(toUid, d.token).run();
      // 申告と ちがう 宛先で 通った(開発用 ↔ 本番用)→ 次から 正しい 宛先に する
      else if (r.result === "ok") await healDeviceEnv(env, toUid, d.token, d.env, r.usedEnv);
    } catch { /* 通知の しっぱいで 本体を こわさない */ }
  }
}
