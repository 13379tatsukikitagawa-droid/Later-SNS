export interface Env {
  DB: D1Database;
  MEDIA: R2Bucket;
  ENV: "dev" | "production" | "test";
  FIREBASE_PROJECT_ID: string;
  APNS_BUNDLE_ID: string;
  APNS_ENVIRONMENT?: string;
  APNS_KEY_ID?: string; APNS_TEAM_ID?: string; APNS_PRIVATE_KEY?: string;
  MEDIA_SIGNING_SECRET: string;
  ADMIN_TOKEN?: string;
  API_ORIGIN: string;
  INVITE_ORIGIN: string;
  ASSETS?: Fetcher;             // 2026-12-04:LP の 静的ファイル(site/)。production だけ(wrangler.toml の [env.production.assets])
  APP_STORE_URL?: string;       // 招待ページの「App Store で 入手」の 行き先(まだ 公開して いない 間は 空 = 準備中)
}

export type Vars = { uid: string; now: Date };
export type AppEnv = { Bindings: Env; Variables: Vars };

export const iso = (d: Date) => d.toISOString();
export const uuid = () => crypto.randomUUID();

/** 2人の uid を 小さい 順に 並べる */
export function pair(a: string, b: string): [string, string] { return a < b ? [a, b] : [b, a]; }
export const convId = (a: string, b: string) => pair(a, b).join("|");

export const RESERVED_HANDLES = new Set(["admin", "lattag", "support", "official", "staff", "help", "root", "system", "later", "moderator", "mod", "team"]);
export const HANDLE_RE = /^[a-z0-9._]{3,20}$/;
