import SwiftUI
import UIKit
import PhotosUI
import SwiftData

/// v94 D:QR を 読む = Lattag の カメラ(F10 F35 ・ M36)。
/// Friendの QR(later://friend?u=… / https://later-app-f2606.firebaseapp.com/u/<id>)を 読む → 全画面の 人の ページ(S118I:PersonPageS118)→ 申請する。
/// Lattag の QR では ない ものは 断る。グループ参加の QRScanView には さわらない。
struct FriendQRScanView: View {
    let myName: String
    let friendCount: Int
    var friendIDs: Set<String> = []
    var myUsername = ""
    var onSearchID: (() -> Void)? = nil
    /// F-G-08:知らせは この 画面の 中に 出す(Home の 知らせは カバーの うしろで 見えない)
    @State private var toastCenter = LTToastCenter()
    /// カードの シートの 中の 知らせ
    @State private var cardToast = LTToastCenter()
    @Query private var profiles: [UserProfile]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var camera = QRScanCamera()
    @State private var found: UserDirectoryService.DirectoryProfile?
    @State private var foundRecord: String?
    @State private var locked = false
    @State private var showsCard = false
    @State private var showsMine = false
    @State private var myInviteLink: URL? = LattagInvite.cachedLink     // F-F-11:小さな「自分の QR」の 中身
    @State private var notLattag = false
    @State private var lastRejected: String?
    @State private var photoItem: PhotosPickerItem?
    @State private var sent = false
    @State private var becameFriend = false   // おたがいに 申請 → すぐ 友だち(「申請しました」と 言わない)
    @State private var sending = false

    private let side: CGFloat = 282   // v95-5:上 206 ・ 282 × 282

    var body: some View {
        GeometryReader { g in
            ZStack {
                if camera.access == .denied || camera.access == .unavailable { deniedView }
                else {
                    QRCameraPreview(camera: camera).ignoresSafeArea()
                    QRScanDimS107(side: side, center: CGPoint(x: g.size.width / 2, y: 206 + side / 2))      // S107:Trip の 読む 画面と 同じ 部品
                    QRScanLensS107(side: side, locked: locked).position(x: g.size.width / 2, y: 206 + side / 2)
                    status.position(x: g.size.width / 2, y: 206 + side + 24 + 10)
                    VStack { topBar; Spacer(); bottomButtons }.padding(.horizontal, 16).padding(.top, 54).padding(.bottom, 40)
                }
                if let item = toastCenter.item {
                    // 置き場所:カメラは 上(上の バーの 下 ・ 下の ボタンに かけない)
                    LTToastView(item: item, onClose: { toastCenter.dismiss() }, onButton: { toastCenter.press() })
                        .padding(.horizontal, 16).padding(.top, 54 + 56)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .id(item.id).transition(.opacity)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .background(Color.black).ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .task { await camera.start() }
        .onDisappear { camera.stop() }
        .onChange(of: camera.code) { _, code in checkCode(code) }
        .onChange(of: photoItem) { _, item in readPhoto(item) }
        .task { if myInviteLink == nil, SocialBackend.isAPI { myInviteLink = await LattagInvite.myLink(timeout: 6) } }
        .onReceive(NotificationCenter.default.publisher(for: .lattagInviteRegenerated)) { _ in   // F-G-03:作りなおしたら 前の リンクを すてて 読みなおす
            myInviteLink = nil
            Task { @MainActor in if SocialBackend.isAPI { myInviteLink = await LattagInvite.myLink(timeout: 6) } }
        }
        .fullScreenCover(isPresented: $showsMine) { SelfQRChekiHost(onScan: { showsMine = false }, onClose: { showsMine = false; NotifAskCenter.inviteSent() }) }   // F-A-12:自分の QR を 閉じた 時に 1回
        .fullScreenCover(item: Binding(get: { showsCard ? found : nil }, set: { if $0 == nil { showsCard = false } }),
                         onDismiss: { if !sent { locked = false; found = nil; camera.isPaused = false } }) { personPage($0) }   // S118I:前の 下からの 小さな カードは 消した
        #if DEBUG
        .task { if let r = UserDefaults.standard.string(forKey: "debugScanFound"), !r.isEmpty { lock(); present(Self.debugProfile(r), record: "debug-scan") } }   // 見本どり:読んだ ことに する(`-debugScanFound none|incoming|requested|friend|nophoto`)
        #endif
    }

    // MARK: 上

    private var topBar: some View {
        QRScanTopBarS107(title: String(localized: "QRを読む"), hasTorch: camera.hasTorch, torchOn: camera.isTorchOn,
                         onClose: { Haptics.play(.tick); dismiss() },
                         onTorch: { Haptics.play(.click); camera.setTorch(!camera.isTorchOn) })
    }

    // MARK: わく の 下

    private var status: some View {
        QRScanStatusS107(text: notLattag ? String(localized: "LattagのQRではありません") : (locked ? String(localized: "見つけた") : String(localized: "友だちのQRをわくに")), isError: notLattag)
    }

    private var bottomButtons: some View {
        VStack(spacing: 18) {
            Text(QRScanLookS107.hint).font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2OnPhoto)   // 段階66:12pt 以上 ・ 写真の 上の ink2
            HStack(alignment: .center) {
                PhotosPicker(selection: $photoItem, matching: .images) { QRScanRoundLabelS107(icon: "photo", title: String(localized: "写真から")) }
                Spacer()
                Button { Haptics.play(.click); showsMine = true } label: { miniCheki }.buttonStyle(HVPress(scale: 0.95)).accessibilityLabel("自分のQR")
                Spacer()
                Button { Haptics.play(.click); if let onSearchID { dismiss(); onSearchID() } else { toastCenter.show(String(localized: "Friendsのさがすで@IDを入れてください")) } } label: { QRScanRoundLabelS107(icon: "at", title: "@ID") }.buttonStyle(HVPress(scale: 0.92))
            }
            .padding(.horizontal, 24)
        }
    }

    /// 小さな チェキ(84 × 96 ・ -4°)の 中に 本物の QR
    private var miniCheki: some View {
        let me = UserProfile.current(from: profiles)
        let rn = CloudKitManager.current?.currentUserRecordName ?? me?.cloudKitUserRecordName ?? me?.username ?? ""
        // F-F-11:自分の 招待リンク(/i/<コード>)。API モードで まだ 作れて いない 間は 出さない(前の /u/ は 作らない)
        let text = myInviteLink?.absoluteString ?? (SocialBackend.isAPI ? nil : FriendRules.shareLink(recordName: rn).absoluteString)
        let m = text.flatMap { QRMatrix.make($0) }
        return QRScanChekiS107(caption: String(localized: "自分のQR")) { if let m { StyledQRView(matrix: m, side: 64) } else { Color.clear } }
    }

    /// S107:案内の かたまり(HintStateS107)+ 設定を ひらく。とじるは 部品(読み上げの 名前つき)
    private var deniedView: some View {
        QRScanDeniedS107(message: String(localized: "友だちのQRを読むには、カメラの許可がいります"), onClose: { dismiss() }) { EmptyView() }
    }

    // MARK: 見つけた → 人の ページ(S118I)

    /// 相手との 関係(段階79:サーバーの 関係も 見る ・ 申請ずみの 人は「申請中」から ・ 2重に 送らない)
    private func relation(_ p: UserDirectoryService.DirectoryProfile?) -> PersonPageRulesS118.Relation {
        let isFriend = p?.relation == "friend" || (p.flatMap { $0.cloudKitUserRecordName }.map { friendIDs.contains($0) } ?? false)
        if isFriend || becameFriend { return .friend }
        if sent { return .requested }
        return PersonPageRulesS118.relation(server: p?.relation)
    }

    /// 大きな アイコンの 写真 ・ 名前 ・ @ID ・ 共通の 友だち ・ 大きな 主ボタン(申請する / 承認する / 申請中 / 友だち)
    /// 出す 人は 引数で わたす(全画面の 中身が 古い found を 読まない)
    private func personPage(_ p: UserDirectoryService.DirectoryProfile) -> some View {
        let r = relation(p)
        return PersonPageS118(name: p.name, handle: p.username, avatarKey: p.cloudKitUserRecordName ?? "",
                              image: p.avatarData.flatMap(UIImage.init(data:)),
                              mutualNames: PersonPageRulesS118.cachedMutualNames(uid: p.cloudKitUserRecordName, handle: p.username),
                              line: r == .incoming ? LTCopy.friendRequestReceived : (r == .none ? InviteLinkRulesV170.how(story: true, name: p.name) : nil),
                              onClose: { showsCard = false }) {
            PersonPagePrimaryS118(relation: r, busy: sending) { request() }
                .disabled(p.cloudKitUserRecordName == nil)
                .animation(LTMotion.card, value: r)
        }
        .ltToastHost(.underBar, center: cardToast)
    }

    private func request() {
        guard let rn = found?.cloudKitUserRecordName, let name = found?.name else { return }
        sending = true; Haptics.play(.click)
        Task {
            let o: FriendRequests.SendOutcome?
            #if DEBUG
            if rn.hasPrefix("debug-") { try? await Task.sleep(for: .seconds(0.8)); o = found?.relation == "incoming" ? .friends : .requested }   // 見本どり:送らない
            else { o = await FriendRequests.sendOutcome(to: rn, toName: name, myName: myName, myUsername: myUsername) }
            #else
            o = await FriendRequests.sendOutcome(to: rn, toName: name, myName: myName, myUsername: myUsername)
            #endif
            await MainActor.run {
                sending = false
                if let o {
                    withAnimation(LTMotion.card) { sent = true; if o == .friends { becameFriend = true } }
                    if o == .friends { LTHaptics.play(.friend) } else { Haptics.play(.success) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { showsCard = false; dismiss() }   // 「申請中」/「友だち」を 見せてから とじる
                }   // 成功は 「申請中」(おたがいに 申請 なら「友だち」)に 変わって とじる こと(8.4:成功の 知らせは 出さない)
                else { Haptics.play(.warn); cardToast.show(FriendActionV165.failedText, kind: .error) }
            }
        }
    }

    // MARK: 読んだ 文字

    private func checkCode(_ code: String?) {
        guard !locked, let code else { return }
        resolve(code)
    }

    private func resolve(_ code: String) {
        guard let url = URL(string: code) else { reject(code); return }
        if let rn = FriendRules.recordName(from: url) {
            lock(); Task { let p = await UserDirectoryService.fetchProfile(cloudKitUserRecordName: rn); present(p, record: rn) }
        } else if let c = Self.inviteCode(from: url) {
            // v162:招待リンク(`/i/<コード>`)の QR。スキャンを とじて、アプリの 招待カード(LaterApp)に わたす
            lock(); Haptics.play(.success)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { NotificationCenter.default.post(name: .lattagInviteScanned, object: c) }
            }
        } else if let h = Self.handle(from: url) {
            lock(); Task { let p = await UserDirectoryService.searchUsers(h).first { $0.kind == .exact }?.profile; present(p, record: p?.cloudKitUserRecordName) }
        } else { reject(code) }
    }

    /// 招待リンク(`https://<lattag-server>/i/<コード>` または `lattag://i/<コード>`)なら コード
    static func inviteCode(from url: URL) -> String? {
        if case .invite(let c)? = AppLinks.parse(url) { return c }
        return nil
    }

    static func handle(from url: URL) -> String? {
        if case .friend(let h)? = AppLinks.parse(url) { return h }   // v108:どの ドメインでも
        return nil
    }

    private func lock() { camera.isPaused = true; locked = true; notLattag = false; Haptics.play(.success) }
    private func present(_ p: UserDirectoryService.DirectoryProfile?, record: String?) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
            if let p { found = p; sent = p.relation == "requested"; showsCard = true }          // 段階79:申請ずみの 人は「申請中」から(2重に 送らない)
            else { locked = false; camera.isPaused = false; Haptics.play(.warn); toastCenter.show(String(localized: "プロフィールを読めませんでした"), kind: .error) }
        }
    }
    private func reject(_ code: String) {
        guard lastRejected != code else { return }
        lastRejected = code; notLattag = true; Haptics.play(.warn)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { notLattag = false; lastRejected = nil }
    }

    #if DEBUG
    /// 見本どり:読んだ 人(サーバーに 聞かない)。送る は サーバーへ 行かない(uid が debug- の 人)
    static func debugProfile(_ r: String) -> UserDirectoryService.DirectoryProfile {
        var p = UserDirectoryService.DirectoryProfile(id: UUID(), name: "りこ", username: "riko_6982", bio: "",
                                                      avatarData: r == "nophoto" ? nil : SampleData.iconSample("d")?.jpegData(compressionQuality: 0.85),
                                                      cloudKitUserRecordName: "debug-riko")
        p.relation = ["incoming", "requested", "friend"].contains(r) ? r : "none"
        return p
    }
    #endif

    private func readPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let img = CIImage(data: data),
               let det = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]),
               let msg = (det.features(in: img).first as? CIQRCodeFeature)?.messageString {
                await MainActor.run { resolve(msg) }
            } else { await MainActor.run { notLattag = true; Haptics.play(.warn); DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { notLattag = false } } }
            await MainActor.run { photoItem = nil }
        }
    }
}
