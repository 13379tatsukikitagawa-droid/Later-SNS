import { createApp } from "./app.ts";
import { runCron } from "./cron.ts";
import type { Env } from "./types.ts";

const app = createApp();

export default {
  fetch: (req: Request, env: Env, ctx: ExecutionContext) => app.fetch(req, env, ctx),
  scheduled: (_e: ScheduledController, env: Env, ctx: ExecutionContext) => { ctx.waitUntil(runCron(env, new Date())); },
} satisfies ExportedHandler<Env>;
