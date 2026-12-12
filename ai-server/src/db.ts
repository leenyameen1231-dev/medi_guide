// قاعدة البيانات المشتركة. محلياً: ملف SQLite (data/mawidi.db).
// على الإنترنت: Turso (SQLite سحابي مجاني) عبر DATABASE_URL و DATABASE_AUTH_TOKEN.
import { createClient, type Client, type InStatement, type ResultSet } from "@libsql/client";
import { mkdirSync } from "node:fs";
import { dirname } from "node:path";
import { hashPassword } from "./auth.js";

export type Db = Client;
/** أي شيء ينفّذ استعلاماً: العميل نفسه أو معاملة مفتوحة. */
export type Exec = { execute(stmt: InStatement): Promise<ResultSet> };

const SCHEMA = `
CREATE TABLE IF NOT EXISTS profiles (
  id TEXT PRIMARY KEY,
  full_name TEXT NOT NULL CHECK (length(trim(full_name)) > 0),
  role TEXT NOT NULL CHECK (role IN ('customer','staff','admin')),
  created_at INTEGER NOT NULL,
  phone TEXT NOT NULL UNIQUE,
  email TEXT,
  password_hash TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS sessions (
  token TEXT PRIMARY KEY,
  profile_id TEXT NOT NULL REFERENCES profiles(id),
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS staff (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL UNIQUE REFERENCES profiles(id),
  is_active INTEGER NOT NULL,
  title TEXT NOT NULL DEFAULT '',
  specialty TEXT NOT NULL DEFAULT 'general',
  clinic_json TEXT
);
CREATE TABLE IF NOT EXISTS services (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  price_minor INTEGER NOT NULL CHECK (price_minor >= 0),
  currency_code TEXT NOT NULL DEFAULT 'SYP',
  is_active INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS staff_services (
  staff_id TEXT NOT NULL REFERENCES staff(id),
  service_id TEXT NOT NULL REFERENCES services(id),
  PRIMARY KEY (staff_id, service_id)
);
CREATE TABLE IF NOT EXISTS working_hours (
  id TEXT PRIMARY KEY,
  staff_id TEXT NOT NULL REFERENCES staff(id),
  weekday INTEGER NOT NULL CHECK (weekday BETWEEN 1 AND 7),
  start_minute INTEGER NOT NULL,
  end_minute INTEGER NOT NULL CHECK (end_minute > start_minute)
);
CREATE TABLE IF NOT EXISTS time_off (
  id TEXT PRIMARY KEY,
  staff_id TEXT NOT NULL REFERENCES staff(id),
  starts_at INTEGER NOT NULL,
  ends_at INTEGER NOT NULL CHECK (ends_at > starts_at),
  reason TEXT
);
CREATE TABLE IF NOT EXISTS bookings (
  id TEXT PRIMARY KEY,
  customer_id TEXT NOT NULL REFERENCES profiles(id),
  staff_id TEXT NOT NULL REFERENCES staff(id),
  service_id TEXT NOT NULL REFERENCES services(id),
  starts_at INTEGER NOT NULL,
  ends_at INTEGER NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('confirmed','cancelled','completed')),
  price_at_booking INTEGER NOT NULL,
  currency_at_booking TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  cancelled_by TEXT,
  cancelled_at INTEGER,
  cancellation_reason TEXT,
  completed_by TEXT,
  completed_at INTEGER
);
CREATE TABLE IF NOT EXISTS reviews (
  id TEXT PRIMARY KEY,
  booking_id TEXT NOT NULL UNIQUE REFERENCES bookings(id),
  customer_id TEXT NOT NULL REFERENCES profiles(id),
  staff_id TEXT NOT NULL REFERENCES staff(id),
  rating INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment TEXT,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS reviews_staff ON reviews(staff_id, created_at);
CREATE INDEX IF NOT EXISTS bookings_staff ON bookings(staff_id, starts_at);
CREATE INDEX IF NOT EXISTS bookings_customer ON bookings(customer_id);
CREATE TABLE IF NOT EXISTS notifications (
  id TEXT PRIMARY KEY,
  profile_id TEXT NOT NULL REFERENCES profiles(id),
  kind TEXT NOT NULL,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  data_json TEXT,
  created_at INTEGER NOT NULL,
  read_at INTEGER
);
CREATE INDEX IF NOT EXISTS notifications_profile ON notifications(profile_id, created_at);
CREATE TABLE IF NOT EXISTS waitlist (
  id TEXT PRIMARY KEY,
  customer_id TEXT NOT NULL REFERENCES profiles(id),
  staff_id TEXT NOT NULL REFERENCES staff(id),
  service_id TEXT NOT NULL REFERENCES services(id),
  date TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  notified_at INTEGER
);
CREATE INDEX IF NOT EXISTS waitlist_staff_date ON waitlist(staff_id, date);
CREATE TABLE IF NOT EXISTS visit_notes (
  booking_id TEXT PRIMARY KEY REFERENCES bookings(id),
  staff_id TEXT NOT NULL REFERENCES staff(id),
  customer_id TEXT NOT NULL REFERENCES profiles(id),
  diagnosis TEXT,
  prescription TEXT,
  advice TEXT,
  follow_up_days INTEGER,
  updated_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS dependents (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES profiles(id),
  full_name TEXT NOT NULL,
  relation TEXT NOT NULL,
  birth_year INTEGER,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS dependents_owner ON dependents(owner_id);
CREATE TABLE IF NOT EXISTS conversations (
  id TEXT PRIMARY KEY,
  customer_id TEXT NOT NULL REFERENCES profiles(id),
  staff_id TEXT NOT NULL REFERENCES staff(id),
  is_open INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  UNIQUE (customer_id, staff_id)
);
CREATE TABLE IF NOT EXISTS messages (
  id TEXT PRIMARY KEY,
  conversation_id TEXT NOT NULL REFERENCES conversations(id),
  sender_id TEXT NOT NULL REFERENCES profiles(id),
  body TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  read_at INTEGER
);
CREATE INDEX IF NOT EXISTS messages_conversation ON messages(conversation_id, created_at);
`;

export async function openDb(url: string, authToken?: string): Promise<Db> {
  let u = url;
  if (!/^(libsql|https?|wss?|file):/.test(u)) {
    mkdirSync(dirname(u), { recursive: true });
    u = `file:${u}`;
  }
  const db = createClient({ url: u, authToken });
  await db.executeMultiple(SCHEMA);
  await migrate(db);
  const r = await db.execute("SELECT COUNT(*) AS n FROM profiles");
  if (Number(r.rows[0].n) === 0) await seed(db);
  await seedDoctorProfiles(db);
  return db;
}

/** إضافة الأعمدة الجديدة لقواعد بيانات قائمة دون فقد أي بيانات. */
async function migrate(db: Db) {
  const add = async (table: string, cols: Record<string, string>) => {
    const info = await db.execute(`PRAGMA table_info(${table})`);
    const have = new Set(info.rows.map((r) => String(r.name)));
    for (const [c, type] of Object.entries(cols)) {
      if (!have.has(c)) await db.execute(`ALTER TABLE ${table} ADD COLUMN ${c} ${type}`);
    }
  };
  await add("staff", { bio: "TEXT", experience_years: "INTEGER", languages: "TEXT", education: "TEXT" });
  await add("bookings", { dependent_id: "TEXT", patient_name: "TEXT" });
}

/** نبذة افتراضية لأطباء التجربة — تُكتب فقط إن كانت فارغة، ويعدّلها المدير. */
async function seedDoctorProfiles(db: Db) {
  const stmts: InStatement[] = Object.entries(DOCTOR_PROFILES).map(([id, p]) => ({
    sql: "UPDATE staff SET bio = ?, experience_years = ?, languages = ?, education = ? WHERE id = ? AND bio IS NULL",
    args: [p.bio, p.years, p.languages, p.education, id],
  }));
  await db.batch(stmts, "write");
}

let tail: Promise<unknown> = Promise.resolve();

/**
 * تنفيذ ذري ومتسلسل: معاملة كتابة واحدة في كل مرة (لا حجز مزدوج)،
 * وإما تُحفظ كل التغييرات أو لا شيء.
 */
export function tx<T>(db: Db, fn: (t: Exec) => Promise<T>): Promise<T> {
  const run = async () => {
    const t = await db.transaction("write");
    try {
      const r = await fn(t);
      await t.commit();
      return r;
    } catch (e) {
      await t.rollback().catch(() => {});
      throw e;
    } finally {
      t.close();
    }
  };
  const p = tail.then(run, run);
  tail = p.catch(() => {});
  return p;
}

// ─────────────── بيانات البداية ───────────────

type Clinic = { name: string; address: string; lat: number; lng: number };

const DOCTORS: Array<[string, string, string, string, string, Clinic]> = [
  ["st-a", "د. أحمد الحسن", "0911000001", "طب عام وباطنية", "general", { name: "عيادة د. أحمد الحسن", address: "دمشق — المالكي، شارع عبد المنعم رياض", lat: 33.5235, lng: 36.283 }],
  ["st-b", "د. ليلى منصور", "0911000002", "طب الأسنان", "dental", { name: "مركز ابتسامة لطب الأسنان", address: "دمشق — المزة، فيلات غربية", lat: 33.504, lng: 36.256 }],
  ["st-c", "د. يوسف قاسم", "0911000003", "طب الأطفال", "pediatrics", { name: "عيادة الطفل السليم", address: "دمشق — أبو رمانة، شارع الجلاء", lat: 33.518, lng: 36.287 }],
  ["st-d", "د. رنا الشامي", "0911000004", "الأمراض الجلدية", "dermatology", { name: "عيادة د. رنا الشامي للجلدية", address: "دمشق — الشعلان", lat: 33.516, lng: 36.293 }],
  ["st-e", "د. سامر الحلبي", "0911000005", "أمراض القلب", "cardiology", { name: "عيادة القلب التخصصية", address: "دمشق — البرامكة، قرب المشفى الوطني", lat: 33.508, lng: 36.288 }],
  ["st-f", "د. هبة العمر", "0911000006", "أنف وأذن وحنجرة", "ent", { name: "عيادة د. هبة العمر", address: "دمشق — المزة، أوتوستراد المزة", lat: 33.5005, lng: 36.249 }],
  ["st-g", "د. مازن الخوري", "0911000007", "طب العيون", "ophthalmology", { name: "مركز النور لطب العيون", address: "دمشق — باب توما", lat: 33.513, lng: 36.317 }],
  ["st-h", "د. نور الدين ياسين", "0911000008", "العظمية والمفاصل", "orthopedics", { name: "عيادة د. نور الدين ياسين", address: "دمشق — كفرسوسة", lat: 33.495, lng: 36.273 }],
  ["st-i", "د. لينا حداد", "0911000009", "طب عام وطب الأسرة", "general", { name: "عيادة الأسرة", address: "ريف دمشق — جرمانا، الساحة الرئيسية", lat: 33.487, lng: 36.346 }],
];

type DoctorProfile = { bio: string; years: number; languages: string; education: string };

/** بيانات تجريبية لأطباء seed (أسماء وهمية) — تُستبدل ببيانات الأطباء الحقيقيين من لوحة المدير. */
const DOCTOR_PROFILES: Record<string, DoctorProfile> = {
  "st-a": { bio: "يهتم بالتشخيص الشامل للأمراض الباطنية المزمنة كالضغط والسكري، ومتابعة الحالات العامة للبالغين.", years: 15, languages: "العربية، الإنكليزية", education: "دكتوراه في الطب — جامعة دمشق\nاختصاص الأمراض الباطنة" },
  "st-b": { bio: "تقدّم رعاية شاملة للأسنان: الفحص الدوري والتنظيف وحشوات التجميل، مع اهتمام خاص بالمرضى القلقين.", years: 10, languages: "العربية، الإنكليزية، الفرنسية", education: "إجازة في طب الأسنان — جامعة دمشق\nماجستير في مداواة الأسنان" },
  "st-c": { bio: "يتابع نمو الأطفال منذ الولادة حتى المراهقة، واللقاحات، والتهابات الطفولة الشائعة.", years: 12, languages: "العربية، الإنكليزية", education: "دكتوراه في الطب\nاختصاص طب الأطفال وحديثي الولادة" },
  "st-d": { bio: "تشخيص وعلاج الأمراض الجلدية وحب الشباب والإكزيما، والعناية بصحة البشرة والشعر.", years: 9, languages: "العربية، الإنكليزية", education: "دكتوراه في الطب\nاختصاص الأمراض الجلدية والتناسلية" },
  "st-e": { bio: "متابعة أمراض القلب وارتفاع الضغط واضطرابات النظم، مع تخطيط القلب في العيادة.", years: 18, languages: "العربية، الإنكليزية، الألمانية", education: "دكتوراه في الطب\nاختصاص أمراض القلب والأوعية" },
  "st-f": { bio: "علاج التهابات الأذن والجيوب واللوزتين واضطرابات السمع والصوت.", years: 11, languages: "العربية، الإنكليزية", education: "دكتوراه في الطب\nاختصاص أذن وأنف وحنجرة" },
  "st-g": { bio: "فحص النظر وتصحيحه، ومتابعة الماء الأزرق والأبيض والتهابات العين.", years: 14, languages: "العربية، الإنكليزية", education: "دكتوراه في الطب\nاختصاص أمراض العين وجراحتها" },
  "st-h": { bio: "علاج آلام المفاصل والظهر والإصابات الرياضية، والتأهيل بعد الكسور.", years: 16, languages: "العربية، الإنكليزية، الروسية", education: "دكتوراه في الطب\nاختصاص الجراحة العظمية" },
  "st-i": { bio: "طب الأسرة: رعاية أولية لكل أفراد العائلة، والمتابعة الوقائية والفحوص الدورية.", years: 7, languages: "العربية، الإنكليزية", education: "دكتوراه في الطب\nاختصاص طب الأسرة" },
};

const SERVICES: Array<[string, string, string, number, boolean]> = [
  ["sv-general", "كشفية عامة", "فحص سريري شامل وتشخيص ووصفة", 5000000, true],
  ["sv-followup", "مراجعة", "متابعة حالة سابقة خلال شهر", 2500000, true],
  ["sv-dental", "فحص وتنظيف أسنان", "فحص دوري وتنظيف جير", 7500000, true],
  ["sv-peds", "كشفية أطفال", "فحص نمو ولقاحات واستشارة", 6000000, true],
  ["sv-derm", "استشارة جلدية", "تشخيص الأمراض الجلدية والعناية بالبشرة", 7000000, true],
  ["sv-cardio", "استشارة قلبية", "فحص القلب والضغط وتخطيط عند الحاجة", 8000000, true],
  ["sv-ent", "فحص أنف وأذن وحنجرة", "التهابات الأذن والجيوب والحلق والسمع", 6500000, true],
  ["sv-eye", "فحص عيون ونظر", "قياس النظر وفحص قاع العين والتهابات العين", 6000000, true],
  ["sv-ortho", "استشارة عظمية", "آلام المفاصل والظهر والإصابات الرياضية", 7000000, true],
  ["sv-ecg", "تخطيط قلب", "متوقفة مؤقتاً", 4000000, false],
];

const LINKS: Record<string, string[]> = {
  "st-a": ["sv-general", "sv-followup", "sv-ecg"],
  "st-b": ["sv-dental", "sv-followup"],
  "st-c": ["sv-peds", "sv-general", "sv-followup"],
  "st-d": ["sv-derm", "sv-followup"],
  "st-e": ["sv-cardio", "sv-ecg", "sv-followup"],
  "st-f": ["sv-ent", "sv-followup"],
  "st-g": ["sv-eye", "sv-followup"],
  "st-h": ["sv-ortho", "sv-followup"],
  "st-i": ["sv-general", "sv-followup"],
};

const SUN_THU = [7, 1, 2, 3, 4];
const HOURS: Array<[string, number[], string, string]> = [
  ["st-a", SUN_THU, "09:00", "13:00"],
  ["st-a", SUN_THU, "16:00", "19:00"],
  ["st-b", SUN_THU, "10:00", "15:00"],
  ["st-b", [6], "10:00", "13:00"],
  ["st-c", [7, 1, 2, 3], "09:30", "14:00"],
  ["st-d", [1, 3, 4], "12:00", "18:00"],
  ["st-d", [6], "09:00", "12:00"],
  ["st-e", SUN_THU, "10:00", "14:00"],
  ["st-f", [1, 2, 3, 4], "15:00", "20:00"],
  ["st-g", [7, 2, 4], "09:00", "13:00"],
  ["st-g", [6], "10:00", "14:00"],
  ["st-h", [7, 1, 2, 3], "16:00", "20:00"],
  ["st-i", [6, 7, 1, 2, 3, 4], "09:00", "12:00"],
  ["st-i", [6, 7, 1, 2, 3, 4], "17:00", "20:00"],
];

const minute = (hhmm: string) => {
  const [h, m] = hhmm.split(":").map(Number);
  return h * 60 + m;
};

/** حسابات البداية. كلمات السر الافتراضية للتجربة فقط — غيّرها قبل الإطلاق. */
export const SEED_PASSWORDS = {
  admin: process.env.ADMIN_PASSWORD || "admin123",
  doctor: process.env.DOCTOR_PASSWORD || "doctor123",
  customer: process.env.DEMO_CUSTOMER_PASSWORD || "123456",
};

async function seed(db: Db) {
  const now = Date.now();
  const stmts: InStatement[] = [];
  const profile = (id: string, name: string, role: string, phone: string, email: string | null, hash: string) =>
    stmts.push({
      sql: "INSERT INTO profiles (id, full_name, role, created_at, phone, email, password_hash) VALUES (?, ?, ?, ?, ?, ?, ?)",
      args: [id, name, role, now, phone, email, hash],
    });
  profile("u-ad-1", "خالد السيد", "admin", "0911000000", null, hashPassword(SEED_PASSWORDS.admin));
  profile("u-c-a", "سارة الخطيب", "customer", "0944111222", "sara@example.test", hashPassword(SEED_PASSWORDS.customer));
  profile("u-c-b", "محمد العلي", "customer", "0933555777", "mohammad@example.test", hashPassword(SEED_PASSWORDS.customer));
  const doctorHash = hashPassword(SEED_PASSWORDS.doctor);
  for (const [id, name, phone, title, specialty, clinic] of DOCTORS) {
    const uid = `u-s-${id.slice(3)}`;
    profile(uid, name, "staff", phone, null, doctorHash);
    stmts.push({
      sql: "INSERT INTO staff (id, user_id, is_active, title, specialty, clinic_json) VALUES (?, ?, 1, ?, ?, ?)",
      args: [id, uid, title, specialty, JSON.stringify(clinic)],
    });
  }
  for (const [id, name, desc, price, active] of SERVICES) {
    stmts.push({
      sql: "INSERT INTO services (id, name, description, price_minor, currency_code, is_active) VALUES (?, ?, ?, ?, 'SYP', ?)",
      args: [id, name, desc, price, active ? 1 : 0],
    });
  }
  for (const [st, svs] of Object.entries(LINKS)) {
    for (const sv of svs) stmts.push({ sql: "INSERT INTO staff_services (staff_id, service_id) VALUES (?, ?)", args: [st, sv] });
  }
  let n = 0;
  for (const [st, days, s, e] of HOURS) {
    for (const d of days) {
      stmts.push({
        sql: "INSERT INTO working_hours (id, staff_id, weekday, start_minute, end_minute) VALUES (?, ?, ?, ?, ?)",
        args: [`wh-${String(++n).padStart(3, "0")}`, st, d, minute(s), minute(e)],
      });
    }
  }
  await db.batch(stmts, "write");
}
