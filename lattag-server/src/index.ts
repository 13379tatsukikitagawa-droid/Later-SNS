import { createApp } from "./app.ts";
import { runCron } from "./cron.ts";
import { shouldServeSite } from "./site.ts";
import type { Env } from "./types.ts";

const app = createApp();

export default {
  // lattag.app の LP(予約パス・api. 以外の GET)だけ 静的ファイルに 回す。ほかは 今までどおり
  fetch: (req: Request, env: Env, ctx: ExecutionContext) => (shouldServeSite(req, env) ? env.ASSETS!.fetch(req) : app.fetch(req, env, ctx)),
  scheduled: (_e: ScheduledController, env: Env, ctx: ExecutionContext) => { ctx.waitUntil(runCron(env, new Date())); },
} satisfies ExportedHandler<Env>;
