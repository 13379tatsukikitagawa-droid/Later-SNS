import type { Context } from "hono";
import { z } from "zod";
import type { AppEnv } from "./types.ts";

export type Ctx = Context<AppEnv>;
export const err = (c: Ctx, status: 400 | 401 | 403 | 404 | 409 | 413 | 429 | 500 | 503, code: string) => c.json({ error: code }, status);

/** zod で 入力を 確かめる。だめなら null(400 を 返す のは 呼ぶ 側) */
export async function body<T extends z.ZodTypeAny>(c: Ctx, schema: T): Promise<z.infer<T> | null> {
  const raw = await c.req.json().catch(() => null);
  const r = schema.safeParse(raw);
  return r.success ? r.data : null;
}

/** 制御文字を 消す */
export const clean = (s: string) => s.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, "");

export const tagsSchema = z.array(z.string().min(1).max(10)).max(3);
