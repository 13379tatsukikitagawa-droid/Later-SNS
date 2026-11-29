import SwiftUI

// v143 Phase 3:現像中(見本 49)。大見出し「DEVELOPING」+「あしたの9:00に見られる」。
// 写真の 中身は 見せず、色づく 様子だけ(1時間に 1段)。撮った 時刻 → あした 9:00 の 線。
// さわると 小さく ゆれて「まだ見られません」(warning)。見ると「ふわ…」(developingPeek)。

enum DevelopingRulesV143 {
    /// 次の 9:00(撮った 時刻より あとの 最初の 9:00)
    static func nextOpen(after date: Date, calendar: Calendar = .current) -> Date {
        let nine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
        return nine > date ? nine : (calendar.date(byAdding: .day, value: 1, to: nine) ?? nine.addingTimeInterval(86400))
    }

    /// 色づきの 段(1時間に 1段)。0〜1。撮った 時刻 → ひらく 時刻
    static func stage(shot: Date, now: Date, calendar: Calendar = .current) -> Double {
        let open = nextOpen(after: shot, calendar: calendar)
        let total = open.timeIntervalSince(shot)
        guard total > 0, now < open else { return 1 }
        let hours = max(1, (total / 3600).rounded(.up))
        let elapsedHours = floor(max(0, now.timeIntervalSince(shot)) / 3600)
        return min(1, elapsedHours / hours)
    }

    /// 線の 上の つまみの 位置(なめらか)。0〜1
    static func line(shot: Date, now: Date, calendar: Calendar = .current) -> Double {
        let total = nextOpen(after: shot, calendar: calendar).timeIntervalSince(shot)
        guard total > 0 else { return 1 }
        return min(1, max(0.02, now.timeIntervalSince(shot) / total))
    }
}

struct DevelopingV143View: View {
    var shots: [Date]
    var now: Date = Date()
    var onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0
    @State private var scrollID: Int? = 0
    @State private var shakeX: CGFloat = 0
    @State private var message: String?

    private var sorted: [Date] { shots.sorted() }
    private var count: Int { max(1, sorted.count) }
    private var shot: Date? { sorted.indices.contains(page) ? sorted[page] : sorted.last }

    var body: some View {
        GeometryReader { g in
            let compact = g.size.height < 720
            VStack(spacing: 0) {
                topBar
                VStack(alignment: .leading, spacing: 4) {
                    DisplayTitle(text: "Developing", size: compact ? 54 : 64)
                    Text("あしたの9:00に見られる").font(LTFont.ui(15, weight: .heavy)).foregroundStyle(LTColor.ink2)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(.top, 8)
                pager(small: compact)
                dots.padding(.top, 6)
                if let shot {
                    Text("\(HomeV134Rules.clock(shot))に撮った").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2).padding(.top, 10)
                    line(shot: shot).padding(.horizontal, 26).padding(.top, 14)
                    countdown(shot: shot).padding(.top, compact ? 8 : 16)
                }
                Spacer(minLength: 0)
            }
            .frame(width: g.size.width, height: g.size.height)
            .overlay(alignment: .top) {
                if let message {
                    Text(message).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 38)
                        .ltGlass(in: Capsule()).padding(.top, 70).transition(.opacity)
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { LTHaptics.play(.developingPeek) }
    }

    // MARK: 上

    private var topBar: some View {
        HStack {
            Button { LTHaptics.play(.sheet); onClose() } label: {
                Image(systemName: "chevron.down").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44)
                    .background(LTColor.surface3, in: Circle())
            }.buttonStyle(PressShrinkStyle()).accessibilityLabel("とじる")
            Spacer()
            Text("今日のフィルム").font(LTFont.ui(17, weight: .heavy)).foregroundStyle(.white)
            Spacer()
            Text("\(min(page + 1, count))/\(count)").font(LTFont.display(22)).foregroundStyle(LTColor.ink2).frame(width: 44, alignment: .trailing)
        }.padding(.horizontal, 16).frame(height: 56)
    }

    // MARK: チェキ(横に めくる)。中身は 見せない(ミルク色が 少しずつ 色づく)

    private func pager(small: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(0..<count, id: \.self) { i in
                    cheki(i, small: small).id(i)
                        .scrollTransition(axis: .horizontal) { c, ph in c.scaleEffect(ph.isIdentity ? 1 : 0.92).opacity(ph.isIdentity ? 1 : 0.55) }
                }
            }.scrollTargetLayout().padding(.horizontal, 46)
        }
        .scrollTargetBehavior(.viewAligned).scrollPosition(id: $scrollID).scrollClipDisabled()
        .padding(.top, small ? 6 : 14)
        .onChange(of: scrollID) { _, new in
            guard let new, new != page else { return }
            LTHaptics.play(.select); page = new
        }
    }

    private func cheki(_ i: Int, small: Bool) -> some View {
        let shotAt = sorted.indices.contains(i) ? sorted[i] : nil
        let stage = shotAt.map { DevelopingRulesV143.stage(shot: $0, now: now) } ?? 0
        let w: CGFloat = small ? 230 : 262
        let photoW = w - 24
        return VStack(spacing: 0) {
            ZStack {
                LinearGradient(colors: [LTColor.milkTop, LTColor.milkBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                // 色づき:1時間に 1段。写真の 色は 使わない(中身は 見えない)
                LinearGradient(colors: [Color(hex6: 0xC9A98A).opacity(0.0 + 0.45 * stage), Color(hex6: 0x8C8FA6).opacity(0.0 + 0.35 * stage)], startPoint: .top, endPoint: .bottom)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.8), value: stage)
            }
            .frame(width: photoW, height: photoW * 4 / 3).clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            .padding(.top, 12)
            HStack {
                if let shotAt { Text(HomeV134Rules.clock(shotAt)).font(LTFont.stamp(12)).foregroundStyle(Color(hex6: 0x7A766D)) }
                Spacer()
                DateStamp(text: HomeV134Rules.stamp(shotAt ?? now), size: 12)
            }.padding(.horizontal, 14).frame(height: 40)
        }
        .frame(width: w)
        .background(RoundedRectangle(cornerRadius: LTRadius.cheki, style: .continuous).fill(LTColor.chekiFrame).shadow(color: .black.opacity(0.7), radius: 24, y: 16))
        .offset(x: i == page ? shakeX : 0)
        .contentShape(Rectangle())
        .onTapGesture { touch() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(i + 1)枚目。あしたの9:00に見られます")
        .accessibilityHint("まだ見られません")
    }

    /// さわる:小さく ゆれて「まだ見られません」(できない:トン、トン)
    private func touch() {
        LTHaptics.play(.warning)
        withAnimation(.easeOut(duration: 0.4)) { message = "まだ見られません" }
        if !reduceMotion {
            withAnimation(.linear(duration: 0.05)) { shakeX = -7 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { withAnimation(.linear(duration: 0.07)) { shakeX = 7 } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { withAnimation(.linear(duration: 0.07)) { shakeX = -4 } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.19) { withAnimation(.linear(duration: 0.06)) { shakeX = 0 } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation(.easeOut(duration: 0.3)) { message = nil } }
    }

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(i == page ? Color.white : Color.white.opacity(0.25)).frame(width: i == page ? 38 : 9, height: 9)
            }
        }.accessibilityHidden(true)
    }

    // MARK: 線 ・ 残り

    private func line(shot: Date) -> some View {
        let k = DevelopingRulesV143.line(shot: shot, now: now)
        return VStack(spacing: 6) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14)).frame(height: 4)
                    Capsule().fill(LinearGradient(colors: [Color.white.opacity(0.9), Color.white.opacity(0.4)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(8, g.size.width * k), height: 4)
                    Circle().fill(.white).frame(width: 22, height: 22).shadow(color: .white.opacity(0.6), radius: 6)
                        .offset(x: max(0, g.size.width * k - 11))
                }.frame(maxHeight: .infinity)
            }.frame(height: 24)
            HStack {
                Text(HomeV134Rules.clock(shot)).font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
                Spacer()
                Text("あした 9:00").font(LTFont.ui(12.5, weight: .semibold)).foregroundStyle(LTColor.ink2)
            }
        }.accessibilityHidden(true)
    }

    private func countdown(shot: Date) -> some View {
        let open = DevelopingRulesV143.nextOpen(after: shot)
        return VStack(spacing: 4) {
            Text(timerInterval: now...max(open, now.addingTimeInterval(1)), countsDown: true).font(LTFont.display(72)).monospacedDigit()
                .foregroundStyle(LinearGradient(colors: [.white, LTColor.tagGray], startPoint: .top, endPoint: .bottom)).lineLimit(1).minimumScaleFactor(0.6)
            Text("見られるまで").font(LTFont.ui(14, weight: .heavy)).foregroundStyle(LTColor.ink2)
        }.frame(maxWidth: .infinity)
    }
}
