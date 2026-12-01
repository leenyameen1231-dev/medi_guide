// كلمات السر: scrypt مع ملح عشوائي. الجلسات: رمز عشوائي يُخزَّن على الجهاز وينتهي بعد 90 يوماً.
import { randomBytes, scryptSync, timingSafeEqual } from "node:crypto";

const SESSION_DAYS = 90;

export function hashPassword(password: string): string {
  const salt = randomBytes(16);
  const hash = scryptSync(password, salt, 32);
  return `scrypt$${salt.toString("hex")}$${hash.toString("hex")}`;
}

export function verifyPassword(password: string, stored: string): boolean {
  const [alg, saltHex, hashHex] = stored.split("$");
  if (alg !== "scrypt" || !saltHex || !hashHex) return false;
  const expected = Buffer.from(hashHex, "hex");
  const actual = scryptSync(password, Buffer.from(saltHex, "hex"), expected.length);
  return timingSafeEqual(actual, expected);
}

export function newToken(): string {
  return randomBytes(32).toString("hex");
}

export const sessionExpiry = (now: number) => now + SESSION_DAYS * 24 * 60 * 60 * 1000;

/** رقم موبايل سوري: 09xxxxxxxx (تُقبل المسافات وصيغة +963). */
export function normalizePhone(raw: string): string | null {
  let p = raw.replace(/[\s-]/g, "").replace(/[٠-٩]/g, (d) => String("٠١٢٣٤٥٦٧٨٩".indexOf(d)));
  if (p.startsWith("+963")) p = "0" + p.slice(4);
  else if (p.startsWith("00963")) p = "0" + p.slice(5);
  return /^09\d{8}$/.test(p) ? p : null;
}
