import SwiftUI
import UIKit

// v148 S5:プロフィールを BeReal の 順番に。見本:design/v148(lattag_v148.html)の「変えたこと」と「数字」。
// ・大きな チェキ(幅 240)→ @ID → タグ → [編集][送る][QR] → [Friends] → Pinned(3枚の 列)→ Memories(この14日)→ 「2026年11月から」
// ・Pinned / Memories の 見出しは 22pt。右の「Friendだけ」「自分だけ」と 同じ 行で、下の 線を そろえる(左右 20pt)

struct SectionHeadV148: View {
    var title: String
    var note: String
    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            Text(title).font(LTFont.display(22)).foregroundStyle(.white)
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: "lock").font(.system(size: 12, weight: .semibold))
                Text(note).font(LTFont.ui(12, weight: .heavy))
            }.foregroundStyle(LTColor.ink2)
        }
        .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 12)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

/// ピンの 3枚の 列(まわる 舞台は やめた)。右下に 日付。空いて いる 所は 点線の「＋」(自分の 時だけ・最初の 1つは ライム)
struct PinRowV147: View {
    let owner: String
    let pins: [PinnedPhotoV147]
    var editable = false
    var liftedPinID: String?
    let namespace: Namespace.ID
    var onOpen: (Int) -> Void
    var onAdd: () -> Void = {}

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in
                    if i < pins.count { cell(pins[i], i) }
                    else { empty(first: i == pins.count) }
                }
            }
            .padding(.horizontal, 20)
            if pins.isEmpty {
                Text(editable ? "のせた写真から、3枚まで" : "まだ、ピンした写真はありません").font(LTFont.ui(12.5, weight: .bold)).foregroundStyle(LTColor.ink2)
            }
        }
    }

    private func cell(_ p: PinnedPhotoV147, _ i: Int) -> some View {
        Button { onOpen(i) } label: {
            PinPhotoV147(photoID: p.id).aspectRatio(3.0 / 4.0, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    Text(PinFormatV147.day(p.takenAt)).font(LTFont.stamp(10)).foregroundStyle(LTColor.stamp).shadow(color: .black.opacity(0.6), radius: 2).padding(.trailing, 8).padding(.bottom, 7)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .matchedGeometryEffect(id: "pin-\(owner)-\(p.id)", in: namespace, isSource: liftedPinID != p.id)
                .opacity(liftedPinID == p.id ? 0 : 1)
        }
        .buttonStyle(PressScaleV147(scale: 0.97))
        .accessibilityLabel("\(PinFormatV147.day(p.takenAt))の写真。大きく見る")
    }

    @ViewBuilder private func empty(first: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        if editable {
            Button { LTHaptics.play(.sheet); onAdd() } label: {
                shape.strokeBorder(first ? LTColor.lime.opacity(0.45) : Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .overlay {
                        Circle().fill(first ? LTColor.lime : Color.white.opacity(0.1)).frame(width: first ? 44 : 36, height: first ? 44 : 36)
                            .overlay(Image(systemName: "plus").font(.system(size: first ? 20 : 16, weight: .bold)).foregroundStyle(first ? LTColor.limeInk : LTColor.ink2))
                    }
            }.buttonStyle(PressScaleV147(scale: 0.97)).accessibilityLabel("ピンを足す")
        } else {
            shape.strokeBorder(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).aspectRatio(3.0 / 4.0, contentMode: .fit).accessibilityHidden(true)
        }
    }
}

/// この14日(7×2)。写真の ある 日は 押すと その 日の シート。今日は 現像中の マス(写真は 出さない)
struct MemoriesStripV148: View {
    var dayInfo: (Date) -> ProfileDayInfoV143
    var monthWord: String                 // 「11月、312時間待った」(F-Z-12)
    var onDay: (Date) -> Void
    var onDevelop: () -> Void
    var onAll: () -> Void
    /// F-E-05:まだ ひらいて いない 日を 押した 時(呼ぶ 側が その 日の 1行を 出す)
    var onLocked: (ProfileDayInfoV143) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var blink = false

    private var days: [Date] {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        return (0..<14).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
    }

    var body: some View {
        VStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(days, id: \.self) { d in cell(d) }
            }.padding(.horizontal, 20)
            HStack {
                Text(monthWord).font(LTFont.ui(13, weight: .heavy)).foregroundStyle(LTColor.ink2)
                Spacer()
                Button { LTHaptics.play(.sheet); onAll() } label: {
                    HStack(spacing: 4) { Text("ぜんぶ見る"); Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)) }
                        .font(LTFont.ui(13, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 12).frame(minHeight: 44)
                }.buttonStyle(PressScaleV147())
            }.padding(.horizontal, 20)
        }
        .onAppear { guard !reduceMotion else { return }; withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { blink = true } }
    }

    @ViewBuilder private func cell(_ d: Date) -> some View {
        let cal = Calendar.current
        let info = dayInfo(d)
        let n = cal.component(.day, from: d)
        let isToday = cal.isDateInToday(d)
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Button {
            if isToday { onDevelop() } else if info.kind == .photo { LTHaptics.play(.select); onDay(d) }
            else if info.kind == .locked { NotYetV171.touch(); onLocked(info) }                                          // F-Z-15:まだ ひらかない 日は knock                                     // F-E-05
            else { LTHaptics.play(.warning) }
        } label: {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if isToday { Color(red: 201 / 255, green: 212 / 255, blue: 207 / 255) }                       // うす灰緑の 膜(写真は 出さない)
                    else if info.kind == .photo, let c = info.cover { Image(uiImage: c).resizable().scaledToFill() }
                    else if info.kind == .locked { LockedDayFaceV170() }                                                    // F-E-05:鍵
                    else { Color(hex6: 0x0E0E10) }
                }.frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit).clipped()
                Text("\(n)").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(isToday ? Color(white: 0.2) : (info.kind == .photo ? .white : info.kind == .locked ? LTColor.paperInk2 : LTColor.ink2)).padding(6)
                if isToday {
                    Circle().fill(Color(hex6: 0xFF9A3C)).frame(width: 6, height: 6).opacity(blink ? 0.35 : 1)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(6)
                }
            }
            .clipShape(shape).overlay(shape.strokeBorder(isToday ? Color.white : .clear, lineWidth: 1.5))
        }.buttonStyle(.plain)
        .accessibilityLabel(isToday ? "今日。現像中" : "\(cal.component(.month, from: d))月\(n)日" + (info.kind == .photo ? "。写真\(info.count)枚" : info.kind == .locked ? "。\(info.lockedLine)" : ""))
    }
}
