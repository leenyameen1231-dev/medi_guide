"""يرسم أيقونة Med Guide برمجياً: سماعة طبية ذهبية مع صليب طبي على خلفية كحلية.
الاستخدام: python tool/make_icon.py  ← يكتب assets/icon/*.png
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

S = 1024
NAVY_TOP = (22, 58, 99)
NAVY_BOTTOM = (6, 15, 30)
GOLD_LIGHT = (233, 211, 154)
GOLD = (201, 162, 77)
GOLD_DEEP = (156, 122, 44)
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'icon')


def gradient(size, top, bottom):
    img = Image.new('RGB', (size, size), top)
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = min(1.0, max(0.0, (x * 0.35 + y * 0.65) / size))
            px[x, y] = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return img


def gold_fill(size):
    return gradient(size, GOLD_LIGHT, GOLD_DEEP)


def draw_symbol(size, scale=1.0):
    """طبقة شفافة فيها السماعة والصليب بالذهبي، متمركزة."""
    mask = Image.new('L', (size, size), 0)
    d = ImageDraw.Draw(mask)
    c = size / 2
    k = size / 1024 * scale

    def P(x, y):  # إحداثيات منسوبة لمركز اللوحة 1024
        return (c + (x - 512) * k, c + (y - 512) * k)

    w = int(46 * k)
    # أنابيب السماعة: قوس على شكل U
    left_top, right_top = P(330, 230), P(560, 230)
    d.line([P(330, 230), P(330, 470)], fill=255, width=w)
    d.line([P(560, 230), P(560, 470)], fill=255, width=w)
    box = [P(330, 355)[0], P(330, 355)[1], P(560, 585)[0], P(560, 585)[1]]
    d.arc(box, start=0, end=180, fill=255, width=w)
    # سدادات الأذن
    for (x, y) in [left_top, right_top]:
        r = 34 * k
        d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    # الأنبوب النازل إلى الصدرية
    d.line([P(445, 585), P(445, 690)], fill=255, width=w)
    pts = [P(445 + 160 * (1 - math.cos(a)), 690 + 110 * math.sin(a)) for a in [i * math.pi / 40 for i in range(0, 41)]]
    d.line(pts, fill=255, width=w, joint='curve')
    # وصلات ناعمة بين الأجزاء المستقيمة والمنحنية
    for (x, y) in [P(330, 470), P(560, 470), P(445, 585), P(445, 690)]:
        rr = w / 2
        d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=255)
    # رأس السماعة (دائرة) عند نهاية الأنبوب
    hx, hy = P(765, 690)
    R = 92 * k
    d.ellipse([hx - R, hy - R, hx + R, hy + R], fill=255)
    r2 = 54 * k
    d.ellipse([hx - r2, hy - r2, hx + r2, hy + r2], fill=0)
    # صليب طبي داخل الرأس
    a, b = 30 * k, 10 * k
    d.rectangle([hx - b, hy - a, hx + b, hy + a], fill=255)
    d.rectangle([hx - a, hy - b, hx + a, hy + b], fill=255)
    return mask


def compose(size, symbol_scale, rounded):
    bg = gradient(size, NAVY_TOP, NAVY_BOTTOM)
    mask = draw_symbol(size, symbol_scale)
    shadow = mask.filter(ImageFilter.GaussianBlur(size / 90))
    shadow_layer = Image.new('RGB', (size, size), (0, 0, 0))
    bg = Image.composite(shadow_layer, bg, shadow.point(lambda v: int(v * 0.45)))
    bg = Image.composite(gold_fill(size), bg, mask)
    if rounded:
        m = Image.new('L', (size, size), 0)
        ImageDraw.Draw(m).rounded_rectangle([0, 0, size - 1, size - 1], radius=int(size * 0.22), fill=255)
        ring = Image.new('L', (size, size), 0)
        ImageDraw.Draw(ring).rounded_rectangle(
            [size * 0.02, size * 0.02, size * 0.98, size * 0.98], radius=int(size * 0.2), outline=255, width=int(size * 0.012)
        )
        bg = Image.composite(gold_fill(size), bg, ring)
        out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
        out.paste(bg, (0, 0), m)
        return out
    return bg.convert('RGBA')


def foreground(size):
    """طبقة أمامية للأيقونة التكيفية في أندرويد (رمز ذهبي على شفاف، داخل المنطقة الآمنة)."""
    mask = draw_symbol(size, 0.62)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.paste(gold_fill(size), (0, 0), mask)
    return out


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    compose(S, 1.0, rounded=False).save(os.path.join(OUT, 'icon.png'))
    compose(S, 1.0, rounded=True).save(os.path.join(OUT, 'icon_rounded.png'))
    foreground(S).save(os.path.join(OUT, 'icon_foreground.png'))
    print('written to', os.path.abspath(OUT))
