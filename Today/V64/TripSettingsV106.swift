import PhotosUI
import SwiftData
import SwiftUI

/// v106 §5:Trip の 設定(編集の とき だけ ・ 全画面 シート 1枚)。新しく つくる 流れ(TripNewV143View)は そのまま。
/// パスの 見本が 下の 項目に 合わせて すぐ 変わる。保存 = 名前 ・ 表紙 ・ 日にち ・ 色(`GroupSettingsService.save`)。
/// ぬける / おわる は 今までの 確認 + 演出(GroupLeaveOverlay)に つなぐ。
/// 段階58:券は 共通の TripPass(傾けない)・ ライムは 下の「保存」1つ ・ ラベルは 日本語 ・ 左上は 丸い × ・
/// 「よぶ」は この Trip の 新しい QR(古い 券へは 行かない)・ 知らせは 共通の トースト。
struct TripSettingsV106Sheet: View {
    let group: LaterGroup
    let isHost: Bool
    var onLeave: () -> Void = {}
    var onEnd: () -> Void = {}
    var onClose: () -> Void = {}
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var profiles: [UserProfile]
    @State private var name = ""
    @State private var cover: UIImage?
    @State private var coverData: Data?
    @State private var picker: PhotosPickerItem?
    @State private var chatOn = true
    @State private var hasDates = false
    @State private var color = 0
    @State private var start = Calendar.current.startOfDay(for: Date())
    @State private var end = Calendar.current.startOfDay(for: Date())
    @State private var pulse = false
    @State private var saving = false
    @State private var showQR = false
    @State private var toastCenter = LTToastCenter()
    @State private var pickedID: UUID?
    @State private var regenBusy = false
    @State private var confirmRegen = false
    @FocusState private var focused: Bool

    private var datesChanged: Bool {
        guard hasDates else { return false }
        let cal = Calendar.current
        guard let s = group.tripStart, let e = group.tripEnd else { return true }
        return !cal.isDate(s, inSameDayAs: start) || !cal.isDate(e, inSameDayAs: end)
    }
    private var colorChanged: Bool { color != resolvedColor }
    private var resolvedColor: Int {
        TripHubRules.resolveColors((try? modelContext.fetch(FetchDescriptor<LaterGroup>())) ?? [group])[group.id] ?? 0
    }
    private var changed: Bool { colorChanged || GroupEditRules.canSave(originalName: group.name, name: name, photoChanged: coverData != nil, colorChanged: false) || datesChanged }
    /// 段階63:表紙に えらべるのは ひらいた 写真 だけ(Trip の 写真は 撮った 時に 届く ・ 9:00 まえの 中身は 出さない)
    private var tripPhotos: [LaterPhoto] {
        let now = Date()
        return Array(group.photos.filter { PhotoDevelop.isDeveloped(takenAt: $0.captureDate, now: now) }.sorted { $0.captureDate > $1.captureDate }.prefix(24))
    }
    private var datesText: String {
        guard hasDates else { return "" }
        let f = DateFormatter(); f.dateFormat = "MM.dd"
        return "\(f.string(from: start)) → \(f.string(from: end))"
    }

    var body: some View {
        VStack(spacing: 0) {
            LTNavBar(title: LTCopy.s58SettingsTitle, leading: .close { onClose() })
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    passPreview.padding(.top, 6)
                    coverRow
                    nameRow
                    whenRow
                    colorRow
                    membersRow
                    noticeRow
                    redZone
                }.padding(.horizontal, 16).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // ライムは これ 1つ(変えた 時 だけ)
                PrimaryButton(title: saving ? LTCopy.s54ActionSave + "…" : LTCopy.s54ActionSave, kind: changed ? .lime : .gray, haptic: nil) { save() }
                    .disabled(!changed || saving)
                    .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
                    .background(LTColor.sheet)
            }
        }
        .background(LTColor.sheet.ignoresSafeArea())
        .ltToastHost(.underBar, center: toastCenter)
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $showQR) { TripQRChekiHostV147(group: group, me: UserProfile.current(from: profiles)) { showQR = false } }
        .onAppear {
            name = GroupNameRules.sanitizeInput(group.name)
            cover = group.iconImageData.flatMap { UIImage(data: $0) }
            chatOn = !GroupChatStore.shared.isMuted(group.id)
            if let s = group.tripStart, let e = group.tripEnd { hasDates = true; start = s; end = e }
            color = resolvedColor
        }
        .onChange(of: start) { _, v in if end < v { end = v } }
        .onChange(of: name) { _, v in let c = GroupNameRules.sanitizeInput(v); if c != v { name = c }; bump() }
        .onChange(of: picker) { _, item in
            guard let item else { return }
            Task {
                guard let d = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: d) else { return }
                pickedID = nil; select(img)
            }
        }
    }

    // パスの 見本(共通の TripPass small ・ 傾けない)。表紙を えらぶと 半券に 小さく 出る
    private var passPreview: some View {
        TripPass(size: .small, code: TripV143Rules.destinationCode(name), name: name.isEmpty ? " " : name) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if !datesText.isEmpty { Text(datesText).font(LTFont.stamp(12)).foregroundStyle(LTColor.paperInk2).lineLimit(1) }
                    HStack(spacing: 6) {
                        Circle().fill(PopColor.trip(color)).frame(width: 10, height: 10).overlay(Circle().strokeBorder(LTColor.paperInk.opacity(0.2), lineWidth: 1))
                    }
                }
                Spacer(minLength: 4)
                if let cover {
                    Image(uiImage: cover).resizable().scaledToFill().frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .scaleEffect(pulse ? 1.02 : 1)
        .accessibilityHidden(true)
    }

    private func bump() {
        guard !reduceMotion else { return }
        withAnimation(.easeOut(duration: 0.16)) { pulse = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { withAnimation(LTMotion.tap) { pulse = false } }
    }

    private func label(_ t: String) -> some View { Text(t).font(LTFont.ui(13, weight: .semibold)).foregroundStyle(LTColor.ink2).accessibilityAddTraits(.isHeader) }

    private var field: some Shape { RoundedRectangle(cornerRadius: LTRadius.button, style: .continuous) }

    private var coverRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            label(LTCopy.s58SettingsCover)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    PhotosPicker(selection: $picker, matching: .images) {
                        VStack(spacing: 6) { Image(systemName: "photo.on.rectangle").font(LTFont.fixed(22, weight: .semibold)); Text(LTCopy.s58SettingsPickPhoto).font(LTFont.ui(12, weight: .bold)).multilineTextAlignment(.center) }
                            .foregroundStyle(LTColor.ink).padding(.horizontal, 6).frame(width: 84, height: 112).background(LTColor.surface3, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    ForEach(tripPhotos, id: \.id) { p in
                        let img = V64Images.image(key: "tc\(p.id)", data: p.imageData, maxPixel: 240)
                        let on = pickedID == p.id && coverData != nil
                        Button { if let full = UIImage(data: p.imageData) { select(full); pickedID = p.id } } label: {
                            ZStack { LTColor.surface3; if let img { Image(uiImage: img).resizable().scaledToFill() } }
                                .frame(width: 84, height: 112).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? LTColor.ink : .clear, lineWidth: 3))
                        }.buttonStyle(.lt(.card, haptic: nil)).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }

    private func select(_ img: UIImage) {
        let maxSide: CGFloat = 1200
        let s = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * s, height: img.size.height * s)
        let scaled = UIGraphicsImageRenderer(size: size).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        cover = scaled; coverData = scaled.jpegData(compressionQuality: 0.85)
        LTHaptics.play(.select); bump()
    }

    private var nameRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            label(LTCopy.s58SettingsName)
            HStack {
                TextField("", text: $name, prompt: Text(LTCopy.s58SettingsNamePlaceholder).foregroundColor(LTColor.ink2)).font(LTFont.ui(17, weight: .regular)).foregroundStyle(LTColor.ink).focused($focused)
                Text("\(name.count) / \(GroupNameRules.maxLength)").font(LTFont.label(13)).foregroundStyle(LTColor.ink2)
            }.padding(.horizontal, 16).frame(minHeight: 54).background(LTColor.surface3, in: field)
        }
    }

    /// v110 §5:日にち(いま / これから / おわった に 使う)。なければ「日にちを 入れる」
    private var whenRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            label(LTCopy.s58SettingsWhen)
            VStack(spacing: 0) {
                if hasDates {
                    HStack {
                        Text(LTCopy.s58SettingsStart).font(LTFont.ui(17, weight: .regular)).foregroundStyle(LTColor.ink)
                        Spacer()
                        DatePicker("", selection: $start, displayedComponents: .date).labelsHidden().tint(LTColor.ink)
                    }.padding(.horizontal, 16).frame(minHeight: 52)
                    Divider().overlay(LTColor.hairline)
                    HStack {
                        Text(LTCopy.s58SettingsEnd).font(LTFont.ui(17, weight: .regular)).foregroundStyle(LTColor.ink)
                        Spacer()
                        DatePicker("", selection: $end, in: start..., displayedComponents: .date).labelsHidden().tint(LTColor.ink)
                    }.padding(.horizontal, 16).frame(minHeight: 52)
                } else {
                    Button { withAnimation(LTMotion.motion(LTMotion.list, reduceMotion: reduceMotion)) { hasDates = true } } label: {
                        HStack { Image(systemName: "calendar.badge.plus").font(LTFont.fixed(16, weight: .semibold)); Text(LTCopy.s58SettingsAddDates).font(LTFont.ui(17, weight: .regular)); Spacer() }
                            .foregroundStyle(LTColor.ink).padding(.horizontal, 16).frame(minHeight: 54).contentShape(Rectangle())
                    }.buttonStyle(.lt(.button, haptic: .select))
                }
            }.background(LTColor.surface3, in: field)
        }
    }

    /// v110 §3-1:Trip の 色(4つの 丸)。週の 帯の 線 ・ いまの カードの ふち ・ 日の ブロックに 使う
    private var colorRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            label(LTCopy.s58SettingsColor)
            HStack(spacing: 16) {
                ForEach(0..<4, id: \.self) { i in
                    Button { withAnimation(LTMotion.tap) { color = i } } label: {
                        Circle().fill(PopColor.trip(i)).frame(width: 40, height: 40)
                            .overlay(Circle().strokeBorder(LTColor.ink, lineWidth: color == i ? 3 : 0).padding(-5))
                            .frame(width: 52, height: 52).contentShape(Rectangle())
                    }.buttonStyle(.lt(.icon, haptic: .select)).accessibilityLabel(["ピンク", "空色", "黄色", "ライム"][i]).accessibilityAddTraits(color == i ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var membersRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            label(LTCopy.s58SettingsMembers)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(group.members, id: \.id) { m in
                        VStack(spacing: 6) {
                            LTAvatar(name: m.name, id: m.cloudKitUserRecordName ?? "", image: m.profileImageData.flatMap { V64Images.image(key: "tm\(m.id)", data: $0, maxPixel: 96) }, size: 40)
                            Text(m.name).font(LTFont.ui(12, weight: .semibold)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8).frame(width: 56)
                        }
                    }
                    Button { showQR = true } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "plus").font(LTFont.fixed(16, weight: .bold)).foregroundStyle(LTColor.ink).frame(width: 40, height: 40)
                                .overlay(Circle().strokeBorder(LTColor.hairline2, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                            Text(LTCopy.s58SettingsInvite).font(LTFont.ui(12, weight: .bold)).foregroundStyle(LTColor.ink2)
                        }.frame(minWidth: 48, minHeight: 48).contentShape(Rectangle())
                    }.buttonStyle(.lt(.icon, haptic: .sheet)).accessibilityLabel(LTCopy.s58RoomMenuInvite)
                }
            }
            if canRegenKey { regenKeyRow }
        }
    }

    /// 招待コード(KEY)を 作り直す。Trip を 作った 人 だけ(サーバーも 持ち主 だけ 通す)。確かめて から。
    /// 前の コード ・ /t/<前の KEY> の リンク ・ QR は すぐ 止まる。いまの メンバーは そのまま
    private var canRegenKey: Bool { TripKeyRegenRules.canRegenerate(apiEnabled: TripInviteAPI.enabled, isMaker: TripCodeV148.isMaker(group)) }
    private var regenKeyRow: some View {
        Button { guard !regenBusy else { return }; confirmRegen = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath").font(LTFont.fixed(16, weight: .semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text(TripKeyRegenRules.rowTitle).font(LTFont.ui(17, weight: .regular)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(regenBusy ? TripKeyRegenRules.busyNote : TripKeyRegenRules.rowSub).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                if regenBusy { ProgressView().tint(LTColor.ink) }
            }
            .foregroundStyle(LTColor.ink).padding(.horizontal, 16).frame(minHeight: 54).contentShape(Rectangle())
            .background(LTColor.surface3, in: field)
        }
        .buttonStyle(.lt(.button, haptic: .warning))
        .disabled(regenBusy)
        .accessibilityIdentifier("tripSettings.regenKey")
        .confirmationDialog(TripKeyRegenRules.confirmTitle, isPresented: $confirmRegen, titleVisibility: .visible) {
            Button(TripKeyRegenRules.confirmButton, role: .destructive) { regenerateKey() }
            Button("やめる", role: .cancel) {}
        } message: { Text(TripKeyRegenRules.confirmMessage) }
    }

    private func regenerateKey() {
        guard !regenBusy else { return }
        regenBusy = true
        Task { @MainActor in
            let o = await TripCodeV148.regenerateKey(group: group, context: modelContext)
            regenBusy = false
            if case .done = o { LTHaptics.play(.success); toastCenter.show(TripKeyRegenRules.note(o), kind: .success) }
            else { LTHaptics.play(.warning); toastCenter.show(TripKeyRegenRules.note(o), kind: .error) }
        }
    }

    private var noticeRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            label(LTCopy.s58SettingsNotice)
            Toggle(isOn: $chatOn) { Text(LTCopy.tripChatNotifyRow).font(LTFont.ui(17, weight: .regular)).foregroundStyle(LTColor.ink) }   // F-F-20:していること(この Trip の チャットの 通知)
                .tint(PopColor.trip(color))      // 段階58:ライムは 保存 だけ。スイッチは この Trip の 色
                .padding(.horizontal, 16).frame(minHeight: 54).background(LTColor.surface3, in: field)
                .onChange(of: chatOn) { _, on in GroupChatStore.shared.setMuted(group.id, !on); LTHaptics.play(.select) }
        }
    }

    private var redZone: some View {
        VStack(spacing: 10) {
            Button { onLeave() } label: { redLabel(LTCopy.s58SettingsLeave, LTCopy.s58SettingsLeaveSub) }.buttonStyle(.lt(.button, haptic: .warning))
            if isHost { Button { onEnd() } label: { redLabel(LTCopy.s58SettingsEndTrip, LTCopy.s58SettingsEndSub) }.buttonStyle(.lt(.button, haptic: .warning)) }
        }.padding(.top, 6)
    }
    private func redLabel(_ t: String, _ sub: String) -> some View {
        HStack { Text(t).font(LTFont.ui(17, weight: .regular)); Spacer(); Text(sub).font(LTFont.ui(13, weight: .regular)).foregroundStyle(LTColor.ink2) }
            .foregroundStyle(LTColor.danger).padding(.horizontal, 16).frame(minHeight: 54)
            .background(LTColor.danger.opacity(0.12), in: field)
    }

    private func save() {
        guard changed, !saving else { return }
        saving = true; focused = false
        Task { @MainActor in
            defer { saving = false }
            do {
                var ts: Date?? = nil, te: Date?? = nil
                if datesChanged { ts = .some(Calendar.current.startOfDay(for: start)); te = .some(Calendar.current.startOfDay(for: end)) }
                try await GroupSettingsService.save(group: group, name: name, iconData: coverData.map { Optional($0) }, colorIndex: nil, tripStart: ts, tripEnd: te, tripColor: colorChanged ? color : nil, context: modelContext)
                LTHaptics.play(.success)
                toastCenter.show(LTCopy.s58SettingsSaved, kind: .success)
                try? await Task.sleep(for: .seconds(0.9))
                onClose()
            } catch {
                LTHaptics.play(.warning)
                toastCenter.show(LTCopy.s58SettingsFailed, kind: .error)
            }
        }
    }
}
