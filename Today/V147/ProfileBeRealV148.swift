import SwiftUI
import UIKit

// v148 S5:プロフィールを BeReal の 順番に。見本:design/v148(lattag_v148.html)の「変えたこと」と「数字」。
// ・大きな チェキ(幅 240)→ @ID → タグ → [編集][送る][QR] → [Friends] → Pinned(3枚の 列)→ Memories(この14日)→ 「2026年11月から」
// ・Pinned / Memories の 見出しは 22pt。右の「Friendだけ」「自分だけ」と 同じ 行で、下の 線を そろえる(左右 20pt)

/// 段階100:プロフィールの 見出しは 全部 これ 1つ(Today ・ Pinned ・ Memories)。S116A:Apple の 見出しと 同じ SF Pro 太字 22 ・ 右に 小さな 鍵 + 1行(無ければ 出さない)。
/// 上 32 ・ 下 12 ・ 左右 20(どの 見出しも 同じ リズム)
struct SectionHeadV148: View {
    var title: String
    var note: String = ""
    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            Text(title).font(LTFont.ui(SectionHeadRulesS100.titleSize, weight: .bold)).foregroundStyle(.white)
            Spacer()
            if !note.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "lock").font(LTFont.fixed(11, weight: .semibold))
                    Text(note).font(LTFont.ui(12, weight: .semibold))
                }.foregroundStyle(LTColor.ink2)
            }
        }
        .padding(.horizontal, 20).padding(.top, SectionHeadRulesS100.top).padding(.bottom, SectionHeadRulesS100.bottom)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

enum SectionHeadRulesS100 {
    static let titleSize: CGFloat = 22
    static let top: CGFloat = 32
    static let bottom: CGFloat = 12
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
                // 段階20(F-G-11):空きは 共通の 空の 部品(点線の 枠 ・ 番号の 丸 ・ 行動は 最初の 空きの 1つ だけ)
                ForEach(Array(EmptySlotRulesV171.slots(total: 3, filled: pins.count, canAct: editable).enumerated()), id: \.offset) { _, slot in
                    switch slot {
                    case .filled(let i): cell(pins[i], i)
                    case .action: addSlot
                    case .number(let n): EmptySlotFrameV171(number: n, cornerRadius: 12)
                    }
                }
            }
            .padding(.horizontal, 20)
            if EmptySlotRulesV171.showsLine(filled: pins.count) {
                EmptyStateLineV171(text: editable ? LTCopy.emptyPinnedLine : LTCopy.emptyPinnedFriend)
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

    /// 最初の 空き(自分の 時だけ):ライムの「＋」1つ → のせた 写真から えらぶ
    private var addSlot: some View {
        Button { LTHaptics.play(.sheet); onAdd() } label: {
            EmptySlotFrameV171(number: nil, cornerRadius: 12, emphasized: true) {
                Circle().fill(LTColor.lime).frame(width: 44, height: 44)
                    .overlay(Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(LTColor.limeInk))
            }
        }.buttonStyle(PressScaleV147(scale: 0.97)).accessibilityLabel("ピンを足す")
    }
}

/// この14日(7×2)。写真の ある 日は 押すと その 日の シート。今日は 現像中の マス(写真は 出さない)
struct MemoriesStripV148: View {
    var dayInfo: (Date) -> ProfileDayInfoV143
    /// S116A:写真の ある 日の マスは ビューアの ズームの 元
    var zoomNS: Namespace.ID? = nil
    var monthWord: String                 // 「11月、312時間待った」(F-Z-12)
    var onDay: (Date) -> Void
    var onDevelop: () -> Void
    var onAll: () -> Void
    /// F-E-05:まだ ひらいて いない 日を 押した 時(呼ぶ 側が その 日の 1行を 出す)
    var onLocked: (ProfileDayInfoV143) -> Void = { _ in }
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
                    if isToday { LTColor.veil }                                                                       // うす灰緑の 膜(写真は 出さない)
                    else if info.kind == .photo, let c = info.cover { Image(uiImage: c).resizable().scaledToFill() }
                    else if info.kind == .locked { LockedDayFaceV170() }                                                    // F-E-05:鍵
                    else { LTColor.surface1 }
                }.frame(maxWidth: .infinity).aspectRatio(3.0 / 4.0, contentMode: .fit).clipped()
                Text("\(n)").font(LTFont.ui(12, weight: .heavy)).foregroundStyle(isToday ? Color(white: 0.2) : (info.kind == .photo ? .white : info.kind == .locked ? LTColor.paperInk2 : LTColor.ink2)).padding(6)
                if !isToday, info.kind == .photo, info.isVideo { VideoBadge(durationMs: info.videoMs, compact: true).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(4) }   // 段階40
                if isToday {                                                                                         // S116A:点は 止めた まま(くり返し 点滅しない)
                    Circle().fill(LTColor.stamp).frame(width: 6, height: 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(6)
                }
            }
            .clipShape(shape).overlay(shape.strokeBorder(isToday ? Color.white : .clear, lineWidth: 1.5))
            .memoriesZoomSource(MemoriesPrintRulesS104.zoomID(dayKey: ExposureDayStore.dayKey(for: d, calendar: cal)), in: !isToday && info.kind == .photo ? zoomNS : nil, radius: 9)
        }.buttonStyle(.ltPlain)
        .accessibilityLabel(isToday ? String(localized: "今日。") + LTCopy.filmSubShot : String(localized: "\(cal.component(.month, from: d))月\(n)日") + (info.kind == .photo ? String(localized: "。写真\(info.count)枚") : info.kind == .locked ? "。\(info.lockedLine)" : ""))
    }
}
