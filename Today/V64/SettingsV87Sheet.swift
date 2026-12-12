import SwiftUI
import SwiftData

// 段階22:古い 設定(SettingsV87Sheet ・ DEBUG だけ)は 消した。今の 設定は SettingsV143。のこりは 今の 設定が 使う 部品だけ。

// 段階50:問い合わせは メールでは なく アプリの 中の シート(ContactSheetS50 → POST /v1/support)。SupportContact は 消した

/// 黄緑の 地 + 黒い つまみ
struct V87Toggle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule().fill(configuration.isOn ? HV.lime : Color.white.opacity(0.14)).frame(width: 52, height: 32)
                Circle().fill(configuration.isOn ? Color(hex: "0B0C0D") : .white).frame(width: 26, height: 26).padding(3)
            }.animation(.spring(response: 0.3, dampingFraction: 0.75), value: configuration.isOn)
        }.buttonStyle(.ltPlain)
        // F-G-07 ・ F-G-09:読み上げは 標準の スイッチと 同じ(名前 = Toggle の 字・値 = オン / オフ)。見た目は この まま
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}
