import SwiftUI

// 段階109:デコる 画面(友だちの のせた 写真に 貼る)。全画面の 写真 + 下の トレー(スタンプ ・ 文字 ・ ペン)。
// 動かす ・ つまんで 大きさ ・ ひねって 角度 ・ 下の ごみ箱へ 運ぶと 消える ・ もとに戻す。完了で 送る(1人 3つ / 写真 ・ 写真ごと 30)。
// ライムは「完了」1つ ・ 押せる 所は 44pt 以上 ・ 動きは scale / offset / opacity / rotation だけ ・ バイブは 置く = pop ・ えらぶ = tick。

/// デコる 画面を ひらく 1回分(item で 出す:ひらく 時の 値を そのまま わたす)
struct DecoSessionS109: Identifiable {
    let id = UUID()
    var shotID: String
    var mode: PostDecoEditorS109.Mode = .stamps
    var drafts: [PostDecoS109] = []
}

struct PostDecoEditorS109: View {
    enum Mode: String, CaseIterable { case stamps, text, pen }

    let shotID: String
    let image: UIImage?
    let date: Date?
    /// 今 ある デコ(ほかの 人 + 前に 自分が 貼った 分 ・ ここでは 動かさない)
    let existing: [PostDecoS109]
    var onClose: (_ sent: Bool) -> Void
    var initialMode: Mode = .stamps
    var initialPieces: [PostDecoS109] = []

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pieces: [PostDecoS109] = []
    @State private var history: [[PostDecoS109]] = []
    @State private var selected: String?
    @State private var mode: Mode = .stamps
    @State private var color: DecoColorS109?
    @State private var draft = ""
    @State private var textStyle: DecoTextStyleS109 = .sticker
    @FocusState private var typing: Bool
    @State private var penPoints: [CGPoint] = []
    @State private var dragStart: CGPoint?
    @State private var pinchBase: (scale: Double, rot: Double)?
    @State private var dragging = false
    @State private var overTrash = false
    @State private var sending = false
    @State private var confirmDiscard = false
    @State private var toast = LTToastCenter()
    @State private var clientID = DirectMessages.newClientID()
    @State private var started = false
    private var store: PostDecoStoreS109 { PostDecoStoreS109.shared }

    private var remaining: Int { DecoRulesS109.remaining(existing: existing, drafts: pieces.count) }
    private var mineFull: Bool { existing.filter(\.mine).count + pieces.count >= DecoRulesS109.perAuthor }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            canvas
                .padding(.horizontal, typing ? 40 : 0)
                .frame(maxHeight: .infinity)
            tray
        }
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .ltToastHost(.underBar, center: toast)
        .confirmationDialog(LTCopy.s109DecoDiscardTitle, isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button(LTCopy.s109DecoDiscardOk, role: .destructive) { onClose(false) }
            Button(LTCopy.s109DecoDiscardKeep, role: .cancel) {}
        }
        .onAppear {
            guard !started else { return }
            started = true
            mode = initialMode
            pieces = initialPieces
            selected = initialPieces.last?.id
        }
        .accessibilityAction(.escape) { cancel() }
    }

    // MARK: 上

    private var topBar: some View {
        HStack(spacing: 4) {
            Button(LTCopy.s109DecoCancel) { cancel() }
                .font(LTFont.ui(16, weight: .bold)).foregroundStyle(LTColor.ink)
                .frame(minWidth: 64, minHeight: 44).contentShape(Rectangle())
                .buttonStyle(.lt(.button))
                .accessibilityIdentifier("deco.cancel")
            Spacer(minLength: 4)
            Text(LTCopy.s109DecoLeft(count: "\(remaining)"))
                .font(LTFont.ui(15, weight: .semibold)).foregroundStyle(remaining == 0 ? LTColor.ink2 : LTColor.ink)
                .monospacedDigit().contentTransition(.numericText()).animation(.snappy, value: remaining)
                .accessibilityIdentifier("deco.left")
            Spacer(minLength: 4)
            Button { undo() } label: {
                Image(systemName: "arrow.uturn.backward").font(LTFont.fixed(18, weight: .semibold))
                    .foregroundStyle(history.isEmpty ? LTColor.ink2.opacity(0.5) : LTColor.ink)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.lt(.button))
            .disabled(history.isEmpty)
            .accessibilityLabel(LTCopy.s109DecoUndo)
            .accessibilityIdentifier("deco.undo")
            Button { send() } label: {
                Group {
                    if sending { ProgressView().tint(LTColor.limeInk) }
                    else { Text(LTCopy.s109DecoDone).font(LTFont.ui(17, weight: .semibold)).foregroundStyle(LTColor.limeInk) }
                }
                .padding(.horizontal, 18).frame(minWidth: 76, minHeight: 44)
                .background(LTColor.lime, in: Capsule())                   // ライムは ここ 1つ
                .opacity(pieces.isEmpty ? 0.45 : 1)
            }
            .buttonStyle(PopPressStyle(haptic: nil))
            .disabled(sending)
            .accessibilityIdentifier("deco.done")
        }
        .padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 10)
    }

    // MARK: 写真

    private var canvas: some View {
        GeometryReader { g in
            let size = g.size
            ZStack {
                LTColor.surface2
                if let image { Image(uiImage: image).resizable().scaledToFill().frame(width: size.width, height: size.height).clipped() }
                DecoLayerS109(decos: existing, date: date)
                    .opacity(0.9)
                ForEach(pieces) { p in piece(p, size: size) }
                if mode == .pen { penPad(size) }
                if dragging { trash(size) }
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(name: "decoCanvas")
            .contentShape(Rectangle())
            .onTapGesture { if typing { typing = false } else if selected != nil { selected = nil } }
            .simultaneousGesture(pinch)
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: LTRadius.photo, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deco.canvas")
    }

    private func piece(_ p: PostDecoS109, size: CGSize) -> some View {
        let isSel = selected == p.id
        return DecoPieceViewS109(kind: p.kind, unit: size.width, date: date)
            .padding(8)
            .overlay {
                if isSel {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: 1.5 / max(0.4, CGFloat(p.scale)), dash: [5, 4]))
                }
            }
            .shadow(color: .black.opacity(0.28), radius: 3, y: 2)
            .scaleEffect(p.scale * (dragging && isSel && overTrash ? 0.6 : 1))
            .rotationEffect(.degrees(p.rot))
            .opacity(dragging && isSel && overTrash ? 0.6 : 1)
            .contentShape(Rectangle())
            .position(DecoRulesS109.point(p, in: size))
            .transition(reduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity))
            .gesture(drag(p, size: size))
            .onTapGesture { select(p.id) }
            .accessibilityElement()
            .accessibilityLabel(p.kind.spoken)
            .accessibilityAddTraits(isSel ? [.isSelected, .isButton] : .isButton)
            .accessibilityAction(named: LTCopy.s109DecoRemove) { remove(p.id) }
            .accessibilityIdentifier("deco.piece")
    }

    private static func trashRect(_ size: CGSize) -> CGRect { CGRect(x: size.width / 2 - 44, y: size.height - 100, width: 88, height: 88) }

    private func trash(_ size: CGSize) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "trash").font(LTFont.fixed(20, weight: .bold)).foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(Color.black.opacity(overTrash ? 0.8 : 0.5), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(overTrash ? 0.9 : 0.35), lineWidth: 1.5))
                .scaleEffect(overTrash ? 1.18 : 1)
            Text(LTCopy.s109DecoTrash).font(LTFont.ui(11, weight: .semibold)).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 2)
        }
        .position(x: size.width / 2, y: size.height - 58)
        .allowsHitTesting(false)
        .transition(.opacity)
        .animation(.snappy(duration: 0.18), value: overTrash)
    }

    private func drag(_ p: PostDecoS109, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named("decoCanvas"))
            .onChanged { v in
                guard let i = pieces.firstIndex(where: { $0.id == p.id }) else { return }
                if dragStart == nil {
                    pushHistory()
                    dragStart = DecoRulesS109.point(pieces[i], in: size)
                    if selected != p.id { selected = p.id; Haptics.play(.tick) }
                    withAnimation(.easeOut(duration: 0.15)) { dragging = true }
                }
                let s = dragStart ?? .zero
                let n = DecoRulesS109.normalized(CGPoint(x: s.x + v.translation.width, y: s.y + v.translation.height), in: size)
                pieces[i].x = n.x; pieces[i].y = n.y
                let over = Self.trashRect(size).contains(v.location)
                if over != overTrash { overTrash = over; if over { Haptics.play(.click) } }
            }
            .onEnded { _ in
                if overTrash { remove(p.id, pushing: false) }
                dragStart = nil
                overTrash = false
                withAnimation(.easeOut(duration: 0.15)) { dragging = false }
            }
    }

    private var pinch: some Gesture {
        MagnifyGesture().simultaneously(with: RotateGesture())
            .onChanged { v in
                guard let id = selected, let i = pieces.firstIndex(where: { $0.id == id }) else { return }
                if pinchBase == nil { pushHistory(); pinchBase = (pieces[i].scale, pieces[i].rot) }
                let b = pinchBase ?? (1, 0)
                let m = Double(v.first?.magnification ?? 1)
                let r = v.second?.rotation.degrees ?? 0
                pieces[i] = DecoRulesS109.clamped({ var x = pieces[i]; x.scale = b.scale * m; x.rot = b.rot + r; return x }())
            }
            .onEnded { _ in pinchBase = nil }
    }

    /// ペン:写真の 上を なぞる(はなすと 1つの デコ)
    private func penPad(_ size: CGSize) -> some View {
        ZStack {
            Color.clear.contentShape(Rectangle())
            if penPoints.count > 1 {
                Path { path in path.addLines(penPoints) }
                    .stroke(currentColor(.pink).color, style: StrokeStyle(lineWidth: size.width * 0.014, lineCap: .round, lineJoin: .round))
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("decoCanvas"))
                .onChanged { v in
                    if penPoints.isEmpty {
                        guard remaining > 0 else { return }
                        Haptics.play(.tick)
                    }
                    if let last = penPoints.last, hypot(last.x - v.location.x, last.y - v.location.y) < 1.5 { return }
                    penPoints.append(CGPoint(x: min(size.width, max(0, v.location.x)), y: min(size.height, max(0, v.location.y))))
                }
                .onEnded { _ in commitPen(size) }
        )
        .onAppear { if remaining == 0 { full() } }
    }

    // MARK: 下の トレー

    private var tray: some View {
        VStack(spacing: 10) {
            colors
            Group {
                switch mode {
                case .stamps: stampGrid
                case .text: textRow
                case .pen:
                    Text(LTCopy.s109DecoPenHint).font(LTFont.ui(14, weight: .bold)).foregroundStyle(LTColor.ink2)
                        .frame(maxWidth: .infinity, minHeight: 112)
                }
            }
            modes
        }
        .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 6)
        .background(LTColor.surface2.opacity(0.0))
    }

    private var modes: some View {
        HStack(spacing: 6) {
            ForEach(Mode.allCases, id: \.self) { m in
                Button {
                    guard mode != m else { return }
                    Haptics.play(.sel)
                    mode = m
                    typing = m == .text
                } label: {
                    Label(title(m), systemImage: icon(m)).labelStyle(.titleAndIcon)
                        .font(LTFont.ui(15, weight: .semibold))
                        .foregroundStyle(mode == m ? LTColor.ink : LTColor.ink2)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(mode == m ? LTColor.surface3 : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.lt(.button))
                .accessibilityAddTraits(mode == m ? .isSelected : [])
                .accessibilityIdentifier("deco.mode.\(m.rawValue)")
            }
        }
    }

    private func title(_ m: Mode) -> String { switch m { case .stamps: LTCopy.s109DecoStamps; case .text: LTCopy.s109DecoText; case .pen: LTCopy.s109DecoPen } }
    private func icon(_ m: Mode) -> String { switch m { case .stamps: "star"; case .text: "textformat"; case .pen: "scribble" } }

    private var colors: some View {
        HStack(spacing: 2) {
            ForEach(DecoColorS109.allCases, id: \.self) { c in
                let on = selectedColor == c
                Button { pickColor(c) } label: {
                    Circle().fill(c.color).frame(width: 26, height: 26)
                        .overlay(Circle().strokeBorder(.black.opacity(0.25), lineWidth: 1))
                        .padding(3)
                        .overlay(Circle().strokeBorder(.white, lineWidth: on ? 2 : 0))
                        .frame(width: 44, height: 44).contentShape(Circle())
                }
                .buttonStyle(.lt(.button))
                .accessibilityLabel(LTCopy.s109DecoColorA11y(color: c.label))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var selectedColor: DecoColorS109? {
        if let id = selected, let p = pieces.first(where: { $0.id == id }) { return p.kind.color }
        return color
    }

    private var stampGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 4) {
            ForEach(DecoStampS109.allCases, id: \.self) { s in
                Button { place(.stamp(s, currentColor(s.defaultColor))) } label: {
                    DecoPieceViewS109(kind: .stamp(s, currentColor(s.defaultColor)), unit: s.isWord || s == .date ? 230 : 160, date: date)
                        .frame(width: 54, height: 50)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PopPressStyle(haptic: nil))
                .disabled(remaining == 0)
                .opacity(remaining == 0 ? 0.4 : 1)
                .accessibilityLabel(s.label)
                .accessibilityIdentifier("deco.stamp.\(s.rawValue)")
            }
        }
        .frame(minHeight: 112)
    }

    private var textRow: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                TextField(LTCopy.s109DecoTextPlaceholder, text: $draft)
                    .font(LTFont.ui(17, weight: .bold)).foregroundStyle(LTColor.ink)
                    .focused($typing)
                    .submitLabel(.done)
                    .onSubmit { addText() }
                    .onChange(of: draft) { _, v in let l = DecoRulesS109.limitTyping(v); if l != v { draft = l } }
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(LTColor.surface3, in: Capsule())
                    .accessibilityIdentifier("deco.text.field")
                Button { addText() } label: {
                    Text(LTCopy.s109DecoTextAdd).font(LTFont.ui(15, weight: .semibold)).foregroundStyle(LTColor.ink)
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(LTColor.surface3, in: Capsule())
                }
                .buttonStyle(.lt(.button))
                .disabled(DecoRulesS109.cleanText(draft) == nil || remaining == 0)
                .accessibilityIdentifier("deco.text.add")
            }
            HStack(spacing: 6) {
                ForEach([DecoTextStyleS109.sticker, .pen], id: \.self) { st in
                    Button { Haptics.play(.sel); textStyle = st; restyleSelected(st) } label: {
                        Text(st == .pen ? LTCopy.s109DecoTextStylePen : LTCopy.s109DecoTextStyleSticker)
                            .font(st == .pen ? LTFont.hand(16) : LTFont.ui(14, weight: .black))
                            .foregroundStyle(textStyle == st ? LTColor.ink : LTColor.ink2)
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .overlay(Capsule().strokeBorder(textStyle == st ? LTColor.ink.opacity(0.6) : LTColor.hairline, lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.lt(.button))
                    .accessibilityAddTraits(textStyle == st ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
        }
        .frame(minHeight: 112, alignment: .top)
    }

    // MARK: 動き

    private func currentColor(_ fallback: DecoColorS109) -> DecoColorS109 { color ?? fallback }

    private func pushHistory() {
        history.append(pieces)
        if history.count > 40 { history.removeFirst() }
    }

    private func full() {
        Haptics.play(.warn)
        toast.show(mineFull ? LTCopy.s109DecoMineFull : LTCopy.s109DecoFull, kind: .error)
    }

    private func place(_ kind: DecoKindS109) {
        guard remaining > 0 else { full(); return }
        pushHistory()
        let k = Double(pieces.count)
        let p = DecoRulesS109.clamped(PostDecoS109(id: UUID().uuidString, kind: kind, x: 0.5 + (k == 1 ? -0.14 : k == 2 ? 0.14 : 0), y: 0.42 + k * 0.08,
                                                    scale: 1, rot: DecoRulesS109.tilt()))
        Haptics.play(.pop)
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : LTMotion.tap) { pieces.append(p) }
        selected = p.id
    }

    private func addText() {
        guard let t = DecoRulesS109.cleanText(draft) else { return }
        place(.text(t, textStyle, currentColor(textStyle == .pen ? .white : .sun)))
        draft = ""
        typing = false
    }

    private func commitPen(_ size: CGSize) {
        defer { penPoints = [] }
        guard remaining > 0, let r = DecoRulesS109.penPiece(penPoints, in: size) else { return }
        pushHistory()
        let p = PostDecoS109(id: UUID().uuidString, kind: .pen(r.points, width: 2, currentColor(.pink)), x: r.center.x, y: r.center.y, scale: 1, rot: 0)
        pieces.append(p)
        Haptics.play(.pop)
    }

    private func select(_ id: String) {
        guard selected != id else { return }
        Haptics.play(.tick)
        selected = id
    }

    private func pickColor(_ c: DecoColorS109) {
        Haptics.play(.sel)
        color = c
        guard let id = selected, let i = pieces.firstIndex(where: { $0.id == id }), pieces[i].kind.color != c else { return }
        pushHistory()
        pieces[i].kind = pieces[i].kind.recolored(c)
    }

    private func restyleSelected(_ st: DecoTextStyleS109) {
        guard let id = selected, let i = pieces.firstIndex(where: { $0.id == id }), case .text(let t, let old, let c) = pieces[i].kind, old != st else { return }
        pushHistory()
        pieces[i].kind = .text(t, st, c)
    }

    private func remove(_ id: String, pushing: Bool = true) {
        if pushing { pushHistory() }
        Haptics.play(.soft)
        withAnimation(.easeOut(duration: 0.18)) { pieces.removeAll { $0.id == id } }
        if selected == id { selected = nil }
    }

    private func undo() {
        guard let prev = history.popLast() else { return }
        Haptics.play(.tick)
        withAnimation(.easeOut(duration: 0.15)) { pieces = prev }
        if let s = selected, !prev.contains(where: { $0.id == s }) { selected = nil }
    }

    private func cancel() {
        if pieces.isEmpty { onClose(false) } else { confirmDiscard = true }
    }

    private func send() {
        guard !sending else { return }
        guard !pieces.isEmpty else { onClose(false); return }
        sending = true
        typing = false
        Task { @MainActor in
            let r = await store.send(shotID, pieces: pieces, clientID: clientID, seed: existing)
            sending = false
            switch r {
            case .ok: Haptics.play(.success); onClose(true)
            case .gone:
                Haptics.play(.warn); toast.show(LTCopy.s109DecoGone, kind: .error)
                try? await Task.sleep(for: .seconds(1.2)); onClose(false)
            case .full: full()
            case .limited: Haptics.play(.warn); toast.show(LTCopy.s109DecoLimited, kind: .error)
            case .failed: Haptics.play(.warn); toast.show(LTCopy.s109DecoFailed, kind: .error)
            }
        }
    }
}
