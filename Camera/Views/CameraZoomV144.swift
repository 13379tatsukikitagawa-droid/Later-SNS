import AVFoundation
import CoreGraphics

// v144：ズーム（.5 / 1× / 2）が効かない問題の直し方 — 参考実装（指示書 F1-2）
//
// ポイント
// ・カメラは「仮想デバイス」（トリプル／デュアルワイド）で開く。広角だけで開くと .5 にできない
// ・仮想デバイスでは、超広角が videoZoomFactor = 1.0。ふつうの「1×」は、最初の切りかえ点（多くの機種で 2.0）
//   → 表示の倍率 × 基準 ＝ videoZoomFactor
// ・超広角がない機種（SE など）とインカメラでは、.5 を出さない
// ・写真も動画も、同じ device で撮っていること（片方だけ別の device だとズームが効かない）

enum CameraZoomV144 {
    /// 後ろのカメラ。使える中でいちばん多くのレンズを持つものを選ぶ
    static func backCamera() -> AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera],
            mediaType: .video, position: .back
        ).devices.first
    }

    /// 「1×」にあたる videoZoomFactor
    static func base(for device: AVCaptureDevice) -> CGFloat {
        guard device.isVirtualDevice,
              device.constituentDevices.contains(where: { $0.deviceType == .builtInUltraWideCamera }),
              let first = device.virtualDeviceSwitchOverVideoZoomFactors.first else { return 1 }
        return CGFloat(truncating: first)
    }

    /// 画面に出すボタン（表示の倍率）。.5 は超広角がある時だけ
    static func stops(for device: AVCaptureDevice) -> [CGFloat] {
        let b = base(for: device)
        var s: [CGFloat] = []
        if b > 1 { s.append(0.5) }
        s.append(1)
        if 2 * b <= device.maxAvailableVideoZoomFactor { s.append(2) }
        return s
    }

    /// 表示の倍率に合わせる。ぱっと変えずに、少しだけなめらかに（rate 6）
    static func set(_ display: CGFloat, on device: AVCaptureDevice) {
        let f = min(max(display * base(for: device), device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
        do {
            try device.lockForConfiguration()
            device.ramp(toVideoZoomFactor: f, withRate: 6)
            device.unlockForConfiguration()
        } catch { }
    }
}

// 画面の置き場所（スクショ 45 と、実機 R2 の重なりの直し）
// ・ファインダーの下の行：左に「写真｜動画」、右に日付スタンプ（今のまま：'26 11 29  21:08・Space Mono 14・オレンジ）
// ・ズームのボタンは、その1段上のまん中（ズームの下はしと、日付の上はしを 12pt 以上あける）。下の行の物と重ならない
// ・見た目：ガラスの板 130×40・角丸 18。ボタン 40×34・字 12 heavy。今の倍率は白 22% の丸（42×36）・字は白、ほかは ink2
// ・ボタンを押したら LattagHaptics.shared.play(.select)。今の倍率は白い丸（モックの「1×」）
// ・ピンチでも変えられるようにしてよい（.5〜最大）。ピンチ中は振動なし


extension CameraZoomV144 {
    /// 表示の ボタン(.5 / 1× / 2)。モデルの `CaptureZoom` に 合わせる
    static func captureStops(for device: AVCaptureDevice) -> [CaptureZoom] {
        stops(for: device).compactMap { v in
            if v == 0.5 { return .half }
            if v == 1 { return .one }
            if v == 2 { return .two }
            return nil
        }
    }

    static func displayValue(_ z: CaptureZoom) -> CGFloat { z == .half ? 0.5 : (z == .one ? 1 : 2) }

    /// 開くとき:ふつうの「1×」の 位置に そろえる(仮想デバイスは はじめ 超広角)
    static func resetToBase(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = min(max(base(for: device), device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
            device.unlockForConfiguration()
        } catch { }
    }
}
