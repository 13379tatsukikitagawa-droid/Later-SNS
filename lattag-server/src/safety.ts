// 段階52:年齢(決定 6)・ 表示名の なりすまし ・ 通報で 公開から 外す(決定 7)。ルートから 呼ぶ 小さな 関数だけ。
import type { Env } from "./types.ts";
import { iso } from "./types.ts";
import { localParts } from "./clock.ts";
import { canSeeShotFull, type ShotRow } from "./policy.ts";

/** 年齢 ・ 年の 区切りは 日本時間(決定 1:出す 国は 日本だけ) */
const AGE_TZ = "Asia/Tokyo";
export const ADULT_AGE = 18;
export const BIRTH_YEAR_MIN = 1900;

export const thisYear = (now: Date) => localParts(now, AGE_TZ).year;

/** 生まれ年として 受けて よいか(4桁 ・ 1900〜今年) */
export const isBirthYear = (y: unknown, now: Date): y is number =>
  typeof y === "number" && Number.isInteger(y) && y >= BIRTH_YEAR_MIN && y <= thisYear(now);

/**
 * 18歳 以上か。生まれ年 だけ なので、今年の 誕生日が まだ かも しれない と 考えて 少なめに 数える
 * (今年 − 生まれ年 − 1 ≥ 18)。空(まだ 聞いて いない)は false
 */
export function isAdultBirthYear(y: number | null | undefined, now: Date): boolean {
  if (y == null || !Number.isInteger(y)) return false;
  return y <= maxAdultBirthYear(now);
}
/** 18歳 以上と 言える いちばん 新しい 生まれ年(今年 − 1 − 18)。SQL で 公開垢を しぼる 時に 使う(policy.ts の isPublicAccount) */
export const maxAdultBirthYear = (now: Date) => thisYear(now) - 1 - ADULT_AGE;

/**
 * 鍵に もどす(follows.ts の PUT /me/visibility と 同じ 片づけ):フォロワーを 全員 外す ・ 前の 写真も ぜんぶ 友だちだけ に もどす
 * (知らせない ・ また 公開に しても さかのぼって 公開しない)
 */
export async function makeAccountPrivate(env: Env, uid: string, now: Date): Promise<void> {
  await env.DB.prepare("UPDATE users SET visibility = 'private', visibility_changed_at = ?2 WHERE uid = ?1").bind(uid, iso(now)).run();
  await env.DB.prepare("DELETE FROM follows WHERE followee = ?1").bind(uid).run();
  await env.DB.prepare("UPDATE shots SET audience = 'friends' WHERE owner_uid = ?1 AND audience = 'public'").bind(uid).run();
}

/**
 * 生まれ年を 1回 だけ 入れる(決定 6)。null = 入れた / 同じ 値。まちがいは "bad_birth_year"、ちがう 値への 書きかえは "birth_year_locked"
 * (18歳未満が 入れなおして 公開に する 道を ふさぐ ・ まちがえた 時は 問い合わせ → 運営)。
 * 公開垢の 人が 18歳未満の 年を 入れたら、その場で 鍵に もどす
 */
export async function saveBirthYear(env: Env, uid: string, year: unknown, now: Date): Promise<"bad_birth_year" | "birth_year_locked" | null> {
  if (!isBirthYear(year, now)) return "bad_birth_year";
  const cur = await env.DB.prepare("SELECT birth_year, visibility FROM users WHERE uid = ?1").bind(uid).first<{ birth_year: number | null; visibility: string }>();
  if (!cur) return null;
  if (cur.birth_year != null) return cur.birth_year === year ? null : "birth_year_locked";
  const r = await env.DB.prepare("UPDATE users SET birth_year = ?2 WHERE uid = ?1 AND birth_year IS NULL").bind(uid, year).run();
  if (!Number(r.meta?.changes ?? 0)) {                                                     // 同時に ほかの 値が 入った
    const now_ = await env.DB.prepare("SELECT birth_year FROM users WHERE uid = ?1").bind(uid).first<{ birth_year: number | null }>();
    return now_?.birth_year === year ? null : "birth_year_locked";
  }
  if (cur.visibility === "public" && !isAdultBirthYear(year, now)) await makeAccountPrivate(env, uid, now);
  return null;
}

/** 表示名に 入れられない 言葉(運営 ・ 公式に 見える 名前)。@ID の 予約語は types.ts の RESERVED_HANDLES */
export const RESERVED_NAME_WORDS = ["lattag", "レイタグ", "運営", "公式"] as const;
/**
 * 見た目が 同じ 字を 1つに よせる(なりすまし 対策)。ラテン文字と まちがえる キリル文字 ・ ギリシャ文字 と、l に 見える 数字 ・ 記号。
 * 小文字に した あとに 引く(大文字の Α Μ Ι Ν などは 小文字に なって ここに 来る)。i と l は 同じに する(「Iattag」も 止める)
 */
const LOOKALIKE: Record<string, string> = {
  // キリル文字
  "а": "a", "в": "b", "е": "e", "ё": "e", "к": "k", "м": "m", "н": "h", "о": "o", "р": "p", "с": "c", "т": "t", "у": "y", "х": "x",
  "і": "l", "ї": "l", "ј": "j", "ѕ": "s", "ԁ": "d", "һ": "h", "ӏ": "l", "ԛ": "q", "ԝ": "w", "ɡ": "g",
  // ギリシャ文字
  "α": "a", "β": "b", "ε": "e", "ζ": "z", "η": "h", "ι": "l", "κ": "k", "μ": "m", "ν": "n", "ο": "o", "ρ": "p", "τ": "t", "υ": "y", "χ": "x",
  // ほかの ラテン文字の なかま ・ 数字 ・ 記号
  "i": "l", "ı": "l", "ɩ": "l", "ɑ": "a", "ǀ": "l", "|": "l", "1": "l", "0": "o",
};
/** 見えない 字:書式の 字(ゼロ幅 ・ 向き ・ BOM ・ やわらかい ハイフン など \p{Cf})・ 結合の 字(アクセント ・ 異体字セレクタ ・ 濁点 \p{M})・ 空に 見える 字 */
const INVISIBLE = /[\p{Cf}\p{M}\u115F\u1160\u3164\uFFA0\u2800]/gu;
/** 名前の 区切り(空白と 記号)。| は l に 見えるので ここには 入れない(LOOKALIKE で l に する) */
const SEPARATORS = /[\s._\-・·･/\\'"`*~^]+/g;

/**
 * くらべる 前の 形(区切りは 残す):全角 → 半角(NFKC)・ 小文字 ・ 見えない 字を 消す(NFD で 分けてから アクセント ・ 濁点も 外す)・
 * ひらがな → カタカナ ・ 見た目が 同じ 字を 1つに。「Lat\u200Btag」「Lаttag(キリル)」「ＬＡＴＴＡＧ」「Lattág」「れいたぐ」も 同じ 形に なる
 */
export function foldName(s: string): string {
  const base = s.normalize("NFKC").toLowerCase().normalize("NFD").replace(INVISIBLE, "");
  let out = "";
  for (const ch of base) {
    const cp = ch.codePointAt(0)!;
    const kana = cp >= 0x3041 && cp <= 0x3096 ? String.fromCodePoint(cp + 0x60) : ch;   // ひらがな → カタカナ
    out += LOOKALIKE[kana] ?? kana;
  }
  return out;
}

/** くらべる 形:foldName + 空白と 区切りの 記号を 消す(「Ｌａｔ ｔａｇ」「L.a.t.t.a.g」も 同じ) */
export const normalizeName = (s: string) => foldName(s).replace(SEPARATORS, "");

const ADMIN = normalizeName("admin");
/** 英単語の 中に まざる 物(badminton など)は 止めない ので、admin だけは 前後が 英字で ない 時に 止める(foldName の 形で 見る) */
const ADMIN_WORD = new RegExp(`(?<![a-z])${ADMIN}(?![a-z])`);

export function isReservedName(name: string): boolean {
  const n = normalizeName(name);
  if (RESERVED_NAME_WORDS.some((w) => n.includes(normalizeName(w)))) return true;
  return n === ADMIN || ADMIN_WORD.test(foldName(name));
}

/** 同じ 写真に 別の 人が 何人 通報したら 公開から 外すか */
export const PUBLIC_HIDE_REPORTERS = 3;
/** 外す 数に 入れる 通報の、アカウントの 古さ(作り捨ての アカウントで 外せない ように) */
export const HIDE_VOTE_MIN_ACCOUNT_DAYS = 3;

/**
 * 写真の 通報を 外す 数に 入れて よいか(通報した 時に 1回 決めて reports.hide_vote に 残す)。
 * ① 通報した 人が 今 その 写真を 見られる(canSeeShotFull:友だちの 道 か 公開の 道。持ち主との ブロックが あれば 見られない)
 * ② アカウントが HIDE_VOTE_MIN_ACCOUNT_DAYS 日 以上 前から ある ・ BAN / 退会 で ない ・ 持ち主 本人で ない。
 * 写真の id は 公開の 返事に 出て いるので、見られない 人 ・ 作った ばかりの 人の 通報で 公開から 外せない ように する
 */
export async function isHideVote(env: Env, reporter: string, shotId: string, now: Date): Promise<boolean> {
  const s = await env.DB.prepare("SELECT id, owner_uid, state, unlock_at, open_until, expires_at, full_key, blur_key, kept_until, pinned_at, audience, public_hidden_at FROM shots WHERE id = ?1").bind(shotId).first<ShotRow>();
  if (!s || s.owner_uid === reporter) return false;
  const u = await env.DB.prepare("SELECT created_at FROM users WHERE uid = ?1 AND banned_at IS NULL AND deleted_at IS NULL").bind(reporter).first<{ created_at: string }>();
  if (!u || now.getTime() - new Date(u.created_at).getTime() < HIDE_VOTE_MIN_ACCOUNT_DAYS * 86_400_000) return false;
  return await canSeeShotFull(env, reporter, s, now);
}

/**
 * 写真の 通報が 入った あと:外す 数に 入る 通報(hide_vote = 1)が 持ち主 以外の ちがう PUBLIC_HIDE_REPORTERS 人に なったら 公開(友だち 以外)から 外す。
 * 運営が「もどす」で 外した 通報(dismissed)・ 今 BAN / 退会の 人 ・ 今 持ち主と ブロックの 間(どちら向きも)の 人は 数えない。
 * 友だちには 見える まま(policy.ts の canSeeShotPublic だけが 見る)。外した 時だけ true
 */
export async function hideShotIfReported(env: Env, shotId: string, now: Date): Promise<boolean> {
  const s = await env.DB.prepare("SELECT owner_uid, public_hidden_at FROM shots WHERE id = ?1").bind(shotId).first<{ owner_uid: string; public_hidden_at: string | null }>();
  if (!s || s.public_hidden_at) return false;
  const n = (await env.DB.prepare(
    `SELECT COUNT(DISTINCT r.reporter_uid) n FROM reports r JOIN users u ON u.uid = r.reporter_uid
      WHERE r.target_type = 'shot' AND r.target_id = ?1 AND r.status != 'dismissed' AND r.hide_vote = 1 AND r.reporter_uid != ?2
        AND u.banned_at IS NULL AND u.deleted_at IS NULL
        AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker = r.reporter_uid AND b.blocked = ?2) OR (b.blocker = ?2 AND b.blocked = r.reporter_uid))`)
    .bind(shotId, s.owner_uid).first<{ n: number }>())?.n ?? 0;
  if (n < PUBLIC_HIDE_REPORTERS) return false;
  const r = await env.DB.prepare("UPDATE shots SET public_hidden_at = ?2 WHERE id = ?1 AND public_hidden_at IS NULL").bind(shotId, iso(now)).run();
  return Number(r.meta?.changes ?? 0) > 0;
}
