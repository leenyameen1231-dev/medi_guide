import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { openDb } from "./db.js";
import { ApiError, Mawidi } from "./logic.js";
import { localToUtc, localMinuteOf, startOfDayUtc } from "./time.js";

// الآن: الثلاثاء 2026-12-01 08:00 بتوقيت دمشق. يوم الاختبار: الخميس 2026-12-03 (د. أحمد 09:00–13:00).
const NOW = localToUtc("2026-12-01", 8 * 60)!;
const D = "2026-12-03";
const at = (hhmm: string, date = D) => {
  const [h, m] = hhmm.split(":").map(Number);
  return new Date(localToUtc(date, h * 60 + m)!).toISOString();
};

async function setup() {
  let now = NOW;
  const file = join(mkdtempSync(join(tmpdir(), "mawidi-")), "test.db");
  const app = new Mawidi(await openDb(file), () => now);
  const login = async (phone: string, pw: string) => (await app.sessionFromToken((await app.login(phone, pw)).token))!;
  return { app, login, setNow: (ms: number) => (now = ms) };
}

const code = (c: string) => (e: unknown) => e instanceof ApiError && e.code === c;

/** يتوقع رفض العملية بخطأ يطابق الشرط. */
async function rejects(fn: () => Promise<unknown>, check: (e: unknown) => boolean) {
  await assert.rejects(fn(), (e) => {
    assert.ok(check(e), `unexpected error: ${String(e)}`);
    return true;
  });
}

test("Damascus time: UTC+3 and 2021 DST gap", () => {
  assert.equal(new Date(localToUtc(D, 540)!).getUTCHours(), 6);
  assert.equal(localMinuteOf(localToUtc(D, 570)!), 570);
  assert.equal(localToUtc("2021-03-26", 0), null);
  assert.equal(localMinuteOf(startOfDayUtc("2021-03-26")), 60);
});

test("حجز من جهاز يظهر على جهاز آخر وللطبيب والمدير", async () => {
  const { app, login } = await setup();
  const laptop = await login("0944111222", "123456");
  const phone = await login("0944 111 222", "123456"); // جلسة ثانية لنفس الحساب
  const b = await app.createBooking(laptop, "sv-general", "st-a", at("09:00"));
  assert.equal(b.status, "confirmed");
  assert.equal(b.price_at_booking, 5000000);
  assert.deepEqual((await app.myBookings(phone)).map((v) => v.booking.id), [b.id]);

  const doctor = await login("0911000001", "doctor123");
  const v = (await app.staffBookings(doctor))[0];
  assert.equal(v.customer_name, "سارة الخطيب");
  assert.equal(v.customer_phone, null);
  const admin = await login("0911000000", "admin123");
  assert.equal((await app.allBookings(admin))[0].customer_phone, "0944111222");
});

test("لا حجز مزدوج: الموعد يختفي من المتاح ويُرفض لمراجع آخر", async () => {
  const { app, login } = await setup();
  await app.createBooking(await login("0944111222", "123456"), "sv-general", "st-a", at("09:00"));
  const other = await login("0933555777", "123456");
  await rejects(() => app.createBooking(other, "sv-general", "st-a", at("09:00")), code("slotTaken"));
  const slots = (await app.getSlots("sv-general", "st-a", D)).map((s) => s.starts_at);
  assert.ok(!slots.includes(at("09:00")));
  assert.ok(slots.includes(at("09:30")));
});

test("طلبان متزامنان لنفس الموعد: نجاح واحد فقط", async () => {
  const { app, login } = await setup();
  const sara = await login("0944111222", "123456");
  const moh = await login("0933555777", "123456");
  const results = await Promise.allSettled([
    app.createBooking(sara, "sv-general", "st-a", at("10:00")),
    app.createBooking(moh, "sv-general", "st-a", at("10:00")),
  ]);
  assert.equal(results.filter((r) => r.status === "fulfilled").length, 1);
});

test("التسجيل: مراجع فقط، رقم فريد، ودخول بكلمة السر", async () => {
  const { app } = await setup();
  const r = await app.register("علي حسن", "+963 944 000 111", "secret1");
  assert.equal(r.session.profile.role, "customer");
  assert.equal(r.session.profile.phone, "0944000111");
  await rejects(() => app.register("آخر", "0944000111", "secret1"), code("validation"));
  await rejects(() => app.login("0944000111", "wrong"), code("authRequired"));
  assert.ok((await app.login("0944000111", "secret1")).token);
});

test("الإلغاء: ساعتان بالضبط مسموح، أقل مرفوض؛ المدير بسبب إلزامي", async () => {
  const { app, login, setNow } = await setup();
  const sara = await login("0944111222", "123456");
  const b1 = await app.createBooking(sara, "sv-general", "st-a", at("12:00"));
  const b2 = await app.createBooking(sara, "sv-general", "st-a", at("12:30"));
  setNow(Date.parse(at("10:00")));
  assert.equal((await app.cancelBooking(sara, b1.id)).status, "cancelled");
  setNow(Date.parse(at("10:31")));
  await rejects(() => app.cancelBooking(sara, b2.id), code("cancelWindowPassed"));
  const admin = await login("0911000000", "admin123");
  await rejects(() => app.cancelBooking(admin, b2.id, " "), code("validation"));
  assert.equal((await app.cancelBooking(admin, b2.id, "طارئ")).cancellation_reason, "طارئ");
});

test("الإكمال: الطبيب المخصص بعد النهاية فقط", async () => {
  const { app, login, setNow } = await setup();
  const b = await app.createBooking(await login("0944111222", "123456"), "sv-general", "st-a", at("09:00"));
  const ahmad = await login("0911000001", "doctor123");
  const layla = await login("0911000002", "doctor123");
  setNow(Date.parse(at("09:29")));
  await rejects(() => app.completeBooking(ahmad, b.id), code("tooEarly"));
  setNow(Date.parse(at("09:30")));
  await rejects(() => app.completeBooking(layla, b.id), code("forbidden"));
  assert.equal((await app.completeBooking(ahmad, b.id)).status, "completed");
});

test("D-05: تعطيل الطبيب أو تغيير الدوام يُرفض كلياً مع المتأثرين", async () => {
  const { app, login } = await setup();
  await app.createBooking(await login("0944111222", "123456"), "sv-general", "st-a", at("09:00"));
  const admin = await login("0911000000", "admin123");
  await rejects(
    () => app.setStaffActive(admin, "st-a", false),
    (e) => code("conflictFutureBookings")(e) && (e as ApiError).affected.length === 1,
  );
  const thu = (await app.schedule(admin, "st-a")).hours.find((h) => h.weekday === 4 && h.start_minute === 540)!;
  await rejects(() => app.updateHours(admin, thu.id, 600, 780), code("conflictFutureBookings"));
  assert.equal((await app.schedule(admin, "st-a")).hours.find((h) => h.id === thu.id)!.start_minute, 540);
});

test("الصلاحيات: المراجع والطبيب لا يديرون ولا يرون حجوزات غيرهم", async () => {
  const { app, login } = await setup();
  const sara = await login("0944111222", "123456");
  const doctor = await login("0911000001", "doctor123");
  await rejects(() => app.stats(sara), code("forbidden"));
  await rejects(() => app.allBookings(doctor), code("forbidden"));
  await rejects(() => app.createBooking(doctor, "sv-general", "st-a", at("09:00")), code("forbidden"));
  await rejects(() => app.createBooking(null, "sv-general", "st-a", at("09:00")), code("authRequired"));
});

test("التقييم: بعد اكتمال الزيارة فقط، مرة واحدة، ويظهر في متوسط الطبيب", async () => {
  const { app, login, setNow } = await setup();
  const sara = await login("0944111222", "123456");
  const b = await app.createBooking(sara, "sv-general", "st-a", at("09:00"));
  await rejects(() => app.submitReview(sara, b.id, 5, "ممتاز"), code("invalidState"));
  setNow(Date.parse(at("10:00")));
  await app.completeBooking(await login("0911000001", "doctor123"), b.id);
  const moh = await login("0933555777", "123456");
  await rejects(() => app.submitReview(moh, b.id, 5), code("forbidden"));
  await rejects(() => app.submitReview(sara, b.id, 6), code("validation"));
  const r = await app.submitReview(sara, b.id, 4, "  طبيب متعاون  ");
  assert.equal(r.customer_name, "سارة");
  assert.equal(r.comment, "طبيب متعاون");
  await rejects(() => app.submitReview(sara, b.id, 5), code("invalidState"));
  const ahmad = (await app.listStaff(null)).find((s) => s.id === "st-a")!;
  assert.equal(ahmad.rating_count, 1);
  assert.equal(ahmad.rating_avg, 4);
  assert.equal((await app.myBookings(sara))[0].my_rating, 4);
});

test("قائمة الانتظار: إلغاء موعد يُشعر المنتظرين لنفس الطبيب واليوم", async () => {
  const { app, login, setNow } = await setup();
  const sara = await login("0944111222", "123456");
  const moh = await login("0933555777", "123456");
  const b = await app.createBooking(sara, "sv-general", "st-a", at("09:00"));
  const w = await app.joinWaitlist(moh, "st-a", "sv-general", D);
  assert.equal(w.notified, false);
  assert.equal((await app.joinWaitlist(moh, "st-a", "sv-general", D)).id, w.id); // لا تكرار
  setNow(Date.parse(at("06:00")));
  await app.cancelBooking(sara, b.id);
  const notes = await app.listNotifications(moh);
  assert.equal(notes.length, 1);
  assert.equal(notes[0].kind, "waitlist");
  assert.equal((notes[0].data as { starts_at: string }).starts_at, at("09:00"));
  assert.equal((await app.myWaitlist(moh))[0].notified, true);
  await app.markNotificationsRead(moh);
  assert.equal((await app.listNotifications(moh))[0].read, true);
});

test("السجل الطبي: الطبيب المخصص يكتب بعد بدء الموعد والمراجع يقرأ، والمدير لا يرى", async () => {
  const { app, login, setNow } = await setup();
  const sara = await login("0944111222", "123456");
  const ahmad = await login("0911000001", "doctor123");
  const layla = await login("0911000002", "doctor123");
  const admin = await login("0911000000", "admin123");
  const b = await app.createBooking(sara, "sv-general", "st-a", at("09:00"));
  await rejects(() => app.saveVisitNote(ahmad, b.id, { diagnosis: "x" }), code("invalidState"));
  setNow(Date.parse(at("09:10")));
  await rejects(() => app.saveVisitNote(layla, b.id, { diagnosis: "x" }), code("forbidden"));
  await rejects(() => app.saveVisitNote(ahmad, b.id, {}), code("validation"));
  const n = await app.saveVisitNote(ahmad, b.id, { diagnosis: "التهاب بلعوم", prescription: "سوائل وراحة", followUpDays: 7 });
  assert.equal(n!.follow_up_days, 7);
  assert.equal((await app.getVisitNote(sara, b.id))!.diagnosis, "التهاب بلعوم");
  await rejects(() => app.getVisitNote(admin, b.id), code("forbidden"));
  assert.equal((await app.myBookings(sara))[0].has_note, true);
  assert.equal((await app.listNotifications(sara))[0].kind, "visit_note");
});

test("العائلة: الحجز لفرد من العائلة يحمل اسمه، ولا يمكن استخدام فرد لحساب آخر", async () => {
  const { app, login } = await setup();
  const sara = await login("0944111222", "123456");
  const moh = await login("0933555777", "123456");
  const kid = (await app.addFamilyMember(sara, { fullName: "علي الخطيب", relation: "ابن", birthYear: 2019 })) as { id: string };
  assert.equal((await app.listFamily(sara)).length, 1);
  const b = await app.createBooking(sara, "sv-peds", "st-c", at("10:00", "2026-12-02"), kid.id);
  assert.equal(b.patient_name, "علي الخطيب");
  const doctor = await login("0911000003", "doctor123");
  assert.equal((await app.staffBookings(doctor))[0].patient_name, "علي الخطيب");
  await rejects(() => app.createBooking(moh, "sv-peds", "st-c", at("10:30", "2026-12-02"), kid.id), code("forbidden"));
});

test("ملف الطبيب: نبذة وخبرة ودوام، والمدير والطبيب يعدّلان", async () => {
  const { app, login } = await setup();
  const p = await app.doctorProfile("st-a");
  assert.ok(p.bio && p.experience_years! > 0);
  assert.ok(p.hours.length > 0);
  const admin = await login("0911000000", "admin123");
  const up = await app.adminUpdateDoctorProfile(admin, "st-a", { bio: "نبذة جديدة", experienceYears: 20, languages: "العربية", education: "دمشق" });
  assert.equal(up.experience_years, 20);
  const ahmad = await login("0911000001", "doctor123");
  assert.equal((await app.updateMyDoctorProfile(ahmad, { bio: "عني", experienceYears: 21 })).bio, "عني");
  const sara = await login("0944111222", "123456");
  await rejects(() => app.updateMyDoctorProfile(sara, { bio: "x" }), code("forbidden"));
});

test("المحادثة: بعد الحجز فقط، بين الطرفين فقط، والطبيب يغلقها، والمدير لا يرى", async () => {
  const { app, login } = await setup();
  const sara = await login("0944111222", "123456");
  const moh = await login("0933555777", "123456");
  const ahmad = await login("0911000001", "doctor123");
  const layla = await login("0911000002", "doctor123");
  const admin = await login("0911000000", "admin123");

  await rejects(() => app.openConversation(sara, "st-a"), code("forbidden")); // لا حجز بعد
  await app.createBooking(sara, "sv-general", "st-a", at("09:00"));
  const conv = await app.openConversation(sara, "st-a");
  assert.equal(conv.title, "د. أحمد الحسن");
  assert.equal((await app.openConversation(sara, "st-a")).id, conv.id); // نفس المحادثة

  await app.sendMessage(sara, conv.id, "  مرحباً دكتور، عندي سؤال عن الدواء  ");
  const docList = await app.listConversations(ahmad);
  assert.equal(docList[0].title, "سارة الخطيب");
  assert.equal(docList[0].unread, 1);
  assert.equal((await app.listNotifications(ahmad))[0].kind, "message");

  const msgs = await app.listMessages(ahmad, conv.id);
  assert.equal(msgs[0].body, "مرحباً دكتور، عندي سؤال عن الدواء");
  assert.equal(msgs[0].from_me, false);
  await app.markConversationRead(ahmad, conv.id);
  assert.equal((await app.listConversations(ahmad))[0].unread, 0);
  await app.sendMessage(ahmad, conv.id, "تفضلي");

  // غير الأطراف لا يصلون
  await rejects(() => app.listMessages(moh, conv.id), code("forbidden"));
  await rejects(() => app.listMessages(layla, conv.id), code("forbidden"));
  await rejects(() => app.listMessages(admin, conv.id), code("forbidden"));
  await rejects(() => app.sendMessage(sara, conv.id, "   "), code("validation"));

  // الطبيب يغلق: المريض لا يرسل
  await rejects(() => app.setConversationOpen(sara, conv.id, false), code("forbidden"));
  await app.setConversationOpen(ahmad, conv.id, false);
  await rejects(() => app.sendMessage(sara, conv.id, "؟"), code("invalidState"));
  await app.setConversationOpen(ahmad, conv.id, true);
  await app.sendMessage(sara, conv.id, "شكراً");
  assert.equal((await app.listMessages(sara, conv.id)).length, 3);
});
