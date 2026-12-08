"""يولّد مخططات المشروع (ERD و Use Case) بصيغة SVG/HTML من بنية قاعدة البيانات الفعلية.
الاستخدام: python tool/diagrams.py <مجلد الإخراج>
ثم تُحوَّل إلى PNG بمتصفح Chrome المثبت (انظر docs/diagrams/README.md).
"""
import html
import math
import os
import sys

NAVY = '#0B1F3A'
NAVY_MID = '#163A63'
GOLD = '#C9A24D'
GOLD_LIGHT = '#F3E7C6'
INK = '#14202F'
MUTED = '#5E6673'
LINE = '#33506F'
FONT = "Tajawal, 'Segoe UI', Tahoma, sans-serif"


def esc(s):
    return html.escape(str(s), quote=True)


# ═══════════════════════════ ERD ═══════════════════════════

# (اسم الجدول، الوصف العربي، [(العمود، النوع، المفتاح)])
TABLES = {
    'profiles': ('المستخدمون', [
        ('id', 'TEXT', 'PK'), ('full_name', 'TEXT', ''), ('role', 'customer|staff|admin', ''),
        ('phone', 'TEXT', 'UQ'), ('email', 'TEXT', ''), ('password_hash', 'TEXT', ''), ('created_at', 'INTEGER', '')]),
    'sessions': ('جلسات الدخول', [
        ('token', 'TEXT', 'PK'), ('profile_id', 'TEXT', 'FK'), ('created_at', 'INTEGER', ''), ('expires_at', 'INTEGER', '')]),
    'notifications': ('التنبيهات', [
        ('id', 'TEXT', 'PK'), ('profile_id', 'TEXT', 'FK'), ('kind', 'TEXT', ''), ('title', 'TEXT', ''),
        ('body', 'TEXT', ''), ('data_json', 'TEXT', ''), ('created_at', 'INTEGER', ''), ('read_at', 'INTEGER', '')]),
    'dependents': ('أفراد العائلة', [
        ('id', 'TEXT', 'PK'), ('owner_id', 'TEXT', 'FK'), ('full_name', 'TEXT', ''), ('relation', 'TEXT', ''),
        ('birth_year', 'INTEGER', ''), ('created_at', 'INTEGER', '')]),
    'waitlist': ('قائمة الانتظار', [
        ('id', 'TEXT', 'PK'), ('customer_id', 'TEXT', 'FK'), ('staff_id', 'TEXT', 'FK'), ('service_id', 'TEXT', 'FK'),
        ('date', 'TEXT', ''), ('created_at', 'INTEGER', ''), ('notified_at', 'INTEGER', '')]),
    'services': ('الخدمات', [
        ('id', 'TEXT', 'PK'), ('name', 'TEXT', ''), ('description', 'TEXT', ''), ('price_minor', 'INTEGER', ''),
        ('currency_code', 'TEXT', ''), ('is_active', 'INTEGER', '')]),
    'staff_services': ('طبيب ↔ خدمة', [
        ('staff_id', 'TEXT', 'PK,FK'), ('service_id', 'TEXT', 'PK,FK')]),
    'bookings': ('الحجوزات', [
        ('id', 'TEXT', 'PK'), ('customer_id', 'TEXT', 'FK'), ('staff_id', 'TEXT', 'FK'), ('service_id', 'TEXT', 'FK'),
        ('dependent_id', 'TEXT', 'FK'), ('patient_name', 'TEXT', ''), ('starts_at', 'INTEGER', ''), ('ends_at', 'INTEGER', ''),
        ('status', 'confirmed|cancelled|completed', ''), ('price_at_booking', 'INTEGER', ''), ('currency_at_booking', 'TEXT', ''),
        ('created_at', 'INTEGER', ''), ('cancelled_by', 'TEXT', 'FK'), ('cancelled_at', 'INTEGER', ''),
        ('cancellation_reason', 'TEXT', ''), ('completed_by', 'TEXT', 'FK'), ('completed_at', 'INTEGER', '')]),
    'staff': ('الأطباء', [
        ('id', 'TEXT', 'PK'), ('user_id', 'TEXT', 'FK,UQ'), ('is_active', 'INTEGER', ''), ('title', 'TEXT', ''),
        ('specialty', 'TEXT', ''), ('clinic_json', 'TEXT', ''), ('bio', 'TEXT', ''), ('experience_years', 'INTEGER', ''),
        ('languages', 'TEXT', ''), ('education', 'TEXT', '')]),
    'working_hours': ('أوقات الدوام', [
        ('id', 'TEXT', 'PK'), ('staff_id', 'TEXT', 'FK'), ('weekday', 'INTEGER 1..7', ''),
        ('start_minute', 'INTEGER', ''), ('end_minute', 'INTEGER', '')]),
    'time_off': ('الإجازات', [
        ('id', 'TEXT', 'PK'), ('staff_id', 'TEXT', 'FK'), ('starts_at', 'INTEGER', ''), ('ends_at', 'INTEGER', ''),
        ('reason', 'TEXT', '')]),
    'reviews': ('التقييمات', [
        ('id', 'TEXT', 'PK'), ('booking_id', 'TEXT', 'FK,UQ'), ('customer_id', 'TEXT', 'FK'), ('staff_id', 'TEXT', 'FK'),
        ('rating', 'INTEGER 1..5', ''), ('comment', 'TEXT', ''), ('created_at', 'INTEGER', '')]),
    'visit_notes': ('السجل الطبي', [
        ('booking_id', 'TEXT', 'PK,FK'), ('staff_id', 'TEXT', 'FK'), ('customer_id', 'TEXT', 'FK'), ('diagnosis', 'TEXT', ''),
        ('prescription', 'TEXT', ''), ('advice', 'TEXT', ''), ('follow_up_days', 'INTEGER', ''), ('updated_at', 'INTEGER', '')]),
}

HEAD = 44
ROW = 23
W = 270

# مواضع الجداول (x, y, عرض)
POS = {
    'sessions': (20, 40, W), 'notifications': (20, 210, W), 'dependents': (20, 470, W),
    'waitlist': (360, 40, W), 'profiles': (360, 290, W),
    'services': (720, 40, W), 'bookings': (705, 290, 300),
    'staff_services': (1090, 70, 300), 'staff': (1090, 290, W),
    'working_hours': (1460, 290, W), 'time_off': (1460, 470, W),
    'reviews': (560, 760, W), 'visit_notes': (870, 760, W),
}


def box(name):
    x, y, w = POS[name]
    h = HEAD + ROW * len(TABLES[name][1]) + 8
    return x, y, w, h


def anchor(name, side, t=0.5):
    """نقطة على حافة الجدول: side ∈ left/right/top/bottom، و t موضع نسبي على الحافة."""
    x, y, w, h = box(name)
    return {
        'left': (x, y + h * t), 'right': (x + w, y + h * t),
        'top': (x + w * t, y), 'bottom': (x + w * t, y + h),
    }[side]


# (من، إلى، تعدد الطرف الأول، تعدد الطرف الثاني، نقاط المسار)
# المسار: قائمة نقاط (x, y)؛ أول نقطة على الجدول الأول وآخرها على الثاني.
def rels():
    pb = box('profiles')
    sb = box('staff')
    return [
        ('profiles', 'sessions', '1', 'N', [anchor('sessions', 'right', 0.5), (330, anchor('sessions', 'right', 0.5)[1]),
                                           (330, pb[1] + 30), (pb[0], pb[1] + 30)]),
        ('profiles', 'notifications', '1', 'N', [anchor('notifications', 'right', 0.45), (310, anchor('notifications', 'right', 0.45)[1]),
                                                (310, pb[1] + 80), (pb[0], pb[1] + 80)]),
        ('profiles', 'dependents', '1', 'N', [anchor('dependents', 'right', 0.3), (320, anchor('dependents', 'right', 0.3)[1]),
                                             (320, pb[1] + 140), (pb[0], pb[1] + 140)]),
        ('profiles', 'waitlist', '1', 'N', [anchor('waitlist', 'bottom', 0.5), anchor('profiles', 'top', 0.5)]),
        ('profiles', 'bookings', '1', 'N', [anchor('profiles', 'right', 0.55), (box('bookings')[0], anchor('profiles', 'right', 0.55)[1])]),
        ('dependents', 'bookings', '0..1', 'N', [anchor('dependents', 'bottom', 0.5), (155, 700), (680, 700), (680, 660),
                                               (box('bookings')[0], 660)]),
        ('services', 'waitlist', '1', 'N', [anchor('waitlist', 'right', 0.4), (box('services')[0], anchor('waitlist', 'right', 0.4)[1])]),
        ('services', 'bookings', '1', 'N', [anchor('services', 'bottom', 0.5), (anchor('services', 'bottom', 0.5)[0], box('bookings')[1])]),
        ('services', 'staff_services', '1', 'N', [anchor('services', 'right', 0.45), (box('staff_services')[0], anchor('services', 'right', 0.45)[1])]),
        ('staff', 'staff_services', '1', 'N', [anchor('staff_services', 'bottom', 0.5), anchor('staff', 'top', 0.5)]),
        ('staff', 'bookings', '1', 'N', [anchor('staff', 'left', 0.45), (box('bookings')[0] + box('bookings')[2], anchor('staff', 'left', 0.45)[1])]),
        ('staff', 'working_hours', '1', 'N', [anchor('staff', 'right', 0.42), (box('working_hours')[0], anchor('staff', 'right', 0.42)[1])]),
        ('staff', 'time_off', '1', 'N', [anchor('staff', 'right', 0.85), (box('time_off')[0], anchor('staff', 'right', 0.85)[1])]),
        ('staff', 'waitlist', '1', 'N', [anchor('waitlist', 'top', 0.5), (anchor('waitlist', 'top', 0.5)[0], 18), (1420, 18),
                                        (1420, sb[1] + 60), (sb[0] + sb[2], sb[1] + 60)]),
        ('profiles', 'staff', '1', '0..1', [anchor('profiles', 'bottom', 0.3), (anchor('profiles', 'bottom', 0.3)[0], 1080),
                                          (1225, 1080), anchor('staff', 'bottom', 0.5)]),
        ('bookings', 'reviews', '1', '0..1', [(695, box('bookings')[1] + box('bookings')[3]), (695, box('reviews')[1])]),
        ('bookings', 'visit_notes', '1', '0..1', [(990, box('bookings')[1] + box('bookings')[3]), (990, box('visit_notes')[1])]),
    ]


def card_label(pt, toward, text):
    """يضع نص التعدد بجانب طرف الخط، مزاحاً قليلاً عن الخط."""
    (x, y), (tx, ty) = pt, toward
    dx, dy = tx - x, ty - y
    d = math.hypot(dx, dy) or 1
    ux, uy = dx / d, dy / d
    px, py = x + ux * 16 - uy * 12, y + uy * 16 + ux * 12
    return (f'<text x="{px:.0f}" y="{py + 5:.0f}" font-size="15" font-weight="800" fill="{GOLD}" '
            f'text-anchor="middle" font-family="Consolas, monospace" unicode-bidi="plaintext">{esc(text)}</text>')


def erd_svg():
    width, height = 1750, 1120
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
           f'<rect width="100%" height="100%" fill="#FFFFFF"/>']
    # الخطوط أولاً (تحت الجداول)، مع هالة بيضاء لتوضيح التقاطعات
    for a, b, ca, cb, pts in rels():
        d = ' '.join(f'{"M" if i == 0 else "L"}{x:.0f},{y:.0f}' for i, (x, y) in enumerate(pts))
        out.append(f'<path d="{d}" fill="none" stroke="#FFFFFF" stroke-width="7"/>')
        out.append(f'<path d="{d}" fill="none" stroke="{LINE}" stroke-width="2"/>')
        first_is_b = pts[0] is not None and _near(pts[0], b)
        start_card, end_card = (cb, ca) if first_is_b else (ca, cb)
        out.append(card_label(pts[0], pts[1], start_card))
        out.append(card_label(pts[-1], pts[-2], end_card))
        for (x, y) in (pts[0], pts[-1]):
            out.append(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="3.5" fill="{LINE}"/>')
    for name, (title, cols) in TABLES.items():
        x, y, w, h = box(name)
        out.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="10" fill="#FFFFFF" stroke="{NAVY}" stroke-width="2"/>')
        out.append(f'<path d="M{x},{y + HEAD} L{x},{y + 10} Q{x},{y} {x + 10},{y} L{x + w - 10},{y} Q{x + w},{y} {x + w},{y + 10} '
                   f'L{x + w},{y + HEAD} Z" fill="{NAVY}"/>')
        out.append(f'<text x="{x + 12}" y="{y + 28}" font-size="16" font-weight="800" fill="#FFFFFF" '
                   f'font-family="Consolas, monospace">{esc(name)}</text>')
        out.append(f'<text x="{x + w - 12}" y="{y + 28}" font-size="14" fill="{GOLD_LIGHT}" text-anchor="end" '
                   f'font-family="{FONT}">{esc(title)}</text>')
        for i, (col, typ, key) in enumerate(cols):
            ry = y + HEAD + ROW * i + 18
            if i % 2 == 1:
                out.append(f'<rect x="{x + 1}" y="{ry - 16}" width="{w - 2}" height="{ROW}" fill="#F6F3EC"/>')
            color = GOLD if 'PK' in key else (NAVY_MID if 'FK' in key else INK)
            weight = '800' if 'PK' in key else ('700' if 'FK' in key else '500')
            out.append(f'<text x="{x + 12}" y="{ry}" font-size="13.5" font-weight="{weight}" fill="{color}" '
                       f'font-family="Consolas, monospace">{esc(col)}</text>')
            out.append(f'<text x="{x + w - 12}" y="{ry}" font-size="11.5" fill="{MUTED}" text-anchor="end" '
                       f'font-family="Consolas, monospace">{esc((key + " ") if key else "")}{esc(typ)}</text>')
    # مفتاح الرموز
    lx, ly = 1460, 700
    out.append(f'<rect x="{lx}" y="{ly}" width="270" height="140" rx="10" fill="#FBFAF6" stroke="#E7E1D3"/>')
    legend = [(GOLD, 'PK — مفتاح أساسي'), (NAVY_MID, 'FK — مفتاح أجنبي'), (INK, 'UQ — قيمة فريدة'),
              (GOLD, '1 / N / 0..1 — تعدد العلاقة')]
    for i, (c, t) in enumerate(legend):
        out.append(f'<text x="{lx + 255}" y="{ly + 32 + i * 28}" font-size="14" fill="{c}" text-anchor="end" '
                   f'font-weight="700" font-family="{FONT}">{esc(t)}</text>')
    out.append(f'<text x="{width - 20}" y="{height - 16}" font-size="13" fill="{MUTED}" text-anchor="end" '
               f'font-family="{FONT}">Med Guide — مخطط الكيانات والعلاقات (ERD) — قاعدة بيانات السيرفر</text>')
    out.append('</svg>')
    return '\n'.join(out), width, height


def _near(pt, name):
    x, y, w, h = box(name)
    px, py = pt
    return x - 1 <= px <= x + w + 1 and y - 1 <= py <= y + h + 1


# ═══════════════════════════ Use Case ═══════════════════════════

def actor(x, y, label, sub=None, color=NAVY):
    s = [f'<g stroke="{color}" stroke-width="3" fill="none" stroke-linecap="round">',
         f'<circle cx="{x}" cy="{y - 48}" r="16" fill="#FFFFFF"/>',
         f'<line x1="{x}" y1="{y - 32}" x2="{x}" y2="{y + 8}"/>',
         f'<line x1="{x - 26}" y1="{y - 18}" x2="{x + 26}" y2="{y - 18}"/>',
         f'<line x1="{x}" y1="{y + 8}" x2="{x - 20}" y2="{y + 42}"/>',
         f'<line x1="{x}" y1="{y + 8}" x2="{x + 20}" y2="{y + 42}"/>',
         '</g>',
         f'<text x="{x}" y="{y + 70}" font-size="18" font-weight="800" fill="{color}" text-anchor="middle" '
         f'font-family="{FONT}">{esc(label)}</text>']
    if sub:
        s.append(f'<text x="{x}" y="{y + 92}" font-size="13" fill="{MUTED}" text-anchor="middle" font-family="{FONT}">{esc(sub)}</text>')
    return '\n'.join(s)


RX, RY = 150, 28


def ellipse(x, y, label, highlight=False):
    fill = GOLD_LIGHT if highlight else '#FFFFFF'
    return (f'<ellipse cx="{x}" cy="{y}" rx="{RX}" ry="{RY}" fill="{fill}" stroke="{NAVY_MID}" stroke-width="2"/>'
            f'<text x="{x}" y="{y + 6}" font-size="15.5" font-weight="700" fill="{INK}" text-anchor="middle" '
            f'font-family="{FONT}">{esc(label)}</text>')


def edge_point(cx, cy, tx, ty):
    """نقطة تقاطع الخط من مركز القطع الناقص نحو (tx,ty) مع محيطه."""
    dx, dy = tx - cx, ty - cy
    if dx == 0 and dy == 0:
        return cx, cy
    t = 1 / math.sqrt((dx / RX) ** 2 + (dy / RY) ** 2)
    return cx + dx * t, cy + dy * t


def assoc(ax, ay, ex, ey):
    # يصل الخط إلى طرف القطع الناقص المواجه للممثل، فلا يمر فوق حالات أخرى
    px, py = (ex - RX, ey) if ax < ex else (ex + RX, ey)
    return f'<line x1="{ax}" y1="{ay - 18}" x2="{px:.0f}" y2="{py:.0f}" stroke="{LINE}" stroke-width="1.8"/>'


def dashed(src, dst, label):
    """«include» من src إلى dst، أو «extend» من src إلى dst (السهم نحو dst)."""
    (sx, sy), (dx, dy) = src, dst
    x1, y1 = edge_point(sx, sy, dx, dy)
    x2, y2 = edge_point(dx, dy, sx, sy)
    mx, my = (x1 + x2) / 2, (y1 + y2) / 2
    return (f'<line x1="{x1:.0f}" y1="{y1:.0f}" x2="{x2:.0f}" y2="{y2:.0f}" stroke="{GOLD}" stroke-width="2" '
            f'stroke-dasharray="7 5" marker-end="url(#open)"/>'
            f'<rect x="{mx - 42:.0f}" y="{my - 14:.0f}" width="84" height="22" rx="6" fill="#FFFFFF"/>'
            f'<text x="{mx:.0f}" y="{my + 3:.0f}" font-size="13" font-weight="700" fill="{GOLD}" text-anchor="middle" '
            f'font-family="Consolas, monospace">«{label}»</text>')


DEFS = (f'<defs><marker id="open" viewBox="0 0 12 12" refX="11" refY="6" markerWidth="12" markerHeight="12" orient="auto">'
        f'<path d="M1,1 L11,6 L1,11" fill="none" stroke="{GOLD}" stroke-width="1.8"/></marker>'
        f'<marker id="tri" viewBox="0 0 16 16" refX="15" refY="8" markerWidth="18" markerHeight="18" orient="auto">'
        f'<path d="M1,1 L15,8 L1,15 Z" fill="#FFFFFF" stroke="{NAVY}" stroke-width="1.6"/></marker></defs>')


def frame(width, height, x0, y0, x1, y1, title):
    return [f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
            DEFS, '<rect width="100%" height="100%" fill="#FFFFFF"/>',
            f'<rect x="{x0}" y="{y0}" width="{x1 - x0}" height="{y1 - y0}" rx="18" fill="#FBFAF6" stroke="{NAVY}" stroke-width="2.5"/>',
            f'<text x="{(x0 + x1) / 2}" y="{y0 + 34}" font-size="20" font-weight="800" fill="{NAVY}" text-anchor="middle" '
            f'font-family="{FONT}">{esc(title)}</text>']


def usecase_patient():
    width, height = 1560, 1270
    out = frame(width, height, 330, 40, 1260, 1230, 'نظام Med Guide — المريض والزائر')
    A, B = 640, 1060
    guest_uc = [('تسجيل الدخول', 120), ('إنشاء حساب', 190), ('تصفح الخدمات والأطباء', 260),
                ('عرض صفحة الطبيب', 330), ('خريطة العيادات', 400), ('تحليل الأعراض بالذكاء الاصطناعي', 470)]
    patient_uc = [('حجز موعد', 620), ('عرض مواعيدي', 690), ('إلغاء موعد', 760), ('عرض تذكرة الدخول QR', 830),
                  ('تقييم الزيارة', 900), ('عرض ملاحظات الطبيب', 970), ('إدارة أفراد العائلة', 1040),
                  ('استلام التنبيهات والتذكيرات', 1110), ('إضافة طبيب للمفضلة', 1180)]
    gx, gy = 140, 260
    px, py = 140, 860
    cx, cy = 1420, 470
    for _, y in guest_uc:
        out.append(assoc(gx, gy, A, y))
    for _, y in patient_uc:
        out.append(assoc(px, py, A, y))
    out.append(assoc(cx, cy, A, 470))
    # التعميم: المريض نوع من الزائر (يرث حالاته)
    out.append(f'<line x1="{px}" y1="{py - 66}" x2="{gx}" y2="{gy + 104}" stroke="{NAVY}" stroke-width="2" marker-end="url(#tri)"/>')
    for t, y in guest_uc:
        out.append(ellipse(A, y, t, highlight=(y == 470)))
    for t, y in patient_uc:
        out.append(ellipse(A, y, t, highlight=(y == 620)))
    inc_avail = (B, 600)
    ext_family = (B, 690)
    ext_wait = (B, 780)
    rec = (B, 560 - 30)
    out.append(ellipse(*rec, 'ترشيح الطبيب الأنسب والأقرب'))
    out.append(ellipse(*inc_avail, 'عرض المواعيد المتاحة'))
    out.append(ellipse(*ext_family, 'الحجز لفرد من العائلة'))
    out.append(ellipse(*ext_wait, 'الانضمام لقائمة الانتظار'))
    out.append(dashed((A, 470), rec, 'include'))
    out.append(dashed((A, 620), inc_avail, 'include'))
    out.append(dashed(ext_family, (A, 620), 'extend'))
    out.append(dashed(ext_wait, (A, 620), 'extend'))
    out.append(actor(gx, gy, 'الزائر', 'دون حساب'))
    out.append(actor(px, py, 'المريض', 'مراجع مسجّل'))
    out.append(actor(cx, cy, 'Claude AI', 'نظام خارجي', color=NAVY_MID))
    out.append(f'<text x="{(px + gx) / 2 + 14}" y="{(py + gy) / 2 + 10}" font-size="13" fill="{MUTED}" '
               f'font-family="{FONT}">يرث حالات الزائر</text>')
    out.append('</svg>')
    return '\n'.join(out), width, height


def usecase_staff():
    width, height = 1560, 840
    out = frame(width, height, 330, 40, 1230, 800, 'نظام Med Guide — الطبيب والمدير')
    login = (780, 120)
    A, B = 560, 1000
    doc_uc = [('عرض جدول مواعيدي', 290), ('إكمال الموعد', 370), ('كتابة ملاحظات الزيارة', 450),
              ('تعديل ملفي التعريفي', 530), ('استلام التنبيهات', 610)]
    adm_uc = [('عرض لوحة الإحصاءات', 290), ('إدارة الخدمات والأسعار', 370), ('إدارة الأطباء وملفاتهم', 450),
              ('إدارة الدوام والإجازات', 530), ('إدارة كل الحجوزات', 610), ('إكمال الموعد نيابة عن الطبيب', 690)]
    dx, dy = 140, 400
    ax, ay = 1400, 330
    out.append(assoc(dx, dy, *login))
    out.append(assoc(ax, ay, *login))
    for _, y in doc_uc:
        out.append(assoc(dx, dy, A, y))
    for _, y in adm_uc:
        out.append(assoc(ax, ay, B, y))
    out.append(ellipse(*login, 'تسجيل الدخول', highlight=True))
    for t, y in doc_uc:
        out.append(ellipse(A, y, t))
    for t, y in adm_uc:
        out.append(ellipse(B, y, t))
    cancel = (A, 700)
    out.append(ellipse(*cancel, 'إلغاء إداري بسبب إلزامي'))
    out.append(dashed(cancel, (B, 610), 'extend'))
    out.append(actor(dx, dy, 'الطبيب'))
    out.append(actor(ax, ay, 'المدير', 'إدارة المركز'))
    out.append('</svg>')
    return '\n'.join(out), width, height


PAGE = """<!doctype html><html lang="ar" dir="ltr"><head><meta charset="utf-8"><title>{title}</title>
<style>
@font-face {{ font-family: Tajawal; src: url('{font}') format('truetype'); font-weight: 400 900; }}
html, body {{ margin: 0; padding: 0; background: #FFFFFF; }}
svg {{ display: block; direction: ltr; unicode-bidi: isolate; }}
</style></head><body>{svg}</body></html>"""


def main(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    font = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', 'assets', 'fonts', 'Tajawal-Bold.ttf'))
    font_url = 'file:///' + font.replace('\\', '/')
    sizes = {}
    for name, fn, title in [('erd', erd_svg, 'ERD'), ('use_case_patient', usecase_patient, 'Use Case — Patient'),
                            ('use_case_staff', usecase_staff, 'Use Case — Staff')]:
        svg, w, h = fn()
        open(os.path.join(out_dir, f'{name}.svg'), 'w', encoding='utf-8').write(svg)
        open(os.path.join(out_dir, f'{name}.html'), 'w', encoding='utf-8').write(PAGE.format(title=title, font=font_url, svg=svg))
        sizes[name] = (w, h)
    for k, (w, h) in sizes.items():
        print(k, w, h)


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else 'docs/diagrams')
