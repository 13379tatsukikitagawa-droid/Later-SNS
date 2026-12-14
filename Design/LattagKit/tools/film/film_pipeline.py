"""Lattag の フィルムの 質感(v107 ・ 写真は cheki_v3)── LUT と 見本を 作る スクリプト
   実機(Core Image)と 同じ 順番で 処理する。ここの 数字が 正解。

   写真(チェキ):  縮小 1440 → 解像感を 落とす → レンズの ぼかし + ふわっと → にじみ(スクリーン) → LUT(色) → ビネット → 粒子 → JPEG
   動画(iPhone 8):LUT(色) → うすい シャープ → 粒子(こまごとに ずらす) → H.264 1080p30

   使い方: python3 film_pipeline.py <出力フォルダ> [写真...]
"""
import sys, os, struct
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

N = 33  # LUT の 大きさ(33×33×33)

def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def rgb2hsv(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx = a.max(-1); mn = a.min(-1); d = mx - mn
    h = np.zeros_like(mx); m = d > 1e-6
    rc = (mx == r) & m; gc = (mx == g) & m & ~rc; bc = m & ~rc & ~gc
    h[rc] = ((g - b)[rc] / d[rc]) % 6; h[gc] = (b - r)[gc] / d[gc] + 2; h[bc] = (r - g)[bc] / d[bc] + 4
    return h * 60.0, np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0), mx

def hsv2rgb(h, s, v):
    h = (h % 360) / 60.0; i = np.floor(h).astype(int) % 6; f = h - np.floor(h)
    p = v * (1 - s); q = v * (1 - f * s); t = v * (1 - (1 - f) * s)
    out = np.zeros(h.shape + (3,), np.float32)
    for k, (a, b, c) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        m = i == k; out[m, 0] = a[m]; out[m, 1] = b[m]; out[m, 2] = c[m]
    return out

# ---------------- 色だけの 変換(LUT に 焼く) ----------------
# cheki_v3(2026-12):本物の Instax の プリント(スキャン / 黒い 台の 上の 写真)に 合わせた。
#   黒 = 0 に しない(青緑に 浮く 30,37,42)・ 白 = 255 に しない(クリーム 251,245,231)
#   まん中は ふわっと 明るい(+0.25EV)・ コントラストは ひくめ(まん中の 傾き 約 0.95)・ 白は やわらかく 肩で とまる
#   彩度は 全体 0.90 倍、緑 0.70 倍 ・ 黄 0.78 倍(黄緑に 寄せない → 青みの 緑へ)・ 肌は ほぼ そのまま で 明るく 暖かく
BLACK = np.array([0.118, 0.146, 0.165])
WHITE = np.array([0.985, 0.962, 0.905])

def hue_w(h, c, w):
    d = ((h - c + 180) % 360) - 180
    return np.exp(-(d / w) ** 2)

def cheki_color(a):
    """Instax(mini / square)の プリント 風。やわらかい ・ ひくい コントラスト ・ 浮いた 青緑の 黒 ・ クリームの 白 ・ ひかえめな 彩度"""
    a = np.clip(a, 0, 1).astype(np.float32)
    h, s, v = rgb2hsv(a)
    gm = hue_w(h, 110, 45); ym = hue_w(h, 58, 16); sk = hue_w(h, 25, 18); bm = hue_w(h, 215, 40)
    sat = 0.90 - 0.20 * gm - 0.12 * ym + 0.04 * sk - 0.04 * bm                       # 緑 ・ 黄は 強く 落とす ・ 肌は 少し だけ
    h = h + 16 * gm * (1 - ym) - 4 * ym                                                # 黄緑 → 青みの 緑 ・ 黄 → 少し 橙
    a = hsv2rgb(h, np.clip(s * sat, 0, 1), v)
    a = np.clip(a, 0, 1) ** 0.88                                                       # 少し 明るく(ややオーバー)
    k = 0.40
    t = a * (1 - k) + k * (3 * a * a - 2 * a ** 3)                                     # やさしい S字(はしは ねる)
    t = np.where(t > .78, .78 + (t - .78) * (1 - .45 * smoothstep(.78, 1.0, t)), t)    # 白の 肩(クリーム色に ふわっと とぶ)
    t = np.clip(t / (0.78 + 0.22 * 0.55), 0, 1)
    out = BLACK + t * (WHITE - BLACK)                                                  # 黒 = 青緑に 浮く ・ 白 = クリーム
    lum = out.mean(-1, keepdims=True)
    sh = 1 - smoothstep(0.12, 0.48, lum); mid = 4 * lum * (1 - lum); hi = smoothstep(0.55, 0.95, lum)
    out = out + sh * np.array([-0.014, 0.004, 0.016]) + mid * np.array([0.010, -0.010, 0.002]) + hi * np.array([0.010, 0.004, -0.012])  # 影 = 青緑 ・ 中間 = ほんのり マゼンタ ・ 白 = 暖色
    return np.clip(out, 0, 1)

def retro8_color(a):
    """iPhone 8(2017)の 動画 風。HDR 動画 なし → 明るい所は ストンと とぶ ・ 影は 締まる ・ 少し 暖かい ・ 色は はっきり"""
    a = np.clip(a, 0, 1).copy()
    a[..., 0] *= 1.035; a[..., 2] *= 0.955                                              # 白の バランス 少し 暖かく
    a = np.clip(a, 0, 1)
    x = a
    x = np.clip((x - 0.025) / (1 - 0.025), 0, 1)                                         # 黒を 締める(浮かせない)
    x = x + 0.10 * np.sin(np.pi * (x - 0.5)) * (0.5 - np.abs(x - 0.5)) * 2              # S字(中間の コントラスト)
    x = np.where(x > 0.90, 0.90 + (x - 0.90) * 1.6, x)                                   # 明るい所は 早く とぶ(HDR なし)
    a = np.clip(x, 0, 1)
    h, s, v = rgb2hsv(a)
    gm = np.exp(-((h - 120) / 40) ** 2); rm = np.exp(-((((h + 180) % 360) - 180 - 10) / 28) ** 2); bm = np.exp(-((h - 215) / 30) ** 2)
    h = h - 4.0 * gm
    s = np.clip(s * 1.08 * (1 + .06 * rm) * (1 + .05 * bm), 0, 1)
    return np.clip(hsv2rgb(h, s, v), 0, 1)

def make_lut(fn):
    g = np.linspace(0, 1, N, dtype=np.float32)
    b, gg, r = np.meshgrid(g, g, g, indexing='ij')   # CIColorCube の 順番:r が いちばん 速く 変わる
    rgb = np.stack([r, gg, b], -1).reshape(-1, 1, 3)
    out = fn(rgb).reshape(-1, 3).astype(np.float32)
    return out

def save_lut(out, base, title):
    rgba = np.concatenate([out, np.ones((out.shape[0], 1), np.float32)], 1)
    rgba.astype('<f4').tofile(base + '.bin')                      # CIColorCube の cubeData(float32 RGBA ・ 33^3)
    with open(base + '.cube', 'w') as f:
        f.write(f'TITLE "{title}"\nLUT_3D_SIZE {N}\nDOMAIN_MIN 0 0 0\nDOMAIN_MAX 1 1 1\n')
        for v in out: f.write(f'{v[0]:.6f} {v[1]:.6f} {v[2]:.6f}\n')

def apply_lut(a, lut):
    """3次元 補間(CIColorCube と 同じ)"""
    L = lut.reshape(N, N, N, 3)  # [b][g][r]
    p = np.clip(a, 0, 1) * (N - 1)
    coords = [p[..., 2].ravel(), p[..., 1].ravel(), p[..., 0].ravel()]
    out = np.stack([map_coordinates(L[..., c], coords, order=1, mode='nearest') for c in range(3)], -1)
    return out.reshape(a.shape)

# ---------------- 粒子の タイル(1回 だけ 作って アプリに 入れる) ----------------
def make_grain(path, size=512, seed=7):
    rng = np.random.default_rng(seed)
    n = gaussian_filter(rng.standard_normal((size, size)).astype(np.float32), 0.6, mode='wrap')
    n = n / (n.std() + 1e-6)
    img = np.clip(0.5 + n * 0.18, 0, 1)                            # まん中 0.5(ソフトライトで 何も 変わらない 灰色)
    Image.fromarray((img * 255 + .5).astype(np.uint8), 'L').save(path)
    return img

def soft_light(base, blend):
    # CISoftLightBlendMode と 同じ 式(W3C)
    d = np.where(base <= .25, ((16 * base - 12) * base + 4) * base, np.sqrt(base))
    return np.where(blend <= .5, base - (1 - 2 * blend) * base * (1 - base), base + (2 * blend - 1) * (d - base))

# ---------------- 写真:チェキ(実機と 同じ 順番) ----------------
P = dict(long_edge=1440, soften=0.70, lens_blur=0.7, diffuse_sigma=5.0, diffuse_mix=0.16,
         bloom_sigma=16.0, bloom_intensity=0.30, vig_intensity=0.20, vig_radius=1.20, vig_cx=0.52, vig_cy=0.47, grain_alpha=0.14)
BLOOM_PTS = [(0, 0), (0.55, 0), (0.72, 0.18), (0.88, 0.62), (1, 1)]   # CIToneCurve の 5点(明るい 所 だけ のこす)
BLOOM_TINT = np.array([1.0, 0.93, 0.80])                              # にじみは 暖かい 色

def vignette(W, H):
    """少し ずれた ・ うすい ビネット(フラッシュの 光の むら)。上 = 0 行目"""
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    d = np.sqrt(((xx / W - P['vig_cx']) / 0.5) ** 2 + ((yy / H - P['vig_cy']) / 0.5) ** 2) / np.sqrt(2)
    return 1 - P['vig_intensity'] * smoothstep(0.30, P['vig_radius'], d) ** 1.5

def cheki_photo(img, lut, grain, seed=1):
    from scipy.interpolate import CubicSpline
    w0, h0 = img.size
    s = P['long_edge'] / max(w0, h0)
    W, H = max(1, round(w0 * s)), max(1, round(h0 * s))
    k = W / 1440
    blur = lambda x, sg: np.stack([gaussian_filter(x[..., c], sg * k) for c in range(3)], -1)
    # 1) 縮小 → 解像感を 落とす(チェキは 約 8本/mm ・ 長辺 1440 でも 実質 1000px ほど)
    lo = img.resize((round(W * P['soften']), round(H * P['soften'])), Image.LANCZOS).resize((W, H), Image.BICUBIC)
    a = np.asarray(lo).astype(np.float32) / 255
    # 2) プラスチックの レンズ(うすい ぼかし)+ ふわっと(全体に うすく にじむ = シャープに しない)
    a = blur(a, P['lens_blur'])
    a = a * (1 - P['diffuse_mix']) + blur(a, P['diffuse_sigma']) * P['diffuse_mix']
    # 3) にじみ(ハレーション):明るい 所 だけを 暖かい 色で スクリーン(白を こえない)
    cs = CubicSpline([p[0] for p in BLOOM_PTS], [p[1] for p in BLOOM_PTS], bc_type='natural')
    hi = np.clip(cs(blur(a, P['bloom_sigma'])), 0, 1) * P['bloom_intensity'] * BLOOM_TINT
    a = 1 - (1 - a) * (1 - hi)
    # 4) 色(LUT)── にじみの あとに 通すので、白は クリームで とまる
    a = apply_lut(np.clip(a, 0, 1), lut)
    # 5) ビネット(うすく ・ 少し ずらす)
    a = a * vignette(W, H)[..., None]
    # 6) 粒子(こまかく うすく。ソフトライトなので まん中の 明るさで いちばん 出る)
    rng = np.random.default_rng(seed); ox, oy = rng.integers(0, grain.shape[0], 2)
    g = np.tile(np.roll(np.roll(grain, ox, 1), oy, 0), (H // grain.shape[0] + 1, W // grain.shape[1] + 1))[:H, :W]
    g = 0.5 + (g - 0.5) * P['grain_alpha']
    a = soft_light(np.clip(a, 0, 1), g[..., None])
    return Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8))

# ---------------- 動画の 1こま:iPhone 8 風 ----------------
V = dict(sharp=0.35, grain_alpha=0.30)
def retro8_frame(img, lut, grain, frame=0):
    a = np.asarray(img.convert('RGB')).astype(np.float32) / 255
    a = apply_lut(a, lut)
    # うすい シャープ(CISharpenLuminance ・ 古い 処理の 少し かたい 輪郭)
    y = a.mean(-1); bl = gaussian_filter(y, 1.2)
    a = np.clip(a + V['sharp'] * (y - bl)[..., None], 0, 1)
    H, W = y.shape; rng = np.random.default_rng(frame); ox, oy = rng.integers(0, grain.shape[0], 2)
    g = np.tile(np.roll(np.roll(grain, ox, 1), oy, 0), (H // grain.shape[0] + 1, W // grain.shape[1] + 1))[:H, :W]
    a = soft_light(a, (0.5 + (g - 0.5) * V['grain_alpha'])[..., None])
    return Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8))

def chart(W=720, H=960):
    """テスト用の 色見本(実機の Unit テストで 同じ 絵を 通して くらべる)"""
    a = np.zeros((H, W, 3), np.float32)
    x = np.linspace(0, 1, W)[None, :]
    a[:120] = x[..., None].repeat(120, 0)                                  # 灰色の 階段
    cols = [(.8, .2, .2), (.9, .55, .2), (.95, .85, .3), (.3, .7, .3), (.2, .6, .8), (.3, .3, .8), (.8, .3, .7), (.85, .7, .6), (.55, .45, .4), (.1, .1, .1), (.5, .5, .5), (.95, .95, .95)]
    for i, c in enumerate(cols):
        r, k = divmod(i, 4); a[140 + r * 180:300 + r * 180, 20 + k * 175:175 + k * 175] = c
    return Image.fromarray((a * 255).astype(np.uint8))

if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    lc = make_lut(cheki_color); save_lut(lc, os.path.join(out, 'cheki_v3_lut33'), 'Lattag Cheki v3')
    lr = make_lut(retro8_color); save_lut(lr, os.path.join(out, 'retro8_lut33'), 'Lattag Retro8')
    gr = make_grain(os.path.join(out, 'grain_512.png'))
    c = chart(); c.save(os.path.join(out, 'chart_in.png'))
    Image.fromarray((apply_lut(np.asarray(c).astype(np.float32) / 255, lc) * 255 + .5).astype(np.uint8)).save(os.path.join(out, 'chart_cheki_lut_only.png'))
    Image.fromarray((apply_lut(np.asarray(c).astype(np.float32) / 255, lr) * 255 + .5).astype(np.uint8)).save(os.path.join(out, 'chart_retro8_lut_only.png'))
    for i, f in enumerate(sys.argv[2:]):
        im = Image.open(f).convert('RGB'); b = os.path.splitext(os.path.basename(f))[0]
        cheki_photo(im, lc, gr, seed=i + 1).save(os.path.join(out, f'{b}_cheki.jpg'), quality=88)
        retro8_frame(im, lr, gr, frame=i).save(os.path.join(out, f'{b}_retro8.jpg'), quality=88)
    print('ok')
