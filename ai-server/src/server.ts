// سيرفر موعدي: قاعدة البيانات المشتركة + تسجيل الدخول + تحليل الأعراض.
// التشغيل:  npm start   (المنفذ 8787) — ولتحليل الأعراض: ANTHROPIC_API_KEY=...
import { createReadStream, existsSync, statSync } from "node:fs";
import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import Anthropic from "@anthropic-ai/sdk";
import { AI_MODEL, AiError, analyze, hasEnvCredentials, RequestSchema } from "./ai.js";
import { openDb } from "./db.js";
import { ApiError, Mawidi, type Session } from "./logic.js";

const PORT = Number(process.env.PORT ?? 8787);
// محلياً ملف SQLite؛ على الإنترنت Turso: DATABASE_URL=libsql://... و DATABASE_AUTH_TOKEN=...
const DB_URL = process.env.DATABASE_URL ?? process.env.DB_PATH ?? "data/mawidi.db";
const DB_LABEL = DB_URL.startsWith("libsql:") ? "turso" : DB_URL;

const app = new Mawidi(await openDb(DB_URL, process.env.DATABASE_AUTH_TOKEN));

// ───────────── حد للطلبات (تحليل الأعراض وتسجيل الدخول) ─────────────

const hits = new Map<string, number[]>();
function rateLimited(key: string, perMinute: number): boolean {
  const now = Date.now();
  const recent = (hits.get(key) ?? []).filter((t) => now - t < 60_000);
  recent.push(now);
  hits.set(key, recent);
  return recent.length > perMinute;
}

// ───────────── HTTP ─────────────

const STATUS: Record<string, number> = {
  authRequired: 401,
  forbidden: 403,
  notFound: 404,
  validation: 400,
  rate_limited: 429,
};

function send(res: ServerResponse, status: number, body: unknown) {
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Access-Control-Allow-Origin": process.env.ALLOWED_ORIGIN ?? "*",
    "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type, Authorization",
  });
  res.end(status === 204 ? undefined : JSON.stringify(body));
}

async function readJson(req: IncomingMessage): Promise<Record<string, any>> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of req) {
    size += (chunk as Buffer).length;
    if (size > 64_000) throw new ApiError("validation", "too_large");
    chunks.push(chunk as Buffer);
  }
  if (!chunks.length) return {};
  try {
    const v = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    return v && typeof v === "object" ? v : {};
  } catch {
    throw new ApiError("validation", "invalid_json");
  }
}

type Ctx = { s: Session | null; token?: string; body: Record<string, any>; q: URLSearchParams; p: string[]; ip: string };
type Handler = (c: Ctx) => unknown;
const routes: Array<[string, RegExp, Handler]> = [];
const route = (method: string, path: string, h: Handler) =>
  routes.push([method, new RegExp("^" + path.replace(/:[a-z]+/gi, "([^/]+)") + "$"), h]);

// الحساب
route("POST", "/api/auth/login", (c) => {
  if (rateLimited(`login:${c.ip}`, 10)) throw new ApiError("rate_limited");
  return app.login(c.body.phone, c.body.password);
});
route("POST", "/api/auth/register", (c) => {
  if (rateLimited(`register:${c.ip}`, 5)) throw new ApiError("rate_limited");
  return app.register(c.body.fullName, c.body.phone, c.body.password);
});
route("POST", "/api/auth/logout", async (c) => {
  if (c.token) await app.logout(c.token);
  return { ok: true };
});
route("GET", "/api/me", (c) => {
  if (!c.s) throw new ApiError("authRequired");
  return app.sessionJson(c.s);
});
route("PUT", "/api/me", (c) => app.updateMyName(c.s, c.body.fullName));

// الكتالوج والمواعيد
route("GET", "/api/services", (c) => app.listServices(c.s));
route("GET", "/api/services/:id/staff", (c) => app.listEligibleStaff(c.p[0]));
route("GET", "/api/staff", (c) => app.listStaff(c.s));
route("GET", "/api/staff/:id/availability", (c) => app.getAvailability(c.p[0], Number(c.q.get("days") ?? 31)));
route("GET", "/api/slots", (c) => app.getSlots(c.q.get("serviceId") ?? "", c.q.get("staffId") ?? "", c.q.get("date") ?? ""));

// الحجوزات
route("POST", "/api/bookings", (c) => app.createBooking(c.s, c.body.serviceId, c.body.staffId, c.body.startsAt, c.body.dependentId));
route("GET", "/api/bookings/find", (c) => app.findMyBooking(c.s, c.q.get("serviceId") ?? "", c.q.get("staffId") ?? "", c.q.get("startsAt") ?? ""));
route("GET", "/api/bookings/mine", (c) => app.myBookings(c.s));
route("GET", "/api/bookings/staff", (c) => app.staffBookings(c.s));
route("GET", "/api/bookings", (c) =>
  app.allBookings(c.s, c.q.get("staffId") || undefined, c.q.get("date") || undefined, c.q.get("status") || undefined),
);
route("POST", "/api/bookings/:id/cancel", (c) => app.cancelBooking(c.s, c.p[0], c.body.reason));
route("POST", "/api/bookings/:id/complete", (c) => app.completeBooking(c.s, c.p[0]));
route("POST", "/api/bookings/:id/review", (c) => app.submitReview(c.s, c.p[0], c.body.rating, c.body.comment));
route("GET", "/api/staff/:id/reviews", (c) => app.staffReviews(c.p[0]));
route("GET", "/api/staff/:id/profile", (c) => app.doctorProfile(c.p[0]));
route("PUT", "/api/me/doctor-profile", (c) => app.updateMyDoctorProfile(c.s, c.body));
route("PUT", "/api/admin/staff/:id/profile", (c) => app.adminUpdateDoctorProfile(c.s, c.p[0], c.body));
route("GET", "/api/bookings/:id/note", (c) => app.getVisitNote(c.s, c.p[0]));
route("PUT", "/api/bookings/:id/note", (c) => app.saveVisitNote(c.s, c.p[0], c.body));
route("GET", "/api/notifications", (c) => app.listNotifications(c.s));
route("POST", "/api/notifications/read", (c) => app.markNotificationsRead(c.s));
route("GET", "/api/waitlist", (c) => app.myWaitlist(c.s));
route("POST", "/api/waitlist", (c) => app.joinWaitlist(c.s, c.body.staffId, c.body.serviceId, c.body.date));
route("DELETE", "/api/waitlist/:id", (c) => app.leaveWaitlist(c.s, c.p[0]));
route("GET", "/api/family", (c) => app.listFamily(c.s));
route("POST", "/api/family", (c) => app.addFamilyMember(c.s, c.body));
route("DELETE", "/api/family/:id", (c) => app.removeFamilyMember(c.s, c.p[0]));
route("GET", "/api/conversations", (c) => app.listConversations(c.s));
route("POST", "/api/conversations", (c) => app.openConversation(c.s, c.body.staffId));
route("GET", "/api/conversations/:id/messages", (c) => app.listMessages(c.s, c.p[0], c.q.get("after") ?? undefined));
route("POST", "/api/conversations/:id/messages", (c) => app.sendMessage(c.s, c.p[0], c.body.body));
route("POST", "/api/conversations/:id/read", (c) => app.markConversationRead(c.s, c.p[0]));
route("POST", "/api/conversations/:id/open", (c) => app.setConversationOpen(c.s, c.p[0], !!c.body.open));

// الإدارة
route("GET", "/api/admin/stats", (c) => app.stats(c.s));
route("POST", "/api/admin/services", (c) => app.createService(c.s, c.body.name, c.body.description, c.body.priceMinor));
route("PUT", "/api/admin/services/:id", (c) => app.updateService(c.s, c.p[0], c.body.name, c.body.description, c.body.priceMinor));
route("POST", "/api/admin/services/:id/active", (c) => app.setServiceActive(c.s, c.p[0], !!c.body.active));
route("POST", "/api/admin/staff", (c) => app.createStaff(c.s, c.body as any));
route("PUT", "/api/admin/staff/:id", (c) => app.updateStaff(c.s, c.p[0], c.body as any));
route("POST", "/api/admin/staff/:id/active", (c) => app.setStaffActive(c.s, c.p[0], !!c.body.active));
route("POST", "/api/admin/staff/:id/services", (c) => app.setStaffService(c.s, c.p[0], c.body.serviceId, !!c.body.linked));
route("GET", "/api/admin/staff/:id/schedule", (c) => app.schedule(c.s, c.p[0]));
route("POST", "/api/admin/staff/:id/hours", (c) => app.addHours(c.s, c.p[0], c.body.weekday, c.body.start, c.body.end));
route("PUT", "/api/admin/hours/:id", (c) => app.updateHours(c.s, c.p[0], c.body.start, c.body.end));
route("DELETE", "/api/admin/hours/:id", (c) => app.deleteHours(c.s, c.p[0]));
route("POST", "/api/admin/staff/:id/timeoff", (c) => app.addTimeOff(c.s, c.p[0], c.body.startsAt, c.body.endsAt, c.body.reason));
route("DELETE", "/api/admin/timeoff/:id", (c) => app.deleteTimeOff(c.s, c.p[0]));

async function handleAnalyze(req: IncomingMessage, res: ServerResponse, ip: string) {
  if (rateLimited(`ai:${ip}`, Number(process.env.RATE_LIMIT_PER_MINUTE ?? 15))) return send(res, 429, { error: "rate_limited" });
  const parsed = RequestSchema.safeParse(await readJson(req));
  if (!parsed.success) return send(res, 400, { error: "invalid_request" });
  try {
    const started = Date.now();
    const result = await analyze(parsed.data);
    console.log(`analyze ok in ${Date.now() - started}ms (urgency=${result.urgency})`);
    send(res, 200, result);
  } catch (err) {
    if (err instanceof AiError) return send(res, err.status, { error: err.code });
    if (err instanceof Anthropic.AuthenticationError) return send(res, 503, { error: "ai_not_configured" });
    if (err instanceof Anthropic.RateLimitError) return send(res, 429, { error: "rate_limited" });
    if (err instanceof Anthropic.APIConnectionError) return send(res, 503, { error: "ai_unreachable" });
    if (err instanceof Anthropic.APIError) {
      console.error(`Anthropic API error ${err.status}: ${err.message}`);
      return send(res, 502, { error: "ai_error" });
    }
    if (!hasEnvCredentials()) return send(res, 503, { error: "ai_not_configured" });
    console.error(err);
    send(res, 500, { error: "internal" });
  }
}

const server = createServer(async (req, res) => {
  const ip = req.socket.remoteAddress ?? "unknown";
  try {
    if (req.method === "OPTIONS") return send(res, 204, null);
    const url = new URL(req.url ?? "/", "http://x");
    if (req.method === "GET" && (url.pathname === "/download" || url.pathname === "/mawidi.apk")) {
      const apk = process.env.APK_PATH ?? "public/mawidi.apk";
      if (!existsSync(apk)) return send(res, 404, { error: "notFound" });
      res.writeHead(200, {
        "Content-Type": "application/vnd.android.package-archive",
        "Content-Disposition": 'attachment; filename="mawidi.apk"',
        "Content-Length": statSync(apk).size,
      });
      return void createReadStream(apk).pipe(res);
    }
    if (req.method === "GET" && url.pathname === "/health") return send(res, 200, { ok: true, model: AI_MODEL, ai: hasEnvCredentials() });
    if (req.method === "POST" && (url.pathname === "/analyze" || url.pathname === "/api/analyze")) return await handleAnalyze(req, res, ip);

    for (const [method, re, h] of routes) {
      const m = req.method === method ? re.exec(url.pathname) : null;
      if (!m) continue;
      const auth = req.headers.authorization ?? "";
      const token = auth.startsWith("Bearer ") ? auth.slice(7) : undefined;
      const body = method === "GET" || method === "DELETE" ? {} : await readJson(req);
      const ctx: Ctx = { s: await app.sessionFromToken(token), token, body, q: url.searchParams, p: m.slice(1).map(decodeURIComponent), ip };
      return send(res, 200, (await h(ctx)) ?? { ok: true });
    }
    send(res, 404, { error: "notFound" });
  } catch (err) {
    if (err instanceof ApiError) {
      return send(res, STATUS[err.code] ?? 409, { error: err.code, detail: err.detail, affected: err.affected });
    }
    console.error(err);
    send(res, 500, { error: "internal" });
  }
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`Mawidi server on http://0.0.0.0:${PORT}  (db: ${DB_LABEL}, AI model: ${AI_MODEL})`);
  if (!hasEnvCredentials()) console.warn("Note: ANTHROPIC_API_KEY is not set — symptom analysis will be unavailable.");
});
