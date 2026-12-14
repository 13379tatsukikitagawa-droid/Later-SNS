// ChekiTexture.swift — Lattag v149
// プロフィールの写真を「チェキの質感」にする。元の写真はそのまま保存して、表示の時にだけかける（あとで変えられる）
// モックの値（style.css の .hph.cheki）：
//   コントラスト 90%・彩度 84%・セピア 10%・明るさ 105%
//   ＋ まわりを少し暗く（中央は暖かい白 7%、端で 32%）＋ うすいクリーム色の膜 10%（黒が少し白っぽくなる）＋ 粒子 26%
// 写真を変えて保存した時だけ、膜の下から 1.5秒で現像（v145 の DevelopEngine。t=1 でこの質感になる）
// 振動：保存の瞬間 .soft(0.45)、現像が終わった時（1.6秒後）.rigid(0.5)＝「ジッ…トッ」。名前だけ変えた時は現像しない
// 「視差効果を減らす」がオンの時は、現像せずに切りかえる

import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

enum ChekiTexture {
    private static let ctx = CIContext(options: [.cacheIntermediates: false])
    private static var cache = NSCache<UIImage, UIImage>()

    /// 表示用にチェキの質感をかけた画像（元の画像は変えない）
    static func apply(_ src: UIImage) -> UIImage {
        if let hit = cache.object(forKey: src) { return hit }
        guard let input = CIImage(image: src) else { return src }
        let ext = input.extent

        let color = CIFilter.colorControls()
        color.inputImage = input; color.contrast = 0.90; color.saturation = 0.84; color.brightness = 0.03
        let sepia = CIFilter.sepiaTone()
        sepia.inputImage = color.outputImage; sepia.intensity = 0.10

        // うすいクリーム色の膜（黒を少し持ち上げる）
        let cream = CIImage(color: CIColor(red: 236 / 255, green: 228 / 255, blue: 210 / 255, alpha: 0.10)).cropped(to: ext)
        let lifted = cream.composited(over: sepia.outputImage ?? input)

        // まわりを少し暗く
        let vig = CIFilter.vignette()
        vig.inputImage = lifted; vig.intensity = 0.55; vig.radius = Float(max(ext.width, ext.height)) * 0.9

        // 粒子（細かいノイズを少しだけ）
        let noise = CIFilter.randomGenerator().outputImage?
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 1, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 1, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.06),
            ]).cropped(to: ext)
        var out = vig.outputImage ?? lifted
        if let noise { out = noise.composited(over: out) }    // 今の FilmGrain をのせているなら、ここは要らない

        guard let cg = ctx.createCGImage(out, from: ext) else { return src }
        let img = UIImage(cgImage: cg, scale: src.scale, orientation: src.imageOrientation)
        cache.setObject(img, forKey: src)
        return img
    }
}

// 使い方
//   ProfileHeroCard(..., photo: myPhoto.map(ChekiTexture.apply), develop: justChanged, ...)
//   編集シートの写真のプレビューにも同じ ChekiTexture.apply をかける（選んだ時から、チェキに見える）
//
// 保存の時
//   func savePhoto(_ img: UIImage) {
//       store.saveOriginal(img)                       // 元の写真を保存（今のまま）
//       haptics.soft(0.45)                            // ジッ
//       justChanged = true                            // ProfileHeroCard が膜の下から現像（1.5秒）
//       DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { haptics.rigid(0.5); justChanged = false }   // トッ
//   }
