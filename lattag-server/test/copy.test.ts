// 文字列表(1つ)の テスト(F-Z-05)。表は src/copy.ja.json。アプリは 同じ 表から Shared/LTCopy.swift を 作る。
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { COPY_TABLE, copy } from "../src/copy.ts";
import { PUSH_TEXT } from "../src/push.ts";

// 使わない 言葉(質問11 で えらばなかった 呼び方は 答えの あとに 足す)。「こま」は「ここまで」「こまかい」を 外す
// 2026-12-12(ユーザーの 依頼:BeReal と 同じ 言い方):「申請」→「追加」・「友だちリクエスト」を 使う ので「リクエスト」は 禁止語から 外し、「申請」を 入れる
export const BANNED = /なかま|申請|(?<!こ)こま(?![かっるりられろせすし])/;
// わかち書き:日本語の あいだ(と 日本語と 英数字の あいだ)の 空白
const JA = "[\\u3040-\\u30FF\\u3400-\\u9FFF\\uFF66-\\uFF9F々〆]";
export const WAKACHI = new RegExp(`${JA}[ \\u3000]+(?:${JA}|[A-Za-z0-9])|[A-Za-z0-9][ \\u3000]+${JA}`);

const entries = Object.entries(COPY_TABLE).filter(([k]) => !k.startsWith("_"));

test("文字列表:使わない 言葉(なかま ・ 申請 ・ こま)が ない", () => {
  const hits = entries.filter(([, v]) => BANNED.test(v)).map(([k]) => k);
  assert.deepEqual(hits, []);
});

test("文字列表:わかち書き しない(文は つめて 書く)", () => {
  const hits = entries.filter(([, v]) => WAKACHI.test(v)).map(([k, v]) => `${k}: ${v}`);
  assert.deepEqual(hits, []);
});

// S118N(2026-12-14 ユーザーの 依頼:BeReal と 同じ ふつうの 日本語):漢字で 書く 言葉を ひらがなで 書かない
export const KANA_WORDS = /きのう|きょう(?!だい)|あした|ひら[いかきくけこ]|友だち|ともだち|えら[ばびぶべぼん]|さが[さしすせそ]|とじ[てたるま]|つく[らりるれろっ]|ぬけ|のこ[らりるれろっ]/;

test("文字列表:漢字で 書く 言葉(昨日 ・ 今日 ・ 明日 ・ 開く ・ 友達 …)を ひらがなで 書かない", () => {
  const hits = entries.filter(([, v]) => KANA_WORDS.test(v)).map(([k, v]) => `${k}: ${v}`);
  assert.deepEqual(hits, []);
});

test("目の テスト:わかち書きと 禁止語の 見つけ方", () => {
  for (const s of ["Apple で つづける", "長押しで 撮る", "9:00 に ひらく", "あと 10分"]) assert.ok(WAKACHI.test(s), s);
  for (const s of ["Appleでつづける", "きのうの投稿はここまで · 次は、あしたの9:00", "GOOD MORNING", "1/3 · 9:00"]) assert.ok(!WAKACHI.test(s), s);
  for (const s of ["3こま", "のこり2こま", "なかまと", "友だち申請"]) assert.ok(BANNED.test(s), s);
  for (const s of ["今日は、ここまで", "こまかい", "こまった"]) assert.ok(!BANNED.test(s), s);
});

test("通知の 文は 文字列表から 出す(題は Lattag ・ 4種)", () => {
  assert.deepEqual(PUSH_TEXT.request("ゆい"), { title: "Lattag", body: "ゆいから友達リクエストが届きました" });
  assert.deepEqual(PUSH_TEXT.accepted("ゆい"), { title: "Lattag", body: "ゆいと友達になりました" });
  assert.deepEqual(PUSH_TEXT.invite_accepted("ゆい"), { title: "Lattag", body: "ゆいがLattagに来ました。友達になりました" });
  assert.deepEqual(PUSH_TEXT.dm("ゆい"), { title: "Lattag", body: "ゆいからメッセージ" });
  for (const k of ["request", "accepted", "invite_accepted", "dm"] as const) {
    const key = ({ request: "push.request", accepted: "friend.became", invite_accepted: "push.inviteAccepted", dm: "push.dm" } as const)[k];
    assert.equal(PUSH_TEXT[k]("ゆい").body, copy(key, { name: "ゆい" }));
  }
});

test("差しこみは 1回だけ(名前の 中の {name} を もう一度 ひらかない)", () => {
  assert.equal(copy("friend.became", { name: "{name}" }), "{name}と友達になりました");
  assert.equal(copy("friend.became"), "{name}と友達になりました");
});

test("アプリの Shared/LTCopy.swift は この 表と 同じ(scripts/gen_copy.py で 作る)", () => {
  const swift = readFileSync(join(dirname(fileURLToPath(import.meta.url)), "../../Shared/LTCopy.swift"), "utf8");
  const lit = (s: string) => JSON.stringify(s).slice(1, -1).replace(/\\u([0-9a-fA-F]{4})/g, (_, h: string) => `\\u{${h}}`);
  const missing = entries.filter(([k, v]) => !swift.includes(`"${lit(k)}": "${lit(v)}",`)).map(([k]) => k);
  assert.deepEqual(missing, []);
  // 日本語の 表 だけ 数える(あとに 英語の 表 tableEN が 同じ キーで 続く)
  const jaPart = swift.split("static let tableEN")[0];
  const count = (jaPart.match(/^ {8}"[^"]+": "/gm) ?? []).length;
  assert.equal(count, entries.length);
});
