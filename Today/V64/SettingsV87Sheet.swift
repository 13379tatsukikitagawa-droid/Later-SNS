import SwiftUI
import SwiftData

// 段階22:古い 設定(SettingsV87Sheet ・ DEBUG だけ)は 消した。今の 設定は SettingsV143。のこりは 今の 設定が 使う 部品だけ。

// 段階50:問い合わせは メールでは なく アプリの 中の シート(ContactSheetS50 → POST /v1/support)。SupportContact は 消した

/// 黄緑の 地 + 黒い つまみ
struct V87Toggle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            // S116E:iOS の スイッチと 同じ 形(51 × 31 ・ つまみは いつも 白 + うすい 影)。オンの 色だけ ライム
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule().fill(configuration.isOn ? HV.lime : Color.white.opacity(0.16)).frame(width: 51, height: 31)
                Circle().fill(.white).frame(width: 27, height: 27).shadow(color: .black.opacity(0.18), radius: 2, y: 1).padding(2)
            }.animation(.snappy(duration: 0.25), value: configuration.isOn)
        }.buttonStyle(.ltPlain)
        // F-G-07 ・ F-G-09:読み上げは 標準の スイッチと 同じ(名前 = Toggle の 字・値 = オン / オフ)。見た目は この まま
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}
