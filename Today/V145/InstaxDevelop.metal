// InstaxDevelop.metal — Lattag v145
// チェキの現像エンジン（SwiftUI の .colorEffect で使う・iOS 17+）
// モックの parts/app.js の dvEmerge / dvGrade / dvPaint / dvWaveFx と同じ式。数字を変える時は両方変える。
//
// 使い方（SwiftUI）:
//   Image(...)                                    // 現像中＝気配の画像（LatentImage）／ひらく時＝本物の写真
//     .visualEffect { content, proxy in
//         content.colorEffect(ShaderLibrary.instaxDevelop(
//             .float2(proxy.size), .float(t), .float(eCap), .float(satK), .float(front)))
//     }
//   t     : 現像の進み。0＝真っ白な膜、1＝できた、1〜1.12＝後追い（少しずつ濃くなる）
//   eCap  : 浮かび方の上限。現像中（気配）は 0.55、ひらく時は 1
//   satK  : 彩度の倍率。現像中（気配）は 1.25、ひらく時は 1
//   front : 現像液の先（0＝上・1＝下）。ひろがっている間だけ 0〜1、ほかは −1

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

constant float3 VEIL = float3(0.79, 0.83, 0.81);          // 現像前の膜（うす灰緑）

static inline float sstep(float a, float b, float x) {
    float k = clamp((x - a) / (b - a), 0.0, 1.0);
    return k * k * (3.0 - 2.0 * k);
}

[[ stitchable ]] half4 instaxDevelop(float2 position, half4 color,
                                     float2 size, float t, float eCap, float satK, float front) {
    float3 src = float3(color.rgb);

    // レンズのわずかな周辺落ち。像の一部なので、像と一緒に出てくる（膜には付けない）
    float2 p = position / size * 2.0 - 1.0;
    src *= 1.0 - 0.035 * dot(p, p);

    // 暗い所ほど早く浮かぶ
    float y = dot(src, float3(0.299, 0.587, 0.114));
    float a = 0.02 + 0.30 * pow(max(y, 0.0), 1.2);
    float e = min(sstep(a, a + 0.55, t), eCap);

    // 色づけ：はじめは青みどり寄りでうすく、最後にあたたかく。t>1 は後追い
    float deep = clamp((t - 1.0) / 0.12, 0.0, 1.0);
    float cool = 1.0 - sstep(0.25, 0.85, t);
    float warm = sstep(0.65, 1.0, t);
    float sat  = (0.30 + 0.70 * sstep(0.2, 0.95, t)) * (1.0 + 0.08 * deep) * satK;
    float con  = (0.72 + 0.28 * sstep(0.0, 0.9, t)) * (1.0 + 0.05 * deep);
    float gam  = 1.0 + 0.14 * deep;
    float3 cast = float3(-0.035 * cool + 0.012 * warm,
                          0.018 * cool + 0.004 * warm,
                          0.020 * cool - 0.018 * warm);

    float3 c = mix(float3(y), src, sat);
    c = (c - 0.5) * con + 0.5 + cast;
    if (gam != 1.0) { c = pow(max(c, 0.0), float3(gam)); }

    float3 outc = mix(VEIL, c, e);

    // 現像液がひろがる（下から上へ）。先は少しぬれて暗く、細い光のふち。後ろから乾いて膜になる
    if (front >= 0.0) {
        float band = 0.06 * size.y;
        float d = position.y - front * size.y;                 // >0 ＝ もう液が来た所
        if (d > -band) {
            float m, k;
            if (d < 0.0) { m = 1.0 + d / band; m *= m; k = 1.0 - 0.10 * m; }
            else         { m = 1.0;                  k = 1.0 - 0.10 * exp(-d / band); }
            float hl = exp(-abs(d + 2.0) / 1.6) * 0.16;
            outc = mix(outc, VEIL * k + hl, m);
        }
    }
    return half4(half3(clamp(outc, 0.0, 1.0)), 1.0h);
}
