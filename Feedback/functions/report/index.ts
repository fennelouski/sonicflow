// Takes reports from Send feedback in the app. Open to anyone, since the app's source is, so it checks sizes and
// shapes, and the database limits how many it takes. Nothing can be read back through it without a link made in SQL.
//   POST /report          the report as JSON; answers with one upload address per file
//   POST /report/finish   {id, secret} once the files are up; answers with any still missing
//   GET  /report/open/…   one file, from a ten-minute link made by feedback.open_link
//   GET  /report          tidies up; called every six hours, which also keeps the free project from being paused
import { createClient } from "jsr:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const files = db.storage.from("feedback");

const MB = 1024 * 1024;
const MAX_BODY = 2 * MB, MAX_FILE = 25 * MB, MAX_FILES = 12, MAX_TOTAL = 60 * MB;
// Shown in the browser when opened. Everything else is stored as plain bytes and downloads, so a page can't run.
const SHOWN = new Set(["image/png", "image/jpeg", "image/gif", "image/heic", "image/tiff", "audio/mp4", "audio/mpeg", "audio/wav", "audio/aiff"]);
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

class Refused extends Error { constructor(public status: number, message: string) { super(message); } }

const json = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });

// deno-lint-ignore no-explicit-any
type Any = any;
// Postgres text can't hold a zero byte.
const text = (v: Any, max: number): string | null => typeof v === "string" ? v.replaceAll("\0", "").slice(0, max) : null;
const list = (v: Any, max: number, each: (x: Any) => unknown) => Array.isArray(v) ? v.slice(0, max).filter((x) => x && typeof x === "object").map(each) : [];
const number = (v: Any, max: number) => typeof v === "number" && Number.isFinite(v) ? Math.min(Math.max(v, 0), max) : null;
const time = (v: Any) => { const d = typeof v === "string" ? new Date(v) : null; return d && !isNaN(+d) && d.getFullYear() > 2020 && d.getFullYear() < 2100 ? d.toISOString() : null; };

async function body(req: Request, max: number): Promise<Any> {
  const reader = req.body?.getReader(), chunks: Uint8Array[] = [];
  let size = 0;
  while (reader) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.length;
    if (size > max) { await reader.cancel(); throw new Refused(413, "too big"); }
    chunks.push(value);
  }
  try {
    const v = JSON.parse(await new Blob(chunks as BlobPart[]).text());
    if (v && typeof v === "object" && !Array.isArray(v)) return v;
  } catch { /* refused below */ }
  throw new Refused(400, "not a report");
}

/// Only the fields it knows, each cut to size.
function report(v: Any) {
  if (!UUID.test(v.id ?? "") || typeof v.secret !== "string" || v.secret.length < 32 || v.secret.length > 200) throw new Refused(400, "no id");
  if (!["crash", "failed_command", "moment", "note"].includes(v.kind)) throw new Refused(400, "unknown kind");
  if (Array.isArray(v.files) && v.files.length > MAX_FILES) throw new Refused(413, "too many files");
  const attached = list(v.files, MAX_FILES, (f) => {
    const mime = SHOWN.has(f.mime) ? f.mime : "application/octet-stream";
    return { kind: ["picture", "recording"].includes(f.kind) ? f.kind : "file", name: text(f.name, 200) || "file", mime, bytes: number(f.bytes, 1e12) ?? 0, seconds: number(f.seconds, 36000) };
  }) as { bytes: number }[];
  if (attached.some((f) => f.bytes > MAX_FILE) || attached.reduce((a, f) => a + f.bytes, 0) > MAX_TOTAL) throw new Refused(413, "files too big");
  const m = v.moment ?? {}, c = v.command ?? {};
  const at = time(m.at);
  return {
    id: v.id.toLowerCase(), secret: v.secret, kind: v.kind, message: text(v.message, 20_000) ?? "",
    moment: at ? { at, kind: text(m.kind, 20), text: text(m.text, 1000) } : null,
    command: { name: text(c.name, 300), app: text(c.app, 200), step: text(c.step, 40), failure: text(c.failure, 4000) },
    app_version: text(v.app_version, 40) || "?", macos: text(v.macos, 100) || "?", mac: text(v.mac, 200), design: text(v.design, 100),
    daws: list(v.daws, 20, (d) => ({ name: text(d.name, 100), version: text(d.version, 60) })),
    health: list(v.health, 60, (h) => ({ name: text(h.name, 100), status: text(h.status, 300) })),
    events: list(v.events, 800, (e) => ({ at: time(e.at), kind: text(e.kind, 20), text: text(e.text, 1000) })),
    failed_runs: list(v.failed_runs, 5, (r) => ({
      command: text(r.command, 300), app: text(r.app, 200), at: time(r.at), headline: text(r.headline, 500), failure: text(r.failure, 4000),
      steps: list(r.steps, 200, (s) => ({ index: text(s.index, 40), what: text(s.what, 500), status: text(s.status, 20), ms: number(s.ms, 1e9), message: text(s.message, 1000) })),
    })),
    crash: v.crash && typeof v.crash === "object" ? { summary: text(v.crash.summary, 40_000), report: text(v.crash.report, 600_000) } : null,
    stack_trace: text(v.stack_trace, 600_000),
    left_out: (Array.isArray(v.left_out) ? v.left_out : []).slice(0, 10).map((x: Any) => text(x, 20)).filter(Boolean),
    files: attached,
  };
}

async function call(name: string, args: Record<string, unknown>): Promise<Any> {
  const { data, error } = await db.rpc(name, args);
  if (error) throw error;
  if (data?.error) throw new Refused({ busy: 429, full: 507, taken: 409, unknown: 404 }[data.error as string] ?? 400, data.error);
  return data;
}

Deno.serve(async (req) => {
  const path = new URL(req.url).pathname.split("/").filter(Boolean).slice(1);
  try {
    if (req.method === "POST" && path.length === 0) {
      const r = report(await body(req, MAX_BODY));
      const ip = req.headers.get("x-forwarded-for")?.split(",")[0].trim() || "unknown";
      const saved = await call("feedback_begin", { r, ip });
      const uploads = await Promise.all(saved.files.map(async (f: { path: string; mime: string }) => {
        const { data, error } = await files.createSignedUploadUrl(f.path, { upsert: true });
        if (error) throw error;
        // Without the host: inside the project it's an internal one.
        const u = new URL(data.signedUrl);
        return { path: u.pathname + u.search, mime: f.mime };
      }));
      return json(200, { uploads });
    }
    if (req.method === "POST" && path[0] === "finish") {
      const v = await body(req, 2000);
      if (!UUID.test(v.id ?? "") || typeof v.secret !== "string") throw new Refused(400, "no id");
      return json(200, await call("feedback_finish", { rid: v.id, secret: v.secret }));
    }
    if (req.method === "GET" && path[0] === "open" && path[1]) {
      const f = await call("feedback_open", { link: path[1] });
      if (!f) throw new Refused(404, "This link has run out. Open the file from the inbox again.");
      const { data, error } = await files.createSignedUrl(f.path, 600, SHOWN.has(f.mime) ? {} : { download: f.name });
      if (error) throw new Refused(404, "This file never finished uploading.");
      return new Response(null, { status: 302, headers: { location: data.signedUrl, "cache-control": "no-store", "referrer-policy": "no-referrer" } });
    }
    if (req.method === "GET" && path.length === 0) {
      const orphans = await call("feedback_tidy", {});
      if (orphans.length) await files.remove(orphans);
      return json(200, { ok: true });
    }
    throw new Refused(404, "not found");
  } catch (e) {
    if (e instanceof Refused) return json(e.status, { error: e.message });
    console.error(e);
    return json(500, { error: "failed" });
  }
});
