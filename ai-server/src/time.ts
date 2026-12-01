// توقيت المركز وفق IANA (Asia/Damascus) دون إزاحة ثابتة. التواريخ المحلية بصيغة YYYY-MM-DD.

export const TZ = "Asia/Damascus";
const fmt = new Intl.DateTimeFormat("en-CA", {
  timeZone: TZ,
  year: "numeric",
  month: "2-digit",
  day: "2-digit",
  hour: "2-digit",
  minute: "2-digit",
  hourCycle: "h23",
});

type Parts = { y: number; m: number; d: number; h: number; mi: number };

function parts(ms: number): Parts {
  const p: Record<string, string> = {};
  for (const x of fmt.formatToParts(new Date(ms))) p[x.type] = x.value;
  return { y: +p.year, m: +p.month, d: +p.day, h: +p.hour, mi: +p.minute };
}

const two = (n: number) => String(n).padStart(2, "0");

export function localDateOf(ms: number): string {
  const p = parts(ms);
  return `${p.y}-${two(p.m)}-${two(p.d)}`;
}

export function localMinuteOf(ms: number): number {
  const p = parts(ms);
  return p.h * 60 + p.mi;
}

function parseDate(date: string): [number, number, number] {
  const [y, m, d] = date.split("-").map(Number);
  return [y, m, d];
}

export function isValidDate(date: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return false;
  const [y, m, d] = parseDate(date);
  const t = new Date(Date.UTC(y, m - 1, d));
  return t.getUTCFullYear() === y && t.getUTCMonth() === m - 1 && t.getUTCDate() === d;
}

export function addDays(date: string, n: number): string {
  const [y, m, d] = parseDate(date);
  const t = new Date(Date.UTC(y, m - 1, d + n));
  return `${t.getUTCFullYear()}-${two(t.getUTCMonth() + 1)}-${two(t.getUTCDate())}`;
}

/** ISO: 1 الاثنين … 7 الأحد */
export function weekday(date: string): number {
  const [y, m, d] = parseDate(date);
  const w = new Date(Date.UTC(y, m - 1, d)).getUTCDay();
  return w === 0 ? 7 : w;
}

function offsetAt(ms: number): number {
  const p = parts(ms);
  return Date.UTC(p.y, p.m - 1, p.d, p.h, p.mi) - Math.floor(ms / 60000) * 60000;
}

/** وقت محلي → لحظة UTC (ms)، أو null إن كان الوقت غير موجود (فجوة انتقال زمني). */
export function localToUtc(date: string, minute: number): number | null {
  const [y, m, d] = parseDate(date);
  const h = Math.floor(minute / 60);
  const mi = minute % 60;
  const naive = Date.UTC(y, m - 1, d, h, mi);
  for (const guess of [naive - offsetAt(naive), naive - offsetAt(naive - offsetAt(naive))]) {
    const p = parts(guess);
    if (p.y === y && p.m === m && p.d === d && p.h === h && p.mi === mi) return guess;
  }
  return null;
}

export function startOfDayUtc(date: string): number {
  for (let m = 0; m < 24 * 60; m++) {
    const u = localToUtc(date, m);
    if (u !== null) return u;
  }
  throw new Error(`no valid local time on ${date}`);
}

export const today = (nowMs: number) => localDateOf(nowMs);
