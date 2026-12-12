import SwiftUI
import SwiftData
import MessageUI
import Photos

// v92:自分の QR = チェキ + # の 形。見本 F25 F26 F27 ・ 動き M32。タップで うらがえす(自分の 写真 + タグ)。

/// F-D-19:自分の QR の チェキの 飾りは 1つ(# の 玉 = レンズの バッジ)。テープ ・ 日付の スタンプは 置かない。
/// QR の 点の 色は 質問26、名前の 字は 質問1 の 答えまで 今の まま。ヒントは ink2 の 13pt
enum SelfQRDecorRulesV21 {
    enum Decor: Equatable { case lensBadge, tape, dateStamp }
    static let profileDecor: [Decor] = [.lensBadge]
    static let hintSize: CGFloat = 13
}

/// 段階36:QR の チェキの 大きさ。QR の 板は かならず 正方形(1:1)。
/// カードの 高さ = 板 以外の 高さ(chrome)+ 板。画面に 入らない 時(SE)は 板だけ 小さく する(字は 小さく しない ・ 重ねない)。
/// Trip の 板の 左右は 字と 同じ 20pt(カードの 内側の 余白と そろえる)
enum QRChekiLayoutRules {
    static let cardWidth: CGFloat = 310
    /// S108:カードの ドラッグ(傾き)の 終わりで、これより 動いて いなければ タップ = うらがえす
    static let tapSlop: CGFloat = 10
    static func isTap(_ t: CGSize) -> Bool { abs(t.width) < tapSlop && abs(t.height) < tapSlop }
    /// Trip:上(マークの 下)44 + コード 44 + 行き先 50 + 3文字 24 + すきま 10 + 切り取り線 28 + 参加中 46
    static let tripChrome: CGFloat = 246
    /// 自分:上(アイコンの 下)66 + 名前 112
    static let profileChrome: CGFloat = 178
    static let tripInset: CGFloat = 20
    static let profileInset: CGFloat = 18
    /// カードの 上に はみ出す マーク(Trip 46 ・ 自分 52)
    static func overhang(trip: Bool) -> CGFloat { trip ? 46 : 52 }
    /// カードの 下の「タップで うらがえす」の 行。段階59 レビュー:トーストは ここに 出さない(画面の 上 ・ .underBar)
    static let belowCard: CGFloat = 44
    /// 板は これより 小さく しない(読めなく なる ため)
    static let minBoard: CGFloat = 140
    /// 板の 中の 白い ふち(QR の 静かな ゾーン)
    static let quietRatio: CGFloat = 0.077

    static func maxBoard(trip: Bool) -> CGFloat { cardWidth - 2 * (trip ? tripInset : profileInset) }
    static func chrome(trip: Bool) -> CGFloat { trip ? tripChrome : profileChrome }
    /// まんなかの 場所の 高さ(上の ボタンと 下の 5つの 間)→ 板の 1辺
    static func boardSide(trip: Bool, available: CGFloat) -> CGFloat {
        let room = available - overhang(trip: trip) - belowCard - chrome(trip: trip)
        return max(minBoard, min(maxBoard(trip: trip), room.rounded(.down)))
    }
    static func cardHeight(trip: Bool, board: CGFloat) -> CGFloat { chrome(trip: trip) + board }
    /// 板の 中の QR の 1辺(正方形)
    static func qrSide(board: CGFloat) -> CGFloat { (board * (1 - 2 * quietRatio)).rounded(.down) }
    /// うらの 面:入る まで 人と 日を へらす(大きい 順に ためす)
    static let backListLimits: [(members: Int, days: Int)] = [(6, 14), (6, 7), (6, 4), (4, 3), (3, 2), (2, 1), (2, 0)]
}

struct SelfQRChekiV92View: View {
    var name: String
    var username: String
    var link: String
    var photo: UIImage?
    var tags: [String]
    var since = "2026"
    var onScan: () -> Void = {}
    /// v147 S13:Trip の QR も この 画面を そのまま 使う(カードの 中身だけ Trip 用。まっすぐ・テープなし)
    var trip: TripQRContentV147? = nil
    /// v148 S8:Trip を 作った 人の メニュー(コードを 作り直す / 止める)。押すと 実行して、出す ひとことを 返す
    var codeActions: [CodeAction] = []
    var onClose: () -> Void

    struct CodeAction: Identifiable {
        let id = UUID()
        var title: String
        var icon: String
        var destructive = false
        /// F-G-03:実行の 前に 1回 確かめる(題・文・ボタン)。nil = すぐ 実行
        var confirm: (title: String, message: String, button: String)? = nil
        var run: () async -> String
    }
    @State private var confirming: CodeAction?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fall = false
    @State private var dots = 0.0
    @State private var iconPop = false
    @State private var flipped = false
    @State private var tilt = CGSize.zero
    @State private var toast = LTToastCenter()          // 段階59:知らせは 共通の 部品(場所は ヒントの 行 ・ 重ねない)
    @State private var flash = false
    @State private var sinking = false
    @State private var shareItems: [Any]?
    @State private var showsMessage = false
    @State private var rowsShown = false

    private let paper = LTColor.paper, ink = LTColor.limeInk   // v144 F3:色は v143 の トークン(紙 #F4F2EC)
    private var matrix: [[Bool]] { QRMatrix.make(link) ?? [] }
    private var inviteText: String { Self.inviteText(name: name, link: link, tripDest: trip?.dest) }

    /// F-D-01:送る 文。友だちは `ShareCardRulesV164.friendText`(友だちの 文は そこ 1か所)、Trip は 今までの 文
    /// (前の shareText は 自分を 呼びつづけて、LINE・メッセージで 落ちた ので 使わない)
    static func inviteText(name: String, link: String, tripDest: String?) -> String {
        if let tripDest { return String(localized: "「\(tripDest)」のTripに参加しよう \(link)") }
        guard let url = URL(string: link) else { return link }      // リンクに できない 時は そのまま(文を ここで 作らない)
        return ShareCardRulesV164.friendText(name: name, link: url)
    }

    /// LINE の `line://msg/text/` は 文を まるごと エンコードする(`?` `&` `=` が リンクの 途中で 切れない ように)
    static func lineURL(text: String) -> URL? {
        var allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        allowed.insert(charactersIn: "-_.!~*'()")
        guard let enc = text.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "line://msg/text/\(enc)")
    }
    private static var dateStamp: String { let f = DateFormatter(); f.dateFormat = "yy MM dd"; return "'" + f.string(from: Date()) }

    var body: some View {
        ZStack {
            background
                .confirmationDialog(confirming?.confirm?.title ?? "", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }), titleVisibility: .visible, presenting: confirming) { a in
                    Button(a.confirm?.button ?? a.title, role: .destructive) { Task { let m = await a.run(); say(m) } }
                    Button("やめる", role: .cancel) {}
                } message: { a in Text(a.confirm?.message ?? "") }
            VStack(spacing: 0) {
                HStack {
                    LTCloseButton(style: .glass) { onClose() }
                    Spacer()
                    if !codeActions.isEmpty {
                        Menu {
                            ForEach(codeActions) { a in
                                Button(role: a.destructive ? .destructive : nil) {
                                    Haptics.play(.tick)
                                    if a.confirm != nil { confirming = a } else { Task { let m = await a.run(); say(m) } }
                                } label: { Label(a.title, systemImage: a.icon) }
                            }
                        } label: {
                            Image(systemName: "ellipsis").font(LTFont.fixed(16, weight: .bold)).foregroundStyle(LTColor.ink).frame(width: LTCircleButton.defaultSize, height: LTCircleButton.defaultSize)
                                .ltGlass(in: Circle(), interactive: true)
                                .frame(width: LTCircleButton.hitSize, height: LTCircleButton.hitSize).contentShape(Circle())
                        }.accessibilityLabel(trip == nil ? "リンクのメニュー" : "コードのメニュー")
                    }
                    LTCircleButton(systemImage: "qrcode.viewfinder", label: trip == nil ? String(localized: "QRを読む") : String(localized: "QRで参加(読みとる)"), style: .glass) { onScan() }
                }.padding(.horizontal, 16).padding(.top, 8)      // 段階36:上は セーフエリアの 下 8pt(前の 54 は セーフエリアに 足されて カードを 押し出して いた)
                // 段階36:まんなかの 高さから QR の 板(正方形)を 決める。SE では 板だけ 小さく
                GeometryReader { g in
                    let isTrip = trip != nil
                    let board = QRChekiLayoutRules.boardSide(trip: isTrip, available: g.size.height)
                    let cardH = QRChekiLayoutRules.cardHeight(trip: isTrip, board: board)
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        cheki(board: board)
                            .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                            .rotation3DEffect(.degrees(Double(tilt.width) * 7), axis: (x: 0, y: 1, z: 0), perspective: 0.7)
                            .rotation3DEffect(.degrees(Double(-tilt.height) * 5), axis: (x: 1, y: 0, z: 0), perspective: 0.7)
                            .rotationEffect(.degrees(trip != nil ? 0 : (fall || reduceMotion ? -2 : -9)))      // Trip は まっすぐ
                            .scaleEffect(sinking ? 0.96 : (fall || reduceMotion ? 1 : 0.92))
                            .offset(y: fall || reduceMotion ? 0 : -90)
                            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                                guard !reduceMotion else { return }
                                let hw = QRChekiLayoutRules.cardWidth / 2, hh = cardH / 2
                                tilt = CGSize(width: max(-1, min(1, (v.location.x - hw) / hw)), height: max(-1, min(1, (v.location.y - hh) / hh)))
                            }.onEnded { v in
                                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { tilt = .zero }
                                // S108:距離 0 の ドラッグが タッチを 先に とるので、onTapGesture は 呼ばれなかった。ほぼ 動かずに 離したら タップ = うらがえす
                                if QRChekiLayoutRules.isTap(v.translation) { toggleFlip() }
                            })
                            .accessibilityAddTraits(.isButton).accessibilityLabel("チェキ。タップでうらがえす")
                            .accessibilityAction { toggleFlip() }
                            .padding(.top, QRChekiLayoutRules.overhang(trip: isTrip))
                        // ヒントの 行。段階59 レビュー:トーストは ここに 出さない(2行の 知らせが 36pt の 行から はみ出して カード ・ 共有の 列に 重なった)
                        Text(flipped ? "もう1回タップでQR" : "タップでうらがえす").font(LTFont.ui(SelfQRDecorRulesV21.hintSize, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)   // F-D-19:ink2 の 13pt
                            .frame(height: QRChekiLayoutRules.belowCard - 8).padding(.top, 8)
                        Spacer(minLength: 0)
                    }.frame(width: g.size.width, height: g.size.height)
                }
                actions.padding(.horizontal, 10).padding(.bottom, 16)
            }
            // 段階59 レビュー:知らせは 部品の 決まり どおり 上(.underBar)。出て いる 間は 中身を 下へ ずらし、板は のこりの 高さで 決まる(重ならない)
            .ltToastHost(.underBar, center: toast)
            if flash { Color.white.ignoresSafeArea().allowsHitTesting(false).transition(.opacity) }
        }
        .environment(\.colorScheme, .dark)
        .onAppear(perform: begin)
        .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) { ShareSheet(activityItems: shareItems ?? []) { done in
            shareItems = nil
            if done && trip == nil { NotifAskCenter.inviteSent() }
            if trip == nil, let t = InviteSentRulesV21.toast(completed: done) { say(t) }                 // F-D-18:送れた 時 だけ 1回
        }.presentationDetents([.medium, .large]) }
        .sheet(isPresented: $showsMessage) { MessageComposeV92(body: inviteText, image: exportImage()) { showsMessage = false }.ignoresSafeArea() }
    }

    private var background: some View {
        GeometryReader { g in
            ZStack {
                Color(hex: "0B0C0D")
                Circle().fill(RadialGradient(colors: [HV.lime.opacity(0.14), .clear], center: .center, startRadius: 0, endRadius: g.size.width * 0.4)).frame(width: g.size.width * 0.8, height: g.size.width * 0.8).scaleEffect(x: 1, y: 0.9).position(x: g.size.width / 2, y: g.size.height * 0.38)
                Circle().fill(RadialGradient(colors: [LTColor.lime.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: g.size.width * 0.6)).frame(width: g.size.width * 1.2, height: g.size.width * 1.2).scaleEffect(x: 1, y: 0.55).position(x: g.size.width / 2, y: g.size.height)
            }.frame(width: g.size.width, height: g.size.height).clipped()
        }.ignoresSafeArea()
    }

    // MARK: チェキ

    private func cheki(board: CGFloat) -> some View {
        ZStack {
            front(board: board).opacity(flipped ? 0 : 1)
            back(board: board).opacity(flipped ? 1 : 0).rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
    }

    /// 段階36:QR の 板(正方形 ・ 1辺 = board)。QR は 板の 中で 正方形
    private func qrBoard(_ board: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color(hex: "FBFAF6"))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(.black.opacity(0.06), lineWidth: 1))
            StyledQRView(matrix: matrix, progress: reduceMotion ? 1 : dots, side: QRChekiLayoutRules.qrSide(board: board))
        }
        .frame(width: board, height: board)
        .frame(maxWidth: .infinity)          // 板が 小さい 時(SE)は まんなか
    }

    private func paperBase(board: CGFloat, @ViewBuilder _ content: () -> some View) -> some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(paper)
            Canvas { c, s in
                var y: CGFloat = 2
                while y < s.height { var x: CGFloat = 2; while x < s.width { c.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)), with: .color(.black.opacity(0.035))); x += 5 }; y += 5 }
            }.clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous)).allowsHitTesting(false)
            content()
            // F-D-19:飾りは 1つ(上の # の 玉)。ライムの テープと 日付の スタンプは 置かない(SelfQRDecorRulesV21)
        }
        .frame(width: QRChekiLayoutRules.cardWidth, height: QRChekiLayoutRules.cardHeight(trip: trip != nil, board: board))
        .shadow(color: .black.opacity(0.7), radius: 30, y: 24)
    }

    @ViewBuilder private func front(board: CGFloat) -> some View { if let trip { tripFront(trip, board: board) } else { profileFront(board: board) } }
    @ViewBuilder private func back(board: CGFloat) -> some View { if let trip { tripBack(trip, board: board) } else { profileBack(board: board) } }

    private func profileFront(board: CGFloat) -> some View {
        paperBase(board: board) {
            VStack(spacing: 0) {
                qrBoard(board).padding(.horizontal, QRChekiLayoutRules.profileInset).padding(.top, 66)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(ChekiFont.hand(30)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.5).rotationEffect(.degrees(-2))
                        Text("@\(username)").font(Typo.label(11)).tracking(0.9).foregroundStyle(ink.opacity(0.55)).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                }.padding(.horizontal, 20).frame(maxHeight: .infinity)
            }
            .overlay(alignment: .top) {
                OPIcon(size: 92, lensScale: 1).clipShape(Circle()).padding(6).background(paper, in: Circle())
                    .scaleEffect(iconPop || reduceMotion ? 1 : 0.01).padding(.top, -52)
            }
        }
    }

    private func profileBack(board: CGFloat) -> some View {
        paperBase(board: board) {
            VStack(spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    if let photo { Image(uiImage: photo).resizable().scaledToFill() } else { LinearGradient(colors: [Color(hex: "61D278"), Color(hex: "EE5E9C")], startPoint: .topLeading, endPoint: .bottomTrailing).overlay(Text(String(name.prefix(1))).font(Typo.ui(900, 110)).foregroundStyle(.white.opacity(0.9))) }
                    HStack(spacing: 6) { ForEach(Array(tags.prefix(3).enumerated()), id: \.offset) { i, t in
                        Text("#\(t)").font(Typo.ui(900, 13)).foregroundStyle(i == 1 ? .white : ink).padding(.horizontal, 10).frame(height: 28).background([HV.lime, Color(hex: "EE5E9C"), Color(hex: "9ED8FF")][i % 3], in: RoundedRectangle(cornerRadius: 10, style: .continuous)).rotationEffect(.degrees([-5, 4, -3][i % 3]))
                    } }.padding(10)
                }.frame(width: QRChekiLayoutRules.maxBoard(trip: false), height: board + 26).clipped().padding(.top, 20)   // 段階36:表の 板と 同じだけ 小さく なる(大きい 時は 274 × 300)
                VStack(alignment: .leading, spacing: 6) {
                    Text(name).font(ChekiFont.hand(30)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.5).rotationEffect(.degrees(-2))
                    Text(verbatim: "LATTAG").font(Typo.label(10.5)).tracking(1.5).foregroundStyle(ink.opacity(0.55))
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).frame(maxHeight: .infinity)
            }
        }
    }

    // MARK: Trip 用の カード(同じ 紙・同じ QR・同じ レンズの バッジ)

    /// 段階36:高さは QRChekiLayoutRules.tripChrome の 内訳と 同じ(44 + 44 + 50 + 24 + 10 + 板 + 28 + 46)
    private func tripFront(_ t: TripQRContentV147, board: CGFloat) -> some View {
        paperBase(board: board) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("LATTAG TRIP").font(Typo.label(10.5)).tracking(1.5).foregroundStyle(ink.opacity(0.55))
                    Spacer()
                    Text(t.code).font(Typo.label(10.5)).tracking(1.2).foregroundStyle(ink.opacity(0.55))
                        .frame(minHeight: 44)   // v148:長押しで コピー(押せる 大きさ)
                        .contentShape(Rectangle())
                        .onLongPressGesture(minimumDuration: 0.45) {
                            guard !t.code.isEmpty else { return }
                            UIPasteboard.general.string = t.code; Haptics.play(.success); say(String(localized: "コードをコピーしました"))
                        }
                        .accessibilityLabel("Tripのコード\(t.code)").accessibilityHint("長押しでコピー")
                }.frame(height: 44).padding(.horizontal, 20).padding(.top, 44)
                Text(t.dest).font(LTFont.ui(40, weight: .black)).tracking(-0.8).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.55).padding(.horizontal, 20)
                    .frame(height: 50, alignment: .leading)
                HStack(spacing: 10) {
                    Text(t.code3).font(LTFont.display(18)).foregroundStyle(ink)
                    Text(t.range).font(LTFont.stamp(11.5)).foregroundStyle(ink.opacity(0.55))
                }.lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 20).frame(height: 24)
                // 段階36:QR の 板は 正方形 ・ 左右は 字と 同じ 20pt(SE で 板が 小さい 時は まんなか)
                qrBoard(board).padding(.horizontal, QRChekiLayoutRules.tripInset).padding(.top, 10)
                // 切り取り線(左右に 丸ぬき)
                ZStack {
                    Rectangle().stroke(ink.opacity(0.18), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).frame(height: 1)
                    HStack { Circle().fill(LTColor.bg).frame(width: 16, height: 16).offset(x: -8); Spacer(); Circle().fill(LTColor.bg).frame(width: 16, height: 16).offset(x: 8) }
                }.frame(height: 16).padding(.top, 12)
                HStack(spacing: 10) {
                    HStack(spacing: -8) {
                        ForEach(Array(t.members.prefix(4).enumerated()), id: \.offset) { _, m in
                            AvatarViewV147(name: m.name, id: m.name, image: m.avatar, size: 30).overlay(Circle().strokeBorder(paper, lineWidth: 2))
                        }
                    }
                    Text("\(t.members.count)人が参加中").font(LTFont.ui(13, weight: .heavy)).foregroundStyle(ink)
                    Spacer(minLength: 6)
                    Text(Self.dateStamp).font(Typo.label(12)).foregroundStyle(LTColor.stamp)
                }.lineLimit(1).padding(.horizontal, 20).frame(height: 46)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .overlay(alignment: .top) {
                LTAppMark(size: 80).padding(5).background(paper, in: RoundedRectangle(cornerRadius: LTAppMark.cornerRadius(90), style: .continuous))
                    .scaleEffect(iconPop || reduceMotion ? 1 : 0.01).padding(.top, -46)
            }
        }
    }

    private func tripBack(_ t: TripQRContentV147, board: CGFloat) -> some View {
        paperBase(board: board) {
            // 段階36:カードが 低い 時(SE)・長い Trip は 入る 数だけ 出す(はみ出さない ・ 重ねない)
            ViewThatFits(in: .vertical) {
                ForEach(Array(QRChekiLayoutRules.backListLimits.enumerated()), id: \.offset) { _, lim in
                    tripBackList(t, members: lim.members, days: lim.days)
                }
            }
        }
    }

    private func tripBackList(_ t: TripQRContentV147, members: Int, days: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t.dest).font(LTFont.ui(26, weight: .black)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 26)
            Text("MEMBERS").font(Typo.label(10.5)).tracking(1.5).foregroundStyle(ink.opacity(0.55)).padding(.top, 4)
            ForEach(Array(t.members.prefix(members).enumerated()), id: \.offset) { _, m in
                HStack(spacing: 10) { AvatarViewV147(name: m.name, id: m.name, image: m.avatar, size: 30); Text(m.name).font(LTFont.ui(15, weight: .heavy)).foregroundStyle(ink).lineLimit(1) }
            }
            if days > 0 && !t.days.isEmpty {
                Text("DAYS").font(Typo.label(10.5)).tracking(1.5).foregroundStyle(ink.opacity(0.55)).padding(.top, 6)
                ForEach(Array(t.days.prefix(days).enumerated()), id: \.offset) { _, d in Text(d).font(LTFont.stamp(13)).foregroundStyle(ink) }
            }
            Spacer(minLength: 0)
            Text("読みこんだ人は、このTripに参加できる").font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(ink.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.8).padding(.bottom, 22)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22)
    }

    // MARK: 下の 5つ

    /// 段階59:共有先は ShareTarget(緑は LINE だけ)。コピーは 結果の success だけ 鳴らす(tick の 直後で 40ms に 消されない)
    private var actions: some View {
        HStack(spacing: 0) {
            action(.copy, haptic: nil) { UIPasteboard.general.string = link; LTHaptics.play(.success); say(LTCopy.s54ActionCopied) }
            action(.line) { openLine() }
            action(.message) { openMessage() }
            action(.save, haptic: nil) { save() }
            action(.more) { openMore() }
        }
    }

    private func action(_ t: ShareTarget, haptic: LTHaptics.Moment? = .tap, _ a: @escaping () -> Void) -> some View {
        ShareTargetButton(target: t, haptic: haptic, action: a)
            .accessibilityIdentifier("qr.share.\(t.rawValue)")
            .opacity(rowsShown || reduceMotion ? 1 : 0)
            .scaleEffect(rowsShown || reduceMotion ? 1 : 0.9)
    }

    private func say(_ m: String) { toast.show(m) }

    /// LINE が あれば LINE の 送る 画面へ。ない 時 ・ ひらけなかった 時は 同じ 文で 共有シート(押して 何も 起きない を 作らない)
    private func openLine() {
        let text = inviteText
        guard let u = Self.lineURL(text: text), Self.lineInstalled(u) else { openShareSheet(); return }
        UIApplication.shared.open(u, options: [:]) { ok in
            if ok, trip == nil { NotifAskCenter.shared.noteInviteHandOff() }   // F-A-12:LINE が ひらけた 時 だけ。もどった 時に 1回
            if !ok { openShareSheet() }
        }
    }

    /// 共有シート(LINE が ない・SMS が 送れない・その他)。F-D-03(決まり5):友だちの QR(API)は 行き先で direct / story を 分けた 物だけ わたす。
    /// 作れなければ ひらかずに 1行。Trip と API で ない 版は 今までどおり
    @State private var shareBusy = false
    private func openShareSheet(extra: [Any] = []) {
        guard trip == nil, SocialBackend.isAPI else { shareItems = extra.isEmpty ? [inviteText] : extra + [URL(string: link) as Any].compactMap { $0 }; return }
        guard !shareBusy else { return }
        shareBusy = true
        Task { @MainActor in
            let item = await FriendRules.inviteShareItem(myName: name)
            shareBusy = false
            guard let item else { LTHaptics.play(.warning); toast.show(FriendRules.linkFailedMessage, kind: .error); return }
            shareItems = extra + [item]
        }
    }

    /// LINE が 入って いるか(DEBUG:`-debugAssumeLineInstalled YES` で 入って いる ことに して、ひらけなかった 時の 道を ためす)
    private static func lineInstalled(_ u: URL) -> Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "debugAssumeLineInstalled") { return true }
        #endif
        return UIApplication.shared.canOpenURL(u)
    }

    private func openMessage() {
        if MFMessageComposeViewController.canSendText() { showsMessage = true } else { openShareSheet() }
    }

    private func openMore() {
        openShareSheet(extra: [exportImage() as Any].compactMap { $0 })     // リンクは 行き先で 分ける(QR の 絵の 中身は 質問6)
    }

    /// チェキ ぜんぶを 画像に(3倍)
    private func exportImage() -> UIImage? {
        LTExportImage.uiImage(scale: 3) { front(board: QRChekiLayoutRules.maxBoard(trip: trip != nil)).padding(30).environment(\.colorScheme, .dark) }   // 段階26:字は 標準の 大きさ
    }

    /// 段階59:保存は 1か所(PhotoSaveS59)。断られた 時は 設定へ の ボタン
    private func save() {
        guard let img = exportImage() else { return }
        Task { @MainActor in
            switch await PhotoSaveS59.save(img) {
            case .saved:
                Haptics.play(.shutter)
                if !reduceMotion {
                    withAnimation(.easeOut(duration: 0.15)) { sinking = true; flash = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { withAnimation(.easeOut(duration: 0.3)) { flash = false; sinking = false } }
                }
                toast.show(LTCopy.s59QrSaved, kind: .success)
            case .denied:
                LTHaptics.play(.warning)
                toast.show(LTCopy.s59ShareSaveDenied, kind: .error, button: LTToastButton(label: LTCopy.s59ShareOpenSettings) {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                })
            case .failed:
                LTHaptics.play(.warning)
                toast.show(LTCopy.s59ShareSaveFailed, kind: .error)
            }
        }
    }

    private func toggleFlip() {
        Haptics.play(flipped ? .sel : .pop)
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.55)) { flipped.toggle() }
    }

    private func begin() {
        #if DEBUG
        // DEBUG:押した あとの 共有を 撮る(`-debugRoute qr -debugQRTap line|message|more`)。押した 時と 同じ 処理(F-D-01)
        if UserDefaults.standard.bool(forKey: "debugQRFlipped") { flipped = true }     // 段階36:うらの 面を 撮る(`-debugQRFlipped YES`)
        if let tap = UserDefaults.standard.string(forKey: "debugQRTap") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                switch tap { case "line": openLine(); case "message": openMessage(); case "more": openMore(); default: break }
            }
        }
        #endif
        guard !reduceMotion else { fall = true; iconPop = true; dots = 1; rowsShown = true; return }
        if trip != nil { LTHaptics.play(.sheet) } else { Haptics.play(.pop) }
        withAnimation(.timingCurve(0.3, 1.2, 0.4, 1, duration: 0.62)) { fall = true }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.3)) { iconPop = true }
        withAnimation(.linear(duration: 0.78).delay(0.26)) { dots = 1 }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.38)) { rowsShown = true }
        for t in [0.38, 0.56, 0.74] { DispatchQueue.main.asyncAfter(deadline: .now() + t) { Haptics.play(.tick) } }
    }
}

/// 自分の プロフィールを 読んで チェキを 出す(どこからでも 使える)
struct SelfQRChekiHost: View {
    var onScan: () -> Void = {}
    var onClose: () -> Void
    @Query private var profiles: [UserProfile]
    private var me: UserProfile? { UserProfile.current(from: profiles) }
    private var recordName: String? { CloudKitManager.current?.currentUserRecordName }

    /// v162:API モードの QR は 招待リンク(`/i/<コード>`)。作って から 出す(古い firebaseapp.com の リンクは 入れない)
    @State private var apiLink: URL?
    @State private var apiFailed = false
    @State private var regenBusy = false

    /// F-G-03:「…」の「招待リンクを作りなおす」(確かめて から。前の リンクは 止まる・いまの 友だちは そのまま)
    private var regenAction: SelfQRChekiV92View.CodeAction {
        .init(title: InviteRegenRulesV170.rowTitle, icon: "arrow.clockwise", destructive: true,
              confirm: (InviteRegenRulesV170.confirmTitle, InviteRegenRulesV170.confirmMessage, InviteRegenRulesV170.confirmButton)) {
            guard !regenBusy else { return InviteRegenRulesV170.busyNote }               // 2回 押しても 1回だけ
            regenBusy = true
            defer { regenBusy = false }
            guard let u = await LattagInvite.regenerate() else {
                apiLink = await LattagInvite.myLink(timeout: 5)                          // 前の(止めた かも しれない)リンクは 出さない。いま 使える 物を 読みなおす
                LTHaptics.play(.warning); return InviteRegenRulesV170.failedNote
            }
            apiLink = u
            LTHaptics.play(.success)
            return InviteRegenRulesV170.doneNote
        }
    }

    var body: some View {
        let user = me
        let rn = recordName ?? user?.cloudKitUserRecordName ?? user?.username ?? ""
        let since: String = { let f = DateFormatter(); f.dateFormat = "yyyy"; return f.string(from: user?.photos.map(\.captureDate).min() ?? Date()) }()
        Group {
            if SocialBackend.isAPI {
                if let l = apiLink ?? LattagInvite.cachedLink {
                    SelfQRChekiV92View(name: user?.name ?? "", username: user?.username ?? "", link: l.absoluteString,
                                       photo: user?.profileImageData.flatMap { UIImage(data: $0) }, tags: user?.selfTags ?? [], since: since, onScan: onScan,
                                       codeActions: [regenAction], onClose: onClose)
                } else {
                    ZStack {
                        Color.black.ignoresSafeArea()
                        VStack(spacing: 16) {
                            if apiFailed {
                                Text(FriendRules.linkFailedMessage).font(.system(size: 15, weight: .bold)).foregroundStyle(.white).multilineTextAlignment(.center)
                                Button("とじる") { LTPressRules.fire(haptic: .tap) { onClose() } }.font(.system(size: 15, weight: .heavy)).foregroundStyle(.black).padding(.horizontal, 22).frame(height: 44).background(.white, in: Capsule())
                            } else { ProgressView().tint(.white); Text("リンクを作っています").font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.6)) }
                        }.padding(24)
                    }
                    .task { if let u = await LattagInvite.myLink(timeout: 6) { apiLink = u } else { apiFailed = true } }
                }
            } else {
                SelfQRChekiV92View(name: user?.name ?? "", username: user?.username ?? "", link: FriendRules.shareLink(recordName: rn).absoluteString,
                                   photo: user?.profileImageData.flatMap { UIImage(data: $0) }, tags: user?.selfTags ?? [], since: since, onScan: onScan, onClose: onClose)
            }
        }
    }
}

struct MessageComposeV92: UIViewControllerRepresentable {
    var body: String
    var image: UIImage?
    var onDone: () -> Void
    func makeCoordinator() -> Coord { Coord(onDone) }
    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let c = MFMessageComposeViewController()
        c.body = body
        if let d = image?.pngData() { c.addAttachmentData(d, typeIdentifier: "public.png", filename: "lattag-qr.png") }
        c.messageComposeDelegate = context.coordinator
        return c
    }
    func updateUIViewController(_ vc: MFMessageComposeViewController, context: Context) {}
    final class Coord: NSObject, MFMessageComposeViewControllerDelegate {
        let done: () -> Void
        init(_ d: @escaping () -> Void) { done = d }
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) { done() }
    }
}


/// v147 S13:Trip の QR カードの 中身(QR の 中身と 参加の しくみは 今の まま)
struct TripQRContentV147 {
    struct Member { var name: String; var avatar: UIImage? }
    var dest: String
    var code: String            // OSA-LDNE
    var code3: String           // OSA
    var range: String           // 11.25 → 11.27
    var members: [Member]
    var days: [String]          // 1日目 11.25 …
}

/// Trip の QR(プロフィール QR と 同じ 全画面)。リンクは 今の `TripLinkV143`(短い 24時間 / 長い)
struct TripQRChekiHostV147: View {
    let group: LaterGroup
    var me: UserProfile?
    var onClose: () -> Void
    @Environment(\.modelContext) private var context
    @State private var resolved: TripLinkV143.Resolved?
    @State private var failed = false
    /// v148:Worker の コード(OSA-7Q2K)。作った 人だけ。まだ 無い / 止めた 時は 空(カードには 出さない)
    @State private var code = ""
    @State private var maker = false
    @State private var regenBusy = false

    private var content: TripQRContentV147 {
        let f = DateFormatter(); f.dateFormat = "MM.dd"
        let cal = Calendar.current
        let range = (group.tripStart != nil && group.tripEnd != nil) ? "\(f.string(from: group.tripStart!)) → \(f.string(from: group.tripEnd!))" : ""
        let dates = TripV143Rules.days(start: group.tripStart, end: group.tripEnd, created: group.creationDate, now: Date(), cal: cal)
        return .init(dest: group.name, code: code, code3: TripV143Rules.destinationCode(group.name), range: range,
                     members: group.members.map { .init(name: $0.id == me?.id ? String(localized: "あなた") : $0.name, avatar: $0.profileImageData.flatMap { UIImage(data: $0) }) },
                     days: dates.enumerated().map { String(localized: "\($0.offset + 1)日目\(f.string(from: $0.element))") })
    }

    var body: some View {
        Group {
            if let resolved {
                SelfQRChekiV92View(name: group.name, username: "", link: resolved.text, photo: nil, tags: [],
                                   onScan: { onClose(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NotificationCenter.default.post(name: .joinFlowRequested, object: JoinFlowStart.scan) } },
                                   trip: content, codeActions: codeActions, onClose: onClose)
            } else if failed {
                ZStack { Color.black.ignoresSafeArea(); VStack(spacing: 14) { Text("QRをつくれませんでした").font(LTFont.ui(16, weight: .heavy)).foregroundStyle(.white); Button("とじる") { LTPressRules.fire(haptic: .tap) { onClose() } }.foregroundStyle(LTColor.lime) } }
            } else { ZStack { Color.black.ignoresSafeArea(); ProgressView().tint(.white) } }
        }
        .task {
            maker = TripCodeV148.isMaker(group)
            if let cached = TripCodeV148.cached(group.id) { code = cached }
            if let r = await TripLinkV143.resolve(group: group, me: me, context: context) { resolved = r } else { failed = true }
            if maker, case .code(let c) = await TripCodeV148.manage(TripCodeV148.openAction(group.id), group: group, context: context) { code = c }
        }
        // 設定の シートなど ほかで 作り直した 時も、前の KEY の QR を 出しつづけない
        .onReceive(NotificationCenter.default.publisher(for: .tripKeyRegenerated)) { n in
            guard (n.object as? UUID) == group.id else { return }
            Task { await reload() }
        }
    }

    /// 作り直した あと:新しい KEY の リンクで QR を 読みなおす。コードは 作り直せて いれば 新しい 物、だめなら 出さない
    private func reload() async {
        code = TripCodeV148.cached(group.id) ?? ""
        if let r = await TripLinkV143.resolve(group: group, me: me, context: context) { resolved = r }
    }

    /// 作った 人だけ(止めた あとは「作り直す」だけ)。
    /// 作り直す = KEY(lattag-server)を 新しく → 前の KEY ・ /t/<前の KEY> の リンク ・ QR は 止まる(前は 前の 版の コードだけ 変えて いて、QR と KEY は 変わらなかった)
    private var codeActions: [SelfQRChekiV92View.CodeAction] {
        guard maker else { return [] }
        var items: [SelfQRChekiV92View.CodeAction] = []
        if TripKeyRegenRules.canRegenerate(apiEnabled: TripInviteAPI.enabled, isMaker: maker) {
            items.append(.init(title: TripKeyRegenRules.menuTitle, icon: "arrow.triangle.2.circlepath", destructive: true,
                               confirm: (TripKeyRegenRules.confirmTitle, TripKeyRegenRules.confirmMessage, TripKeyRegenRules.confirmButton)) {
                guard !regenBusy else { return TripKeyRegenRules.busyNote }        // 2回 押しても 1回だけ
                regenBusy = true
                defer { regenBusy = false }
                let o = await TripCodeV148.regenerateKey(group: group, context: context)
                if case .done = o { await reload(); LTHaptics.play(.success) } else { LTHaptics.play(.warning) }
                return TripKeyRegenRules.note(o)
            })
        }
        if !code.isEmpty {
            items.append(.init(title: String(localized: "コードを止める"), icon: "nosign", destructive: true) {
                if case .stopped = await TripCodeV148.manage("revoke", group: group, context: context) { code = ""; return String(localized: "コードを止めました") }
                return String(localized: "止められませんでした")
            })
        }
        return items
    }
}
