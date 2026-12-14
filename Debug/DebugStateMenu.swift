#if DEBUG
import SwiftData
import SwiftUI
import UIKit

/// 3本指で 長押し → 状態メニュー(DEBUG ビルドだけ)。項目は モックの デモボタンと 同じ 名前。
struct DebugStateMenu: View {
    @Environment(\.dismiss) private var dismiss
    @State private var state = DebugState.shared
    @State private var shots = DebugState.shared.shots
    @State private var showPreview = false
    @State private var showVolume = false
    @State private var showFilmCompare = false
    @State private var showFilmMetrics = false

    /// (名前, route, 一時の 起動フラグ)
    static let screens: [(String, String, [String: Any])] = [
        ("Friends:初めて", "friends", ["debugFriendsMode": "first"]),
        ("Friends:Friend 0人", "friends", ["debugFriendsMode": "nofriends"]),
        ("Friends:自分の昨日なし", "friends", ["debugFriendsMode": "noown"]),
        ("Tripタブ", "yesterday", ["debugTab": 1]),
        ("開く(新)", "reveal", [:]),
        ("音楽:つなぐ前", "music", [:]),
        ("設定", "settings", [:]),
        ("QR(チェキ)", "qr", [:]),
        ("プロフィール編集", "profileedit", [:]),
        ("現像", "develop", [:]),
        ("Tripを作る", "trip", [:]),
        ("シェアカード(v164)", "sharecardv164", [:]),
    ]

    @MainActor static func open(_ item: (String, String, [String: Any])) {
        let d = UserDefaults.standard
        for (k, v) in item.2 { d.set(v, forKey: k) }
        if let url = URL(string: "lattag://debug/\(item.1)") { _ = DebugRouter.handle(url) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { for k in item.2.keys { d.removeObject(forKey: k) } }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("今日撮った枚数") {
                    Picker("枚数", selection: $shots) {
                        ForEach(0...3, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: shots) { _, v in state.setShots(v) }
                }
                Section("状態") {
                    Toggle("初めての日(⇄ いつも)", isOn: $state.firstDay)
                    Picker("Friend", selection: $state.friends) {
                        Text("0人").tag(0); Text("3人").tag(3)
                    }.pickerStyle(.segmented)
                    Toggle("申請が届く", isOn: $state.requests)
                    Toggle("Tripを作る(見本のTrip)", isOn: $state.trip)
                    Toggle("招待が届く", isOn: $state.invite)
                    Toggle("翌朝 9:00にする", isOn: $state.nextMorning)
                    Toggle("見本データを使う(写真・Friend)", isOn: $state.sampleData)
                }
                Section("昼 ⇄ 夜") {
                    Picker("テーマ", selection: Binding(get: { state.theme }, set: { state.setTheme($0) })) {
                        Text("自動").tag(ThemeOverride.automatic)
                        Text("昼").tag(ThemeOverride.day)
                        Text("夜").tag(ThemeOverride.night)
                    }.pickerStyle(.segmented)
                }
                Section("やり直し") {
                    Button("オープニングをもう一度") { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { state.replayOpening() } }
                    Button("初めての設定をもう一度") { state.replayOnboarding(); dismiss() }
                    Button("全部最初から", role: .destructive) { state.resetAll(); shots = 0 }
                }
                Section("初めての設定の画面へ(O03〜O11)") {
                    ForEach(["intro", "in", "name", "id", "tag", "fr", "nt", "go"], id: \.self) { step in
                        Button(step) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { state.jumpToOnboarding(step) } }
                    }
                }
                Section("画面を開く(見本どおりの状態)") {
                    ForEach(DebugStateMenu.screens, id: \.0) { item in
                        Button(item.0) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { DebugStateMenu.open(item) } }
                    }
                }
                Section("データの量(v106)") {
                    Button("データの量を見る") { showVolume = true }
                }
                Section("自分のuid(USE_WORKER_UIDS用・v111)") {
                    let uid = UserDefaults.standard.string(forKey: "firebaseUID") ?? ""
                    Text(uid.isEmpty ? "(まだログインしていません)" : uid).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                    Button("uidをコピー") { UIPasteboard.general.string = uid; Haptics.play(.success) }.disabled(uid.isEmpty)
                    Text("リモート設定useWorker = \(UserDefaults.standard.bool(forKey: SocialFlag.remoteKey) ? "オン" : "オフ")").font(.footnote).foregroundStyle(.secondary)
                }
                Section("FriendのWorker(v108)") {
                    Toggle("Workerを使う(切り替え・再起動)", isOn: Binding(get: { SocialFlag.useWorker }, set: { UserDefaults.standard.set($0, forKey: SocialFlag.key) }))
                }
                Section("質感(v107)") {
                    Button("焼いた写真・動画をすぐ見る") { showFilmCompare = true }
                    Button("質感の数字") { showFilmMetrics = true }
                }
                Section("確かめる") {
                    Button("書体・バイブ・ガラスのプレビュー") { showPreview = true }
                }
            }
            .navigationTitle("DEBUG状態メニュー")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("閉じる") { dismiss() } } }
            .sheet(isPresented: $showPreview) { DesignSystemPreview() }
            .sheet(isPresented: $showFilmCompare) { DebugFilmCompareView() }
            .sheet(isPresented: $showFilmMetrics) { DebugFilmMetricsView() }
            .sheet(isPresented: $showVolume) { DebugDataVolumeView().modelContainer(LaterApp.sharedModelContainer) }
        }
    }
}

/// 3本指 長押しの 取りつけ(アプリの ウィンドウに 1つ)
@MainActor
enum DebugMenuInstaller {
    private static var installed = false
    private static let handler = Handler()

    static func install() {
        guard !installed else { return }
        DispatchQueue.main.async {
            guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
            let g = UILongPressGestureRecognizer(target: handler, action: #selector(Handler.fire(_:)))
            g.numberOfTouchesRequired = 3
            g.minimumPressDuration = 0.6
            g.cancelsTouchesInView = false
            window.addGestureRecognizer(g)
            installed = true
        }
    }

    private final class Handler: NSObject {
        @objc func fire(_ g: UILongPressGestureRecognizer) {
            guard g.state == .began else { return }
            Task { @MainActor in
                guard var top = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
                while let p = top.presentedViewController { top = p }
                if top is UIHostingController<DebugStateMenu> { return }
                Haptics.play(.pop)
                top.present(UIHostingController(rootView: DebugStateMenu()), animated: true)
            }
        }
    }
}
#endif
