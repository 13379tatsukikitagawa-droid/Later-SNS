#!/usr/bin/env python3
"""招待ページ(/i/<コード>)の og:image(1200×630)を 作る。出力:src/og_invite.ts(JPEG を base64 で 埋めこむ)と /tmp/og-invite.jpg
使い方:python3 scripts/make-og-invite.py   (Pillow が 要る。日本語の 字は macOS の ヒラギノ角ゴシック W9 を 絵に する)
絵は「いまの 招待の プレビュー」と 同じ 雰囲気:黒地・ライム・チェキ 2枚・「Lattag で友だちに なろう」。顔の 写る 写真・ユーザーの 写真は 使わない(見本の 景色)
"""
import base64, math, os, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO = os.path.dirname(ROOT)
S = 2                                   # 2倍で 描いて 縮める(ふちを なめらかに)
W, H = 1200 * S, 630 * S
LIME = (200, 242, 90); INK = (11, 13, 6); CREAM = (243, 241, 234)
HIRA = "/System/Library/Fonts/ヒラギノ角ゴシック W9.ttc"
HIRA6 = "/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc"
def font(path, size): return ImageFont.truetype(path, int(size * S))
INTER = os.path.join(REPO, "Fonts", "Inter-Black.ttf"); INTER_X = os.path.join(REPO, "Fonts", "Inter-ExtraBold.ttf"); MONO = os.path.join(REPO, "Fonts", "SpaceMono-Bold.ttf")
def photo(name):
    p = os.path.join(REPO, "Media.xcassets", f"SampleScene_{name}.imageset", f"SampleScene_{name}.jpg")
    return Image.open(p).convert("RGB")

# --- 黒地 + うっすら 緑の 光(右下) ---
bg = Image.new("RGB", (W, H), (7, 8, 7))
glow = Image.new("RGB", (W, H), (0, 0, 0)); gd = ImageDraw.Draw(glow)
gd.ellipse((int(W * 0.50), int(H * 0.30), int(W * 1.12), int(H * 1.35)), fill=(24, 70, 20))
glow = glow.filter(ImageFilter.GaussianBlur(120 * S))
bg = ImageChops.add(bg, glow)
d = ImageDraw.Draw(bg)

# --- ロゴ(ライムの 丸 + # + Lattag) ---
cx, cy, r = 80 * S + 24 * S, 84 * S, 24 * S
d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=LIME)
f = font(INTER, 34); d.text((cx, cy + 1 * S), "#", font=f, fill=INK, anchor="mm")
d.text((cx + 40 * S, cy + 1 * S), "Lattag", font=font(INTER_X, 40), fill=(244, 241, 234), anchor="lm")

# --- 見出し ---
d.text((84 * S, 268 * S), "Lattag で友だちに", font=font(HIRA, 54), fill=(244, 241, 234), anchor="ls")
d.text((84 * S, 372 * S), "なろう", font=font(HIRA, 112), fill=LIME, anchor="ls")
d.text((84 * S, 456 * S), "あしたの 9:00、いっしょに ひらく", font=font(HIRA6, 28), fill=(163, 163, 171), anchor="ls")
d.text((84 * S, 560 * S), "LATTAG.APP", font=font(MONO, 22), fill=(102, 102, 110), anchor="ls")

# --- チェキ 1枚(紙 + 写真 + 下の 余白) ---
def cheki(img, w, sealed=False, tape=None):
    pad, bottom = int(w * 0.046), int(w * 0.20)
    pw = w - pad * 2; ph = int(pw * 4 / 3); h = pad + ph + bottom
    card = Image.new("RGBA", (w, h), CREAM + (255,))
    im = img.copy(); ratio = max(pw / im.width, ph / im.height)
    im = im.resize((int(im.width * ratio) + 1, int(im.height * ratio) + 1), Image.LANCZOS)
    im = im.crop(((im.width - pw) // 2, (im.height - ph) // 2, (im.width - pw) // 2 + pw, (im.height - ph) // 2 + ph))
    if sealed:
        im = im.filter(ImageFilter.GaussianBlur(w * 0.05))
        milk = Image.new("RGB", im.size, (225, 221, 211)); im = Image.blend(im, milk, 0.82)
        dd = ImageDraw.Draw(im); lw = int(w * 0.14)       # 鍵(うすい 灰色)
        cxm, cym = im.width // 2, im.height // 2
        dd.rounded_rectangle((cxm - lw // 2, cym - lw // 6, cxm + lw // 2, cym + lw // 2 + lw // 6), radius=lw // 8, fill=(150, 146, 136))
        dd.arc((cxm - lw // 3, cym - lw * 2 // 3, cxm + lw // 3, cym + lw // 4), 180, 360, fill=(150, 146, 136), width=max(3, lw // 9))
    card.paste(im, (pad, pad))
    if tape:
        t = Image.new("RGBA", (int(w * 0.40), int(w * 0.12)), LIME + (238,)); td = ImageDraw.Draw(t)
        td.text((t.width // 2, t.height // 2), tape, font=font(MONO, w / S * 0.075), fill=INK, anchor="mm")
        t = t.rotate(5, expand=True, resample=Image.BICUBIC)
        card.alpha_composite(t, ((w - t.width) // 2, -t.height // 3)) if False else None
        card = Image.alpha_composite(Image.new("RGBA", (w, h + t.height // 2), (0, 0, 0, 0)), _shift(card, t.height // 2))
        card.alpha_composite(t, ((w - t.width) // 2, 0))
    # かど丸
    mask = Image.new("L", card.size, 0); ImageDraw.Draw(mask).rounded_rectangle((0, 0, card.width - 1, card.height - 1), radius=int(w * 0.02), fill=255)
    out = Image.new("RGBA", card.size, (0, 0, 0, 0)); out.paste(card, (0, 0), ImageChops.multiply(mask, card.split()[3]))
    return out
def _shift(img, dy):
    o = Image.new("RGBA", (img.width, img.height + dy), (0, 0, 0, 0)); o.paste(img, (0, dy)); return o
def place(canvas, card, cx, cy, deg):
    c = card.rotate(deg, expand=True, resample=Image.BICUBIC)
    m = 90 * S                                           # 影の ぼかしが 切れない よう 余白を とる(切れると 四角い 線が 出る)
    sh = Image.new("RGBA", (c.width + m * 2, c.height + m * 2), (0, 0, 0, 0)); sh.paste((0, 0, 0, 170), (m, m), c.split()[3]); sh = sh.filter(ImageFilter.GaussianBlur(26 * S))
    canvas.alpha_composite(sh, (int(cx - c.width / 2 + 10 * S - m), int(cy - c.height / 2 + 26 * S - m)))
    canvas.alpha_composite(c, (int(cx - c.width / 2), int(cy - c.height / 2)))

canvas = bg.convert("RGBA")
place(canvas, cheki(photo("b"), 290 * S, sealed=True, tape="9:00"), 815 * S, 335 * S, 8)       # うしろ:封を した チェキ(あした 9:00 に ひらく)
place(canvas, cheki(photo("a"), 290 * S), 1000 * S, 360 * S, -7)                                  # まえ:ひらいた チェキ
# 前の チェキの 手前に ライムの 小さな 点(アクセント)
d2 = ImageDraw.Draw(canvas); d2.ellipse((1100 * S, 96 * S, 1116 * S, 112 * S), fill=LIME)

img = canvas.convert("RGB").resize((1200, 630), Image.LANCZOS)
out = "/tmp/og-invite.jpg"
img.save(out, "JPEG", quality=86, optimize=True, progressive=True)
data = open(out, "rb").read()
print("jpeg bytes:", len(data))
ts = os.path.join(ROOT, "src", "og_invite.ts")
open(ts, "w").write("// 自動生成(scripts/make-og-invite.py)。招待ページの og:image(1200×630 JPEG)。直接 編集しない\nexport const OG_INVITE_JPEG_BASE64 =\n  \"" + base64.b64encode(data).decode() + "\";\n")
print("wrote", ts)
