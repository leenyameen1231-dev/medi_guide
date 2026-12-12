// قواعد العمل على السيرفر — نفس قواعد الوثائق (04-booking-flows) مطبقة مركزياً.
// الوقت من ساعة السيرفر وليس من جهاز المستخدم.
import { randomUUID } from "node:crypto";
import type { InValue } from "@libsql/client";
import type { Db, Exec } from "./db.js";
import { tx } from "./db.js";
import { hashPassword, newToken, normalizePhone, sessionExpiry, verifyPassword } from "./auth.js";
import {
  addDays,
  isValidDate,
  localDateOf,
  localMinuteOf,
  localToUtc,
  startOfDayUtc,
  today,
  weekday,
} from "./time.js";

export class ApiError extends Error {
  constructor(
    readonly code: string,
    readonly detail?: string,
    readonly affected: unknown[] = [],
  ) {
    super(code);
  }
}

const SLOT_MS = 30 * 60 * 1000;
const iso = (ms: number | null | undefined) => (ms == null ? null : new Date(ms).toISOString());
const id = (prefix: string) => `${prefix}-${randomUUID().slice(0, 8)}`;

type Role = "customer" | "staff" | "admin";
type ProfileRow = { id: string; full_name: string; role: Role; created_at: number; phone: string; email: string | null; password_hash: string };
type StaffRow = { id: string; user_id: string; is_active: number; title: string; specialty: string; clinic_json: string | null };
type ServiceRow = { id: string; name: string; description: string; price_minor: number; currency_code: string; is_active: number };
type HoursRow = { id: string; staff_id: string; weekday: number; start_minute: number; end_minute: number };
type TimeOffRow = { id: string; staff_id: string; starts_at: number; ends_at: number; reason: string | null };
type BookingRow = {
  id: string; customer_id: string; staff_id: string; service_id: string; starts_at: number; ends_at: number;
  status: "confirmed" | "cancelled" | "completed"; price_at_booking: number; currency_at_booking: string; created_at: number;
  cancelled_by: string | null; cancelled_at: number | null; cancellation_reason: string | null;
  completed_by: string | null; completed_at: number | null;
  dependent_id?: string | null; patient_name?: string | null;
};
type ReviewRow = { id: string; booking_id: string; customer_id: string; staff_id: string; rating: number; comment: string | null; created_at: number };

type ConversationRow = { id: string; customer_id: string; staff_id: string; is_open: number; created_at: number };

export type Session = { profile: ProfileRow; staffId: string | null };

const overlaps = (s1: number, e1: number, s2: number, e2: number) => s1 < e2 && s2 < e1;

export class Mawidi {
  /** ex: العميل نفسه، أو معاملة مفتوحة داخل tx. */
  private readonly ex: Exec;

  constructor(
    private readonly db: Db,
    private readonly now: () => number = Date.now,
    ex?: Exec,
  ) {
    this.ex = ex ?? db;
  }

  /** تنفيذ ذري ومتسلسل: كل الاستعلامات داخل fn تمر عبر نفس المعاملة. */
  private inTx<T>(fn: (m: Mawidi) => Promise<T>): Promise<T> {
    return tx(this.db, (t) => fn(new Mawidi(this.db, this.now, t)));
  }

  // ─────────────── مساعدات القراءة ───────────────

  private async all<T>(sql: string, ...args: InValue[]): Promise<T[]> {
    const rs = await this.ex.execute({ sql, args });
    return rs.rows.map((row) => {
      const o: Record<string, unknown> = {};
      rs.columns.forEach((c, i) => (o[c] = row[i]));
      return o as T;
    });
  }
  private async one<T>(sql: string, ...args: InValue[]): Promise<T | undefined> {
    return (await this.all<T>(sql, ...args))[0];
  }
  private async run(sql: string, ...args: InValue[]) {
    await this.ex.execute({ sql, args });
  }

  private profile(id: string) {
    return this.one<ProfileRow>("SELECT * FROM profiles WHERE id = ?", id);
  }
  private staffRow(id: string) {
    return this.one<StaffRow>("SELECT * FROM staff WHERE id = ?", id);
  }
  private serviceRow(id: string) {
    return this.one<ServiceRow>("SELECT * FROM services WHERE id = ?", id);
  }
  private hoursOf(staffId: string) {
    return this.all<HoursRow>("SELECT * FROM working_hours WHERE staff_id = ?", staffId);
  }
  private async linked(staffId: string, serviceId: string) {
    return !!(await this.one("SELECT 1 AS x FROM staff_services WHERE staff_id = ? AND service_id = ?", staffId, serviceId));
  }

  // ─────────────── الجلسات وتسجيل الدخول ───────────────

  async sessionFromToken(token: string | undefined): Promise<Session | null> {
    if (!token) return null;
    const row = await this.one<{ profile_id: string; expires_at: number }>(
      "SELECT profile_id, expires_at FROM sessions WHERE token = ?",
      token,
    );
    if (!row || row.expires_at < this.now()) return null;
    const profile = await this.profile(row.profile_id);
    if (!profile) return null;
    const st = await this.one<{ id: string }>("SELECT id FROM staff WHERE user_id = ?", profile.id);
    return { profile, staffId: st?.id ?? null };
  }

  sessionJson(s: Session) {
    return {
      account: { id: s.profile.id, display_name: s.profile.full_name, profile_id: s.profile.id },
      profile: this.profileJson(s.profile),
      staff_id: s.staffId,
    };
  }

  private profileJson(p: ProfileRow) {
    return { id: p.id, full_name: p.full_name, role: p.role, created_at: iso(p.created_at), phone: p.phone, email: p.email };
  }

  private async issueToken(profileId: string) {
    const token = newToken();
    const now = this.now();
    await this.run(
      "INSERT INTO sessions (token, profile_id, created_at, expires_at) VALUES (?, ?, ?, ?)",
      token, profileId, now, sessionExpiry(now),
    );
    return token;
  }

  async login(phoneRaw: string, password: string) {
    const phone = normalizePhone(String(phoneRaw ?? ""));
    const p = phone ? await this.one<ProfileRow>("SELECT * FROM profiles WHERE phone = ?", phone) : undefined;
    if (!p || !verifyPassword(String(password ?? ""), p.password_hash)) {
      throw new ApiError("authRequired", "رقم الموبايل أو كلمة السر غير صحيحة.");
    }
    const token = await this.issueToken(p.id);
    return { token, session: this.sessionJson((await this.sessionFromToken(token))!) };
  }

  /** التسجيل الذاتي ينشئ مراجعاً فقط — لا يمكن اختيار الدور (FR-04، AC-SEC-03). */
  async register(fullNameRaw: string, phoneRaw: string, password: string) {
    const fullName = String(fullNameRaw ?? "").trim();
    const phone = normalizePhone(String(phoneRaw ?? ""));
    if (fullName.length < 2 || fullName.length > 60) throw new ApiError("validation", "اكتب اسمك الكامل.");
    if (!phone) throw new ApiError("validation", "رقم الموبايل يجب أن يكون بصيغة 09xxxxxxxx.");
    if (String(password ?? "").length < 6) throw new ApiError("validation", "كلمة السر 6 أحرف على الأقل.");
    const hash = hashPassword(String(password));
    const token = await this.inTx(async (m) => {
      if (await m.one("SELECT 1 AS x FROM profiles WHERE phone = ?", phone)) {
        throw new ApiError("validation", "هذا الرقم مسجل مسبقاً. سجّل الدخول بدلاً من ذلك.");
      }
      const pid = id("u");
      await m.run(
        "INSERT INTO profiles (id, full_name, role, created_at, phone, email, password_hash) VALUES (?, ?, 'customer', ?, ?, NULL, ?)",
        pid, fullName, m.now(), phone, hash,
      );
      return m.issueToken(pid);
    });
    return { token, session: this.sessionJson((await this.sessionFromToken(token))!) };
  }

  async logout(token: string) {
    await this.run("DELETE FROM sessions WHERE token = ?", token);
  }

  async updateMyName(s: Session | null, fullName: string) {
    const me = this.require(s);
    const name = String(fullName ?? "").trim();
    if (!name) throw new ApiError("validation", "الاسم لا يمكن أن يكون فارغاً.");
    if (name.length > 60) throw new ApiError("validation", "الاسم طويل جداً.");
    await this.run("UPDATE profiles SET full_name = ? WHERE id = ?", name, me.profile.id);
    return this.profileJson((await this.profile(me.profile.id))!);
  }

  private require(s: Session | null, roles?: Role[]): Session {
    if (!s) throw new ApiError("authRequired");
    if (roles && !roles.includes(s.profile.role)) throw new ApiError("forbidden");
    return s;
  }

  // ─────────────── الكتالوج ───────────────

  private serviceJson(s: ServiceRow) {
    return {
      id: s.id, name: s.name, description: s.description, price_minor: s.price_minor,
      currency_code: s.currency_code, is_active: !!s.is_active,
    };
  }

  private async staffJson(st: StaffRow) {
    const p = await this.profile(st.user_id);
    const links = await this.all<{ service_id: string }>("SELECT service_id FROM staff_services WHERE staff_id = ?", st.id);
    return {
      id: st.id,
      name: p?.full_name ?? "—",
      title: st.title,
      is_active: !!st.is_active,
      specialty: st.specialty,
      clinic: st.clinic_json ? JSON.parse(st.clinic_json) : null,
      service_ids: links.map((r) => r.service_id),
      ...(await this.ratingOf(st.id)),
    };
  }

  private async ratingOf(staffId: string) {
    const r = (await this.one<{ n: number; avg: number | null }>(
      "SELECT COUNT(*) AS n, AVG(rating) AS avg FROM reviews WHERE staff_id = ?",
      staffId,
    ))!;
    return { rating_count: Number(r.n), rating_avg: r.avg == null ? null : Math.round(Number(r.avg) * 10) / 10 };
  }

  async listServices(s: Session | null) {
    const admin = s?.profile.role === "admin";
    const rows = await this.all<ServiceRow>(`SELECT * FROM services ${admin ? "" : "WHERE is_active = 1"} ORDER BY rowid`);
    return rows.map((r) => this.serviceJson(r));
  }

  async listStaff(s: Session | null) {
    const admin = s?.profile.role === "admin";
    const rows = await this.all<StaffRow>(`SELECT * FROM staff ${admin ? "" : "WHERE is_active = 1"} ORDER BY rowid`);
    return Promise.all(rows.map((r) => this.staffJson(r)));
  }

  async listEligibleStaff(serviceId: string) {
    const sv = await this.serviceRow(serviceId);
    if (!sv || !sv.is_active) return [];
    const rows = await this.all<StaffRow>(
      "SELECT s.* FROM staff s JOIN staff_services l ON l.staff_id = s.id WHERE l.service_id = ? AND s.is_active = 1 ORDER BY s.rowid",
      serviceId,
    );
    return Promise.all(rows.map((r) => this.staffJson(r)));
  }

  // ─────────────── الخانات (D-11، D-15) ───────────────

  private grid(hours: HoursRow[], date: string) {
    const out: Array<{ s: number; e: number }> = [];
    const seen = new Set<number>();
    for (const p of hours.filter((h) => h.weekday === weekday(date)).sort((a, b) => a.start_minute - b.start_minute)) {
      for (let m = p.start_minute; m + 30 <= p.end_minute; m += 30) {
        const s = localToUtc(date, m);
        if (s === null) continue;
        const e = s + SLOT_MS;
        const ed = localDateOf(e);
        const em = localMinuteOf(e);
        const within = ed === date ? em <= p.end_minute && em > m : p.end_minute === 1440 && ed === addDays(date, 1) && em === 0;
        if (within && !seen.has(s)) {
          seen.add(s);
          out.push({ s, e });
        }
      }
    }
    return out.sort((a, b) => a.s - b.s);
  }

  private horizonEnd(now: number) {
    return startOfDayUtc(addDays(today(now), 31));
  }

  private onGrid(hours: HoursRow[], start: number) {
    return this.grid(hours, localDateOf(start)).some((x) => x.s === start);
  }

  /** يجلب الدوام والإجازات والحجوزات مرة واحدة ثم يحسب أياماً متعددة. */
  private async availableDays(staffId: string, dates: string[], now: number) {
    const horizon = this.horizonEnd(now);
    const [hours, offs, busy] = await Promise.all([
      this.hoursOf(staffId),
      this.all<TimeOffRow>("SELECT * FROM time_off WHERE staff_id = ?", staffId),
      this.all<BookingRow>("SELECT * FROM bookings WHERE staff_id = ? AND status != 'cancelled'", staffId),
    ]);
    return dates.map((date) => ({
      date,
      slots: this.grid(hours, date)
        .filter(
          ({ s, e }) =>
            s > now &&
            s < horizon &&
            !offs.some((t) => overlaps(t.starts_at, t.ends_at, s, e)) &&
            !busy.some((b) => overlaps(b.starts_at, b.ends_at, s, e)),
        )
        .map(({ s, e }) => ({ starts_at: iso(s), ends_at: iso(e) })),
    }));
  }

  async getSlots(serviceId: string, staffId: string, date: string) {
    if (!isValidDate(date)) throw new ApiError("validation", "تاريخ غير صالح.");
    const sv = await this.serviceRow(serviceId);
    if (!sv || !sv.is_active) throw new ApiError("serviceUnavailable");
    const st = await this.staffRow(staffId);
    if (!st || !st.is_active) throw new ApiError("staffUnavailable");
    if (!(await this.linked(staffId, serviceId))) throw new ApiError("staffUnavailable", "الطبيب لا يقدم هذه الخدمة.");
    return (await this.availableDays(staffId, [date], this.now()))[0].slots;
  }

  async getAvailability(staffId: string, days: number) {
    const st = await this.staffRow(staffId);
    if (!st || !st.is_active) throw new ApiError("staffUnavailable");
    const now = this.now();
    const t = today(now);
    const n = Math.max(1, Math.min(31, days || 31));
    return this.availableDays(staffId, Array.from({ length: n }, (_, i) => addDays(t, i)), now);
  }

  // ─────────────── الحجوزات ───────────────

  private bookingJson(b: BookingRow) {
    return {
      ...b,
      starts_at: iso(b.starts_at),
      ends_at: iso(b.ends_at),
      created_at: iso(b.created_at),
      cancelled_at: iso(b.cancelled_at),
      completed_at: iso(b.completed_at),
    };
  }

  /** عرض حسب الدور: الطبيب يرى اسم المراجع فقط، والمدير يرى الهاتف (D-12). */
  private async view(b: BookingRow, viewer: Role) {
    const [customer, st, sv, canceller, review] = await Promise.all([
      this.profile(b.customer_id),
      this.staffRow(b.staff_id),
      this.serviceRow(b.service_id),
      b.cancelled_by ? this.profile(b.cancelled_by) : Promise.resolve(undefined),
      viewer === "customer"
        ? this.one<{ rating: number }>("SELECT rating FROM reviews WHERE booking_id = ?", b.id)
        : Promise.resolve(undefined),
    ]);
    const staffProfile = st ? await this.profile(st.user_id) : undefined;
    return {
      booking: this.bookingJson(b),
      service_name: sv?.name ?? "—",
      staff_name: staffProfile?.full_name ?? "—",
      customer_name: viewer === "customer" ? null : (customer?.full_name ?? null),
      customer_phone: viewer === "admin" ? (customer?.phone ?? null) : null,
      cancelled_by_name: canceller?.full_name ?? null,
      my_rating: review?.rating ?? null,
      patient_name: b.patient_name ?? null,
      has_note: viewer === "admin" ? false : !!(await this.one("SELECT 1 AS x FROM visit_notes WHERE booking_id = ?", b.id)),
    };
  }

  private bookingRow(id: string) {
    return this.one<BookingRow>("SELECT * FROM bookings WHERE id = ?", id);
  }

  /** الطلب يحمل الخدمة والطبيب والبداية فقط؛ الباقي يُشتق هنا (FR-13). */
  async createBooking(s: Session | null, serviceId: string, staffId: string, startsAtIso: string, dependentId?: string | null) {
    const me = this.require(s);
    if (me.profile.role !== "customer") throw new ApiError("forbidden", "الحجز متاح للمراجعين لأنفسهم فقط.");
    const start = Date.parse(startsAtIso);
    if (Number.isNaN(start)) throw new ApiError("invalidSlot");
    return this.inTx(async (m) => {
      const now = m.now();
      const sv = await m.serviceRow(serviceId);
      if (!sv || !sv.is_active) throw new ApiError("serviceUnavailable");
      const st = await m.staffRow(staffId);
      if (!st || !st.is_active) throw new ApiError("staffUnavailable");
      if (!(await m.linked(staffId, serviceId))) throw new ApiError("staffUnavailable", "الطبيب المختار لا يقدم هذه الخدمة.");
      if (start <= now) throw new ApiError("invalidSlot", "لا يمكن الحجز في وقت حالي أو ماضٍ.");
      if (start >= m.horizonEnd(now)) throw new ApiError("invalidSlot", "الحجز متاح حتى نهاية اليوم الثلاثين القادم فقط.");
      if (!m.onGrid(await m.hoursOf(staffId), start)) {
        throw new ApiError("invalidSlot", "الموعد خارج دوام الطبيب أو لا يطابق شبكة المواعيد.");
      }
      const end = start + SLOT_MS;
      const offs = await m.all<TimeOffRow>("SELECT * FROM time_off WHERE staff_id = ?", staffId);
      if (offs.some((t) => overlaps(t.starts_at, t.ends_at, start, end))) {
        throw new ApiError("staffUnavailable", "الطبيب غير متاح في هذا الوقت.");
      }
      const busy = await m.all<BookingRow>("SELECT * FROM bookings WHERE staff_id = ? AND status != 'cancelled'", staffId);
      if (busy.some((b) => overlaps(b.starts_at, b.ends_at, start, end))) throw new ApiError("slotTaken");
      let patientName: string | null = null;
      if (dependentId) {
        const dep = await m.one<{ full_name: string; owner_id: string }>("SELECT full_name, owner_id FROM dependents WHERE id = ?", dependentId);
        if (!dep || dep.owner_id !== me.profile.id) throw new ApiError("forbidden", "فرد العائلة غير موجود.");
        patientName = dep.full_name;
      }
      const bid = id("bk");
      await m.run(
        `INSERT INTO bookings (id, customer_id, staff_id, service_id, starts_at, ends_at, status, price_at_booking, currency_at_booking, created_at, dependent_id, patient_name)
         VALUES (?, ?, ?, ?, ?, ?, 'confirmed', ?, ?, ?, ?, ?)`,
        bid, me.profile.id, staffId, serviceId, start, end, sv.price_minor, sv.currency_code, now, dependentId || null, patientName,
      );
      return m.bookingJson((await m.bookingRow(bid))!);
    });
  }

  async findMyBooking(s: Session | null, serviceId: string, staffId: string, startsAtIso: string) {
    const me = this.require(s, ["customer"]);
    const b = await this.one<BookingRow>(
      "SELECT * FROM bookings WHERE customer_id = ? AND service_id = ? AND staff_id = ? AND starts_at = ? AND status = 'confirmed'",
      me.profile.id, serviceId, staffId, Date.parse(startsAtIso),
    );
    return b ? this.bookingJson(b) : null;
  }

  async myBookings(s: Session | null) {
    const me = this.require(s, ["customer"]);
    const rows = await this.all<BookingRow>("SELECT * FROM bookings WHERE customer_id = ? ORDER BY starts_at DESC", me.profile.id);
    return Promise.all(rows.map((b) => this.view(b, "customer")));
  }

  async staffBookings(s: Session | null) {
    const me = this.require(s, ["staff"]);
    const rows = await this.all<BookingRow>("SELECT * FROM bookings WHERE staff_id = ? ORDER BY starts_at", me.staffId ?? "");
    return Promise.all(rows.map((b) => this.view(b, "staff")));
  }

  async allBookings(s: Session | null, staffId?: string, date?: string, status?: string) {
    this.require(s, ["admin"]);
    const rows = (await this.all<BookingRow>("SELECT * FROM bookings ORDER BY starts_at")).filter(
      (b) =>
        (!staffId || b.staff_id === staffId) &&
        (!status || b.status === status) &&
        (!date || localDateOf(b.starts_at) === date),
    );
    return Promise.all(rows.map((b) => this.view(b, "admin")));
  }

  async cancelBooking(s: Session | null, bookingId: string, reasonRaw?: string) {
    const me = this.require(s);
    return this.inTx(async (m) => {
      const b = await m.bookingRow(bookingId);
      if (!b) throw new ApiError("notFound");
      const now = m.now();
      const reason = reasonRaw?.toString().trim() || null;
      const label = b.status === "cancelled" ? "ملغى" : "مكتمل";
      if (me.profile.role === "customer") {
        if (b.customer_id !== me.profile.id) throw new ApiError("forbidden");
        if (b.status !== "confirmed") throw new ApiError("invalidState", `هذا الحجز ${label} ولا يمكن إلغاؤه.`);
        if (b.starts_at < now + 2 * 60 * 60 * 1000) throw new ApiError("cancelWindowPassed");
      } else if (me.profile.role === "admin") {
        if (b.status !== "confirmed") throw new ApiError("invalidState", `هذا الحجز ${label} ولا يمكن إلغاؤه.`);
        if (now >= b.starts_at) throw new ApiError("invalidState", "لا يمكن إلغاء موعد بدأ أو انتهى.");
        if (!reason) throw new ApiError("validation", "سبب الإلغاء إلزامي للمدير.");
      } else {
        throw new ApiError("forbidden");
      }
      await m.run(
        "UPDATE bookings SET status = 'cancelled', cancelled_by = ?, cancelled_at = ?, cancellation_reason = ? WHERE id = ? AND status = 'confirmed'",
        me.profile.id, now, reason, b.id,
      );
      if (b.starts_at > now) await m.notifyWaitlist(b);
      if (me.profile.role === "admin") {
        await m.notify(b.customer_id, "cancelled", "أُلغي موعدك", `ألغت إدارة المركز موعدك. السبب: ${reason}`, { booking_id: b.id });
      }
      return m.bookingJson((await m.bookingRow(b.id))!);
    });
  }

  async completeBooking(s: Session | null, bookingId: string) {
    const me = this.require(s, ["staff", "admin"]);
    return this.inTx(async (m) => {
      const b = await m.bookingRow(bookingId);
      if (!b) throw new ApiError("notFound");
      if (me.profile.role === "staff" && b.staff_id !== me.staffId) throw new ApiError("forbidden");
      if (b.status !== "confirmed") {
        throw new ApiError("invalidState", `هذا الحجز ${b.status === "cancelled" ? "ملغى" : "مكتمل"} بالفعل.`);
      }
      const now = m.now();
      if (now < b.ends_at) throw new ApiError("tooEarly");
      await m.run("UPDATE bookings SET status = 'completed', completed_by = ?, completed_at = ? WHERE id = ?", me.profile.id, now, b.id);
      return m.bookingJson((await m.bookingRow(b.id))!);
    });
  }

  // ─────────────── التقييمات ───────────────

  /** تقييم حقيقي فقط: صاحب الحجز، بعد اكتمال الزيارة، مرة واحدة لكل حجز. */
  async submitReview(s: Session | null, bookingId: string, ratingRaw: unknown, commentRaw?: string) {
    const me = this.require(s, ["customer"]);
    const rating = Number(ratingRaw);
    if (!Number.isInteger(rating) || rating < 1 || rating > 5) throw new ApiError("validation", "اختر تقييماً من 1 إلى 5 نجوم.");
    const comment = commentRaw?.toString().trim().slice(0, 500) || null;
    return this.inTx(async (m) => {
      const b = await m.bookingRow(bookingId);
      if (!b) throw new ApiError("notFound");
      if (b.customer_id !== me.profile.id) throw new ApiError("forbidden");
      if (b.status !== "completed") throw new ApiError("invalidState", "يمكن التقييم بعد اكتمال الزيارة فقط.");
      if (await m.one("SELECT 1 AS x FROM reviews WHERE booking_id = ?", b.id)) {
        throw new ApiError("invalidState", "قيّمت هذه الزيارة مسبقاً.");
      }
      const rid = id("rv");
      await m.run(
        "INSERT INTO reviews (id, booking_id, customer_id, staff_id, rating, comment, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
        rid, b.id, me.profile.id, b.staff_id, rating, comment, m.now(),
      );
      return m.reviewJson((await m.one<ReviewRow>("SELECT * FROM reviews WHERE id = ?", rid))!);
    });
  }

  /** التقييمات العامة: الاسم الأول للمراجع فقط حفاظاً على الخصوصية. */
  async staffReviews(staffId: string) {
    const rows = await this.all<ReviewRow>("SELECT * FROM reviews WHERE staff_id = ? ORDER BY created_at DESC LIMIT 50", staffId);
    return Promise.all(rows.map((r) => this.reviewJson(r)));
  }

  private async reviewJson(r: ReviewRow) {
    const first = ((await this.profile(r.customer_id))?.full_name ?? "مراجع").split(" ")[0];
    return {
      id: r.id, booking_id: r.booking_id, staff_id: r.staff_id, customer_name: first,
      rating: r.rating, comment: r.comment, created_at: iso(r.created_at),
    };
  }


  // ─────────────── الإشعارات ───────────────

  private async notify(profileId: string, kind: string, title: string, body: string, data?: Record<string, unknown>) {
    await this.run(
      "INSERT INTO notifications (id, profile_id, kind, title, body, data_json, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
      id("nt"), profileId, kind, title, body, data ? JSON.stringify(data) : null, this.now(),
    );
  }

  async listNotifications(s: Session | null) {
    const me = this.require(s);
    const rows = await this.all<{ id: string; kind: string; title: string; body: string; data_json: string | null; created_at: number; read_at: number | null }>(
      "SELECT * FROM notifications WHERE profile_id = ? ORDER BY created_at DESC LIMIT 50",
      me.profile.id,
    );
    return rows.map((n) => ({
      id: n.id, kind: n.kind, title: n.title, body: n.body,
      data: n.data_json ? JSON.parse(n.data_json) : null,
      created_at: iso(n.created_at), read: n.read_at != null,
    }));
  }

  async markNotificationsRead(s: Session | null) {
    const me = this.require(s);
    await this.run("UPDATE notifications SET read_at = ? WHERE profile_id = ? AND read_at IS NULL", this.now(), me.profile.id);
    return { ok: true };
  }

  // ─────────────── قائمة الانتظار ───────────────

  async joinWaitlist(s: Session | null, staffId: string, serviceId: string, date: string) {
    const me = this.require(s, ["customer"]);
    if (!isValidDate(String(date ?? ""))) throw new ApiError("validation", "تاريخ غير صالح.");
    const now = this.now();
    if (date < today(now) || date > addDays(today(now), 30)) throw new ApiError("validation", "التاريخ خارج فترة الحجز.");
    return this.inTx(async (m) => {
      const st = await m.staffRow(staffId);
      if (!st || !st.is_active) throw new ApiError("staffUnavailable");
      if (!(await m.linked(staffId, serviceId))) throw new ApiError("staffUnavailable", "الطبيب لا يقدم هذه الخدمة.");
      const existing = await m.one<{ id: string }>(
        "SELECT id FROM waitlist WHERE customer_id = ? AND staff_id = ? AND date = ? AND notified_at IS NULL",
        me.profile.id, staffId, date,
      );
      if (existing) return m.waitlistJson(existing.id);
      const wid = id("wl");
      await m.run(
        "INSERT INTO waitlist (id, customer_id, staff_id, service_id, date, created_at) VALUES (?, ?, ?, ?, ?, ?)",
        wid, me.profile.id, staffId, serviceId, date, m.now(),
      );
      return m.waitlistJson(wid);
    });
  }

  private async waitlistJson(wid: string) {
    const w = (await this.one<{ id: string; staff_id: string; service_id: string; date: string; created_at: number; notified_at: number | null }>(
      "SELECT * FROM waitlist WHERE id = ?",
      wid,
    ))!;
    const st = await this.staffRow(w.staff_id);
    const sv = await this.serviceRow(w.service_id);
    return {
      id: w.id, staff_id: w.staff_id, service_id: w.service_id, date: w.date,
      staff_name: st ? ((await this.profile(st.user_id))?.full_name ?? "—") : "—",
      service_name: sv?.name ?? "—",
      created_at: iso(w.created_at), notified: w.notified_at != null,
    };
  }

  async myWaitlist(s: Session | null) {
    const me = this.require(s, ["customer"]);
    const rows = await this.all<{ id: string }>(
      "SELECT id FROM waitlist WHERE customer_id = ? AND date >= ? ORDER BY date",
      me.profile.id, today(this.now()),
    );
    return Promise.all(rows.map((r) => this.waitlistJson(r.id)));
  }

  async leaveWaitlist(s: Session | null, wid: string) {
    const me = this.require(s, ["customer"]);
    await this.run("DELETE FROM waitlist WHERE id = ? AND customer_id = ?", wid, me.profile.id);
    return { ok: true };
  }

  /** عند تحرر موعد: إشعار كل من ينتظر هذا الطبيب في ذلك اليوم. */
  private async notifyWaitlist(b: BookingRow) {
    const date = localDateOf(b.starts_at);
    const waiting = await this.all<{ id: string; customer_id: string; service_id: string }>(
      "SELECT id, customer_id, service_id FROM waitlist WHERE staff_id = ? AND date = ? AND notified_at IS NULL AND customer_id != ?",
      b.staff_id, date, b.customer_id,
    );
    if (!waiting.length) return;
    const st = await this.staffRow(b.staff_id);
    const doctor = st ? ((await this.profile(st.user_id))?.full_name ?? "الطبيب") : "الطبيب";
    const hh = String(Math.floor(localMinuteOf(b.starts_at) / 60)).padStart(2, "0");
    const mm = String(localMinuteOf(b.starts_at) % 60).padStart(2, "0");
    for (const w of waiting) {
      await this.notify(
        w.customer_id, "waitlist", "فضي موعد! 🎉",
        `أصبح موعد ${hh}:${mm} يوم ${date} متاحاً عند ${doctor}. احجزه قبل غيرك.`,
        { staff_id: b.staff_id, service_id: w.service_id, starts_at: iso(b.starts_at) },
      );
      await this.run("UPDATE waitlist SET notified_at = ? WHERE id = ?", this.now(), w.id);
    }
  }

  // ─────────────── السجل الطبي (ملاحظات الزيارة) ───────────────

  /** الطبيب المخصص فقط يكتب، وبعد بدء الموعد. المراجع يقرأ ملاحظات زياراته. المدير لا يرى السجل الطبي. */
  async saveVisitNote(
    s: Session | null,
    bookingId: string,
    body: { diagnosis?: string; prescription?: string; advice?: string; followUpDays?: number | null },
  ) {
    const me = this.require(s, ["staff"]);
    const clean = (v: unknown) => (v == null ? null : String(v).trim().slice(0, 2000) || null);
    const follow = body.followUpDays == null || body.followUpDays === ("" as unknown) ? null : Number(body.followUpDays);
    if (follow != null && (!Number.isInteger(follow) || follow < 1 || follow > 365)) {
      throw new ApiError("validation", "موعد المراجعة بين 1 و365 يوماً.");
    }
    const diagnosis = clean(body.diagnosis), prescription = clean(body.prescription), advice = clean(body.advice);
    if (!diagnosis && !prescription && !advice && follow == null) throw new ApiError("validation", "اكتب ملاحظة واحدة على الأقل.");
    return this.inTx(async (m) => {
      const b = await m.bookingRow(bookingId);
      if (!b) throw new ApiError("notFound");
      if (b.staff_id !== me.staffId) throw new ApiError("forbidden");
      if (b.status === "cancelled") throw new ApiError("invalidState", "لا ملاحظات لموعد ملغى.");
      if (m.now() < b.starts_at) throw new ApiError("invalidState", "تُكتب الملاحظات بعد بدء الموعد.");
      const existed = await m.one("SELECT 1 AS x FROM visit_notes WHERE booking_id = ?", b.id);
      await m.run(
        `INSERT INTO visit_notes (booking_id, staff_id, customer_id, diagnosis, prescription, advice, follow_up_days, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(booking_id) DO UPDATE SET diagnosis = excluded.diagnosis, prescription = excluded.prescription,
           advice = excluded.advice, follow_up_days = excluded.follow_up_days, updated_at = excluded.updated_at`,
        b.id, b.staff_id, b.customer_id, diagnosis, prescription, advice, follow, m.now(),
      );
      if (!existed) {
        await m.notify(b.customer_id, "visit_note", "ملاحظات زيارتك جاهزة", `أضاف ${me.profile.full_name} ملاحظات وتوصيات زيارتك.`, { booking_id: b.id });
      }
      return m.noteJson(b.id);
    });
  }

  private async noteJson(bookingId: string) {
    const n = await this.one<{ booking_id: string; diagnosis: string | null; prescription: string | null; advice: string | null; follow_up_days: number | null; updated_at: number }>(
      "SELECT * FROM visit_notes WHERE booking_id = ?",
      bookingId,
    );
    return n ? { ...n, updated_at: iso(n.updated_at) } : null;
  }

  async getVisitNote(s: Session | null, bookingId: string) {
    const me = this.require(s, ["customer", "staff"]);
    const b = await this.bookingRow(bookingId);
    if (!b) throw new ApiError("notFound");
    if (me.profile.role === "customer" && b.customer_id !== me.profile.id) throw new ApiError("forbidden");
    if (me.profile.role === "staff" && b.staff_id !== me.staffId) throw new ApiError("forbidden");
    return this.noteJson(b.id);
  }

  // ─────────────── ملف الطبيب ───────────────

  async doctorProfile(staffId: string) {
    const st = await this.staffRow(staffId);
    if (!st || !st.is_active) throw new ApiError("staffUnavailable");
    const extra = (await this.one<{ bio: string | null; experience_years: number | null; languages: string | null; education: string | null }>(
      "SELECT bio, experience_years, languages, education FROM staff WHERE id = ?",
      staffId,
    ))!;
    const patients = (await this.one<{ n: number }>(
      "SELECT COUNT(DISTINCT customer_id) AS n FROM bookings WHERE staff_id = ? AND status = 'completed'",
      staffId,
    ))!.n;
    const [staff, hours, reviews] = await Promise.all([
      this.staffJson(st),
      this.all<HoursRow>("SELECT * FROM working_hours WHERE staff_id = ? ORDER BY weekday, start_minute", staffId),
      this.staffReviews(staffId),
    ]);
    return {
      staff,
      bio: extra.bio,
      experience_years: extra.experience_years,
      languages: extra.languages,
      education: extra.education,
      patients_count: Number(patients),
      hours,
      reviews: reviews.slice(0, 3),
    };
  }

  private async writeDoctorProfile(staffId: string, body: { bio?: string; experienceYears?: number | null; languages?: string; education?: string }) {
    const years = body.experienceYears == null ? null : Number(body.experienceYears);
    if (years != null && (!Number.isInteger(years) || years < 0 || years > 70)) throw new ApiError("validation", "سنوات الخبرة غير صحيحة.");
    const t = (v: unknown, max: number) => (v == null ? null : String(v).trim().slice(0, max) || null);
    await this.run(
      "UPDATE staff SET bio = ?, experience_years = ?, languages = ?, education = ? WHERE id = ?",
      t(body.bio, 1000), years, t(body.languages, 200), t(body.education, 1000), staffId,
    );
    return this.doctorProfile(staffId);
  }

  async adminUpdateDoctorProfile(s: Session | null, staffId: string, body: Parameters<Mawidi["writeDoctorProfile"]>[1]) {
    this.require(s, ["admin"]);
    if (!(await this.staffRow(staffId))) throw new ApiError("notFound");
    return this.writeDoctorProfile(staffId, body);
  }

  async updateMyDoctorProfile(s: Session | null, body: Parameters<Mawidi["writeDoctorProfile"]>[1]) {
    const me = this.require(s, ["staff"]);
    return this.writeDoctorProfile(me.staffId!, body);
  }

  // ─────────────── أفراد العائلة ───────────────

  async listFamily(s: Session | null) {
    const me = this.require(s, ["customer"]);
    return this.all("SELECT id, full_name, relation, birth_year FROM dependents WHERE owner_id = ? ORDER BY created_at", me.profile.id);
  }

  async addFamilyMember(s: Session | null, body: { fullName?: string; relation?: string; birthYear?: number | null }) {
    const me = this.require(s, ["customer"]);
    const name = String(body.fullName ?? "").trim();
    const relation = String(body.relation ?? "").trim();
    if (name.length < 2 || name.length > 60) throw new ApiError("validation", "اكتب الاسم الكامل.");
    if (!relation || relation.length > 30) throw new ApiError("validation", "اختر صلة القرابة.");
    const year = body.birthYear == null ? null : Number(body.birthYear);
    const thisYear = new Date(this.now()).getUTCFullYear();
    if (year != null && (!Number.isInteger(year) || year < 1900 || year > thisYear)) throw new ApiError("validation", "سنة الميلاد غير صحيحة.");
    const count = (await this.one<{ n: number }>("SELECT COUNT(*) AS n FROM dependents WHERE owner_id = ?", me.profile.id))!.n;
    if (Number(count) >= 10) throw new ApiError("validation", "الحد الأقصى 10 أفراد.");
    const did = id("dp");
    await this.run(
      "INSERT INTO dependents (id, owner_id, full_name, relation, birth_year, created_at) VALUES (?, ?, ?, ?, ?, ?)",
      did, me.profile.id, name, relation, year, this.now(),
    );
    return this.one("SELECT id, full_name, relation, birth_year FROM dependents WHERE id = ?", did);
  }

  async removeFamilyMember(s: Session | null, did: string) {
    const me = this.require(s, ["customer"]);
    await this.run("DELETE FROM dependents WHERE id = ? AND owner_id = ?", did, me.profile.id);
    return { ok: true };
  }


  // ─────────────── المحادثة الآمنة (مريض ↔ طبيب) ───────────────

  /** يحق للمريض مراسلة طبيب حجز عنده موعداً مؤكداً أو مكتملاً فقط. */
  private async canChat(customerId: string, staffId: string) {
    return !!(await this.one(
      "SELECT 1 AS x FROM bookings WHERE customer_id = ? AND staff_id = ? AND status IN ('confirmed','completed') LIMIT 1",
      customerId, staffId,
    ));
  }

  private async conversationRow(cid: string) {
    return this.one<ConversationRow>("SELECT * FROM conversations WHERE id = ?", cid);
  }

  /** طرف المحادثة: المريض صاحبها أو الطبيب المعني. لا أحد غيرهما — ولا المدير. */
  private async requireParty(s: Session | null, cid: string) {
    const me = this.require(s, ["customer", "staff"]);
    const c = await this.conversationRow(cid);
    if (!c) throw new ApiError("notFound");
    const isCustomer = me.profile.role === "customer" && c.customer_id === me.profile.id;
    const isDoctor = me.profile.role === "staff" && c.staff_id === me.staffId;
    if (!isCustomer && !isDoctor) throw new ApiError("forbidden");
    return { me, c, isCustomer };
  }

  private async conversationJson(c: ConversationRow, viewerId: string, isCustomer: boolean) {
    const st = await this.staffRow(c.staff_id);
    const doctorName = st ? ((await this.profile(st.user_id))?.full_name ?? "—") : "—";
    const patientName = (await this.profile(c.customer_id))?.full_name ?? "—";
    const last = await this.one<{ body: string; created_at: number; sender_id: string }>(
      "SELECT body, created_at, sender_id FROM messages WHERE conversation_id = ? ORDER BY created_at DESC LIMIT 1",
      c.id,
    );
    const unread = (await this.one<{ n: number }>(
      "SELECT COUNT(*) AS n FROM messages WHERE conversation_id = ? AND sender_id != ? AND read_at IS NULL",
      c.id, viewerId,
    ))!.n;
    return {
      id: c.id,
      staff_id: c.staff_id,
      customer_id: c.customer_id,
      title: isCustomer ? doctorName : patientName,
      subtitle: isCustomer ? (st?.title ?? "") : "مريض",
      is_open: !!c.is_open,
      last_message: last?.body ?? null,
      last_at: iso(last?.created_at ?? c.created_at),
      last_from_me: last ? last.sender_id === viewerId : false,
      unread: Number(unread),
    };
  }

  async listConversations(s: Session | null) {
    const me = this.require(s, ["customer", "staff"]);
    const isCustomer = me.profile.role === "customer";
    const rows = await this.all<ConversationRow>(
      `SELECT c.* FROM conversations c
       WHERE ${isCustomer ? "c.customer_id = ?" : "c.staff_id = ?"}
       ORDER BY COALESCE((SELECT MAX(created_at) FROM messages m WHERE m.conversation_id = c.id), c.created_at) DESC`,
      isCustomer ? me.profile.id : (me.staffId ?? ""),
    );
    return Promise.all(rows.map((c) => this.conversationJson(c, me.profile.id, isCustomer)));
  }

  /** المريض يفتح (أو يستعيد) محادثته مع طبيب. */
  async openConversation(s: Session | null, staffId: string) {
    const me = this.require(s, ["customer"]);
    return this.inTx(async (m) => {
      const st = await m.staffRow(staffId);
      if (!st) throw new ApiError("notFound");
      const existing = await m.one<ConversationRow>(
        "SELECT * FROM conversations WHERE customer_id = ? AND staff_id = ?",
        me.profile.id, staffId,
      );
      if (existing) return m.conversationJson(existing, me.profile.id, true);
      if (!(await m.canChat(me.profile.id, staffId))) {
        throw new ApiError("forbidden", "يمكنك مراسلة الطبيب بعد أن تحجز موعداً عنده.");
      }
      const cid = id("cv");
      await m.run(
        "INSERT INTO conversations (id, customer_id, staff_id, is_open, created_at) VALUES (?, ?, ?, 1, ?)",
        cid, me.profile.id, staffId, m.now(),
      );
      return m.conversationJson((await m.conversationRow(cid))!, me.profile.id, true);
    });
  }

  async listMessages(s: Session | null, cid: string, afterIso?: string) {
    const { me } = await this.requireParty(s, cid);
    const after = afterIso ? Date.parse(afterIso) : 0;
    const rows = await this.all<{ id: string; sender_id: string; body: string; created_at: number; read_at: number | null }>(
      `SELECT * FROM messages WHERE conversation_id = ? AND created_at > ? ORDER BY created_at ASC LIMIT 200`,
      cid, Number.isNaN(after) ? 0 : after,
    );
    return rows.map((r) => ({
      id: r.id, body: r.body, created_at: iso(r.created_at),
      from_me: r.sender_id === me.profile.id, read: r.read_at != null,
    }));
  }

  async sendMessage(s: Session | null, cid: string, bodyRaw: string) {
    const body = String(bodyRaw ?? "").trim();
    if (!body) throw new ApiError("validation", "اكتب رسالة.");
    if (body.length > 2000) throw new ApiError("validation", "الرسالة طويلة جداً (2000 حرف كحد أقصى).");
    const { me, c, isCustomer } = await this.requireParty(s, cid);
    if (!c.is_open) throw new ApiError("invalidState", "أغلق الطبيب هذه المحادثة. يمكنك حجز موعد جديد للتواصل.");
    return this.inTx(async (m) => {
      const mid = id("ms");
      const now = m.now();
      await m.run(
        "INSERT INTO messages (id, conversation_id, sender_id, body, created_at) VALUES (?, ?, ?, ?, ?)",
        mid, cid, me.profile.id, body, now,
      );
      // تنبيه الطرف الآخر مرة واحدة لكل دفعة رسائل غير مقروءة (دون إغراق الجرس)
      const recipient = isCustomer ? (await m.staffRow(c.staff_id))?.user_id : c.customer_id;
      if (recipient) {
        const pending = await m.one(
          "SELECT 1 AS x FROM notifications WHERE profile_id = ? AND kind = 'message' AND read_at IS NULL AND data_json LIKE ?",
          recipient, `%"${cid}"%`,
        );
        if (!pending) {
          await m.notify(recipient, "message", `رسالة جديدة من ${me.profile.full_name}`, body.slice(0, 120), { conversation_id: cid });
        }
      }
      return { id: mid, body, created_at: iso(now), from_me: true, read: false };
    });
  }

  async markConversationRead(s: Session | null, cid: string) {
    const { me } = await this.requireParty(s, cid);
    await this.run(
      "UPDATE messages SET read_at = ? WHERE conversation_id = ? AND sender_id != ? AND read_at IS NULL",
      this.now(), cid, me.profile.id,
    );
    return { ok: true };
  }

  /** الطبيب وحده يغلق المحادثة أو يعيد فتحها. */
  async setConversationOpen(s: Session | null, cid: string, open: boolean) {
    const { me, c, isCustomer } = await this.requireParty(s, cid);
    if (isCustomer) throw new ApiError("forbidden", "الطبيب وحده يغلق المحادثة أو يفتحها.");
    await this.run("UPDATE conversations SET is_open = ? WHERE id = ?", open ? 1 : 0, cid);
    return this.conversationJson({ ...c, is_open: open ? 1 : 0 }, me.profile.id, false);
  }

  // ─────────────── الإدارة ───────────────

  async stats(s: Session | null) {
    this.require(s, ["admin"]);
    const now = this.now();
    const t = today(now);
    const zero = () => ({ confirmed: 0, cancelled: 0, completed: 0 });
    const byStatus = zero();
    const byStaff: Record<string, ReturnType<typeof zero>> = {};
    const staffName = new Map<string, string>();
    for (const st of await this.all<StaffRow>("SELECT * FROM staff ORDER BY rowid")) {
      const name = (await this.profile(st.user_id))?.full_name ?? st.id;
      staffName.set(st.id, name);
      byStaff[name] = zero();
    }
    let todayConfirmed = 0;
    let upcoming = 0;
    for (const b of await this.all<BookingRow>("SELECT * FROM bookings")) {
      byStatus[b.status]++;
      const n = staffName.get(b.staff_id);
      if (n) byStaff[n][b.status]++;
      if (b.status === "confirmed") {
        if (localDateOf(b.starts_at) === t) todayConfirmed++;
        if (b.starts_at > now) upcoming++;
      }
    }
    const activeServices = (await this.one<{ n: number }>("SELECT COUNT(*) AS n FROM services WHERE is_active = 1"))!.n;
    const activeStaff = (await this.one<{ n: number }>("SELECT COUNT(*) AS n FROM staff WHERE is_active = 1"))!.n;
    return {
      by_status: byStatus,
      by_staff: byStaff,
      today_confirmed: todayConfirmed,
      upcoming_confirmed: upcoming,
      active_services: Number(activeServices),
      active_staff: Number(activeStaff),
    };
  }

  /** D-05: رفض أي تغيير يمس حجزاً مؤكداً قادماً، مع قائمة المتأثرين ودون كتابة جزئية. */
  private async conflict(rows: BookingRow[]): Promise<never> {
    const views = await Promise.all(rows.sort((a, b) => a.starts_at - b.starts_at).map((b) => this.view(b, "admin")));
    throw new ApiError("conflictFutureBookings", undefined, views);
  }
  private futureConfirmed(where: string, ...args: InValue[]) {
    return this.all<BookingRow>(`SELECT * FROM bookings WHERE status = 'confirmed' AND ends_at > ? AND ${where}`, this.now(), ...args);
  }

  private validateService(name: string, price: number) {
    if (!String(name ?? "").trim()) throw new ApiError("validation", "اسم الخدمة إلزامي.");
    if (!Number.isInteger(price) || price < 0) throw new ApiError("validation", "السعر لا يمكن أن يكون سالباً.");
  }

  async createService(s: Session | null, name: string, description: string, price: number) {
    this.require(s, ["admin"]);
    this.validateService(name, price);
    const sid = id("sv");
    await this.run(
      "INSERT INTO services (id, name, description, price_minor, currency_code, is_active) VALUES (?, ?, ?, ?, 'SYP', 1)",
      sid, name.trim(), (description ?? "").trim(), price,
    );
    return this.serviceJson((await this.serviceRow(sid))!);
  }

  async updateService(s: Session | null, sid: string, name: string, description: string, price: number) {
    this.require(s, ["admin"]);
    this.validateService(name, price);
    if (!(await this.serviceRow(sid))) throw new ApiError("notFound");
    await this.run(
      "UPDATE services SET name = ?, description = ?, price_minor = ? WHERE id = ?",
      name.trim(), (description ?? "").trim(), price, sid,
    );
    return this.serviceJson((await this.serviceRow(sid))!);
  }

  async setServiceActive(s: Session | null, sid: string, active: boolean) {
    this.require(s, ["admin"]);
    return this.inTx(async (m) => {
      if (!(await m.serviceRow(sid))) throw new ApiError("notFound");
      if (!active) {
        const affected = await m.futureConfirmed("service_id = ?", sid);
        if (affected.length) await m.conflict(affected);
      }
      await m.run("UPDATE services SET is_active = ? WHERE id = ?", active ? 1 : 0, sid);
      return m.serviceJson((await m.serviceRow(sid))!);
    });
  }

  async createStaff(
    s: Session | null,
    body: { fullName: string; title?: string; specialty?: string; serviceIds?: string[]; phone: string; password: string },
  ) {
    this.require(s, ["admin"]);
    const name = String(body.fullName ?? "").trim();
    if (!name) throw new ApiError("validation", "اسم الطبيب إلزامي.");
    const phone = normalizePhone(String(body.phone ?? ""));
    if (!phone) throw new ApiError("validation", "رقم موبايل الطبيب مطلوب بصيغة 09xxxxxxxx (يستخدمه لتسجيل الدخول).");
    if (String(body.password ?? "").length < 6) throw new ApiError("validation", "كلمة سر الطبيب 6 أحرف على الأقل.");
    const hash = hashPassword(String(body.password));
    const serviceIds = [...new Set(body.serviceIds ?? [])];
    return this.inTx(async (m) => {
      if (await m.one("SELECT 1 AS x FROM profiles WHERE phone = ?", phone)) {
        throw new ApiError("validation", "رقم الموبايل مستخدم لحساب آخر.");
      }
      for (const sv of serviceIds) if (!(await m.serviceRow(sv))) throw new ApiError("notFound");
      const uid = id("u");
      const stid = id("st");
      await m.run(
        "INSERT INTO profiles (id, full_name, role, created_at, phone, email, password_hash) VALUES (?, ?, 'staff', ?, ?, NULL, ?)",
        uid, name, m.now(), phone, hash,
      );
      await m.run(
        "INSERT INTO staff (id, user_id, is_active, title, specialty, clinic_json) VALUES (?, ?, 1, ?, ?, NULL)",
        stid, uid, (body.title ?? "").trim(), body.specialty || "general",
      );
      for (const sv of serviceIds) await m.run("INSERT INTO staff_services (staff_id, service_id) VALUES (?, ?)", stid, sv);
      return m.staffJson((await m.staffRow(stid))!);
    });
  }

  async updateStaff(
    s: Session | null,
    stid: string,
    body: { fullName: string; title: string; specialty?: string; clinic?: { name: string; address: string; lat: number; lng: number } | null },
  ) {
    this.require(s, ["admin"]);
    const name = String(body.fullName ?? "").trim();
    if (!name) throw new ApiError("validation", "اسم الطبيب إلزامي.");
    const c = body.clinic;
    if (c && (typeof c.lat !== "number" || typeof c.lng !== "number" || Math.abs(c.lat) > 90 || Math.abs(c.lng) > 180)) {
      throw new ApiError("validation", "إحداثيات الموقع غير صالحة.");
    }
    return this.inTx(async (m) => {
      const st = await m.staffRow(stid);
      if (!st) throw new ApiError("notFound");
      await m.run(
        "UPDATE staff SET title = ?, specialty = ?, clinic_json = COALESCE(?, clinic_json) WHERE id = ?",
        (body.title ?? "").trim(),
        body.specialty || st.specialty,
        c ? JSON.stringify({ name: c.name, address: c.address, lat: c.lat, lng: c.lng }) : null,
        stid,
      );
      await m.run("UPDATE profiles SET full_name = ? WHERE id = ?", name, st.user_id);
      return m.staffJson((await m.staffRow(stid))!);
    });
  }

  async setStaffActive(s: Session | null, stid: string, active: boolean) {
    this.require(s, ["admin"]);
    return this.inTx(async (m) => {
      if (!(await m.staffRow(stid))) throw new ApiError("notFound");
      if (!active) {
        const affected = await m.futureConfirmed("staff_id = ?", stid);
        if (affected.length) await m.conflict(affected);
      }
      await m.run("UPDATE staff SET is_active = ? WHERE id = ?", active ? 1 : 0, stid);
      return m.staffJson((await m.staffRow(stid))!);
    });
  }

  async setStaffService(s: Session | null, stid: string, sid: string, linked: boolean) {
    this.require(s, ["admin"]);
    await this.inTx(async (m) => {
      if (!(await m.staffRow(stid)) || !(await m.serviceRow(sid))) throw new ApiError("notFound");
      const exists = await m.linked(stid, sid);
      if (linked && !exists) await m.run("INSERT INTO staff_services (staff_id, service_id) VALUES (?, ?)", stid, sid);
      if (!linked && exists) {
        const affected = await m.futureConfirmed("staff_id = ? AND service_id = ?", stid, sid);
        if (affected.length) await m.conflict(affected);
        await m.run("DELETE FROM staff_services WHERE staff_id = ? AND service_id = ?", stid, sid);
      }
    });
    return { ok: true };
  }

  async schedule(s: Session | null, stid: string) {
    this.require(s, ["admin"]);
    const st = await this.staffRow(stid);
    if (!st) throw new ApiError("notFound");
    const [staff, hours, offs] = await Promise.all([
      this.staffJson(st),
      this.all<HoursRow>("SELECT * FROM working_hours WHERE staff_id = ? ORDER BY weekday, start_minute", stid),
      this.all<TimeOffRow>("SELECT * FROM time_off WHERE staff_id = ? ORDER BY starts_at", stid),
    ]);
    return { staff, hours, time_off: offs.map((t) => ({ ...t, starts_at: iso(t.starts_at), ends_at: iso(t.ends_at) })) };
  }

  /** بعد تعديل الدوام داخل المعاملة: أي حجز قادم خرج عن الشبكة يُلغي التعديل كله. */
  private async checkHours(stid: string) {
    const hours = await this.hoursOf(stid);
    const affected = (await this.futureConfirmed("staff_id = ?", stid)).filter((b) => !this.onGrid(hours, b.starts_at));
    if (affected.length) await this.conflict(affected);
  }

  private async validatePeriod(stid: string, wd: number, start: number, end: number, excludeId?: string) {
    if (!Number.isInteger(wd) || wd < 1 || wd > 7) throw new ApiError("validation", "يوم الأسبوع غير صالح.");
    if (!Number.isInteger(start) || !Number.isInteger(end) || start < 0 || end > 1440 || end <= start) {
      throw new ApiError("validation", "نهاية الدوام يجب أن تكون بعد بدايته في اليوم نفسه.");
    }
    if (end - start < 30) throw new ApiError("validation", "الفترة يجب أن تتسع لموعد واحد على الأقل (30 دقيقة).");
    const clash = (await this.hoursOf(stid)).some(
      (h) => h.id !== excludeId && h.weekday === wd && overlaps(start, end, h.start_minute, h.end_minute),
    );
    if (clash) throw new ApiError("validation", "الفترة تتداخل مع فترة دوام أخرى في اليوم نفسه.");
  }

  async addHours(s: Session | null, stid: string, wd: number, start: number, end: number) {
    this.require(s, ["admin"]);
    return this.inTx(async (m) => {
      if (!(await m.staffRow(stid))) throw new ApiError("notFound");
      await m.validatePeriod(stid, wd, start, end);
      const hid = id("wh");
      await m.run(
        "INSERT INTO working_hours (id, staff_id, weekday, start_minute, end_minute) VALUES (?, ?, ?, ?, ?)",
        hid, stid, wd, start, end,
      );
      await m.checkHours(stid);
      return m.one<HoursRow>("SELECT * FROM working_hours WHERE id = ?", hid);
    });
  }

  async updateHours(s: Session | null, hid: string, start: number, end: number) {
    this.require(s, ["admin"]);
    return this.inTx(async (m) => {
      const old = await m.one<HoursRow>("SELECT * FROM working_hours WHERE id = ?", hid);
      if (!old) throw new ApiError("notFound");
      await m.validatePeriod(old.staff_id, old.weekday, start, end, hid);
      await m.run("UPDATE working_hours SET start_minute = ?, end_minute = ? WHERE id = ?", start, end, hid);
      await m.checkHours(old.staff_id);
      return m.one<HoursRow>("SELECT * FROM working_hours WHERE id = ?", hid);
    });
  }

  async deleteHours(s: Session | null, hid: string) {
    this.require(s, ["admin"]);
    await this.inTx(async (m) => {
      const old = await m.one<HoursRow>("SELECT * FROM working_hours WHERE id = ?", hid);
      if (!old) throw new ApiError("notFound");
      await m.run("DELETE FROM working_hours WHERE id = ?", hid);
      await m.checkHours(old.staff_id);
    });
    return { ok: true };
  }

  async addTimeOff(s: Session | null, stid: string, startsIso: string, endsIso: string, reason?: string) {
    this.require(s, ["admin"]);
    const start = Date.parse(startsIso);
    const end = Date.parse(endsIso);
    if (Number.isNaN(start) || Number.isNaN(end) || end <= start) {
      throw new ApiError("validation", "نهاية الإجازة يجب أن تكون بعد بدايتها.");
    }
    return this.inTx(async (m) => {
      if (!(await m.staffRow(stid))) throw new ApiError("notFound");
      const affected = await m.futureConfirmed("staff_id = ? AND starts_at < ? AND ends_at > ?", stid, end, start);
      if (affected.length) await m.conflict(affected);
      const tid = id("to");
      await m.run(
        "INSERT INTO time_off (id, staff_id, starts_at, ends_at, reason) VALUES (?, ?, ?, ?, ?)",
        tid, stid, start, end, reason?.trim() || null,
      );
      const t = (await m.one<TimeOffRow>("SELECT * FROM time_off WHERE id = ?", tid))!;
      return { ...t, starts_at: iso(t.starts_at), ends_at: iso(t.ends_at) };
    });
  }

  async deleteTimeOff(s: Session | null, tid: string) {
    this.require(s, ["admin"]);
    if (!(await this.one("SELECT 1 AS x FROM time_off WHERE id = ?", tid))) throw new ApiError("notFound");
    await this.run("DELETE FROM time_off WHERE id = ?", tid);
    return { ok: true };
  }
}
