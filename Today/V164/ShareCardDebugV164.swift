#if DEBUG
import SwiftUI

// v164:Debug「シェアカード」。友だちカード(名前入り・名前なし・長い名前)と 搭乗券(4日・1日・長い Trip 名・長い名前)、送る 文の 例。
// 起動引数 `-debugExportShareCards YES` で、書き出した JPEG を Documents/ShareCards/ に 置く(固定の 絵の もとも ここ)。

enum ShareCardSamplesV164 {
    static let link = URL(string: "https://lattag.app/i/nWypQaAB")!
    static let tripLink = URL(string: "https://later-app-f2606.firebaseapp.com/t/maple24")!
    static func date(_ y: Int, _ m: Int, _ d: Int) -> Date { Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }

    struct Sample: Identifiable { let id: String; let title: String; let view: AnyView }
    static func friend() -> [Sample] { [
        Sample(id: "friend_named", title: "友だち・名前入り", view: AnyView(LockCardV164(name: "たつき"))),
        Sample(id: "friend_fixed", title: "友だち・名前なし(固定の絵 og/invite.jpg)", view: AnyView(LockCardV164(name: nil))),
        Sample(id: "friend_long", title: "友だち・長い名前(10字こえ)", view: AnyView(LockCardV164(name: "きたがわたつきひろしのすけ"))),
    ] }
    static func trip() -> [Sample] { [
        Sample(id: "ticket_4days", title: "搭乗券・4日(沖縄)", view: AnyView(TicketCardV164(tripName: "沖縄", start: date(2026, 12, 20), end: date(2026, 12, 23), members: 4, fromName: "たつき"))),
        Sample(id: "ticket_1day", title: "搭乗券・1日(鎌倉)", view: AnyView(TicketCardV164(tripName: "鎌倉", start: date(2026, 12, 12), end: date(2026, 12, 12), members: 3, fromName: "たつき"))),
        Sample(id: "ticket_longtrip", title: "搭乗券・長い Trip 名", view: AnyView(TicketCardV164(tripName: "卒業旅行 大阪 食べ歩きと温泉めぐりの旅", start: date(2027, 3, 25), end: date(2027, 3, 27), members: 6, fromName: "たつき"))),
        Sample(id: "ticket_longname", title: "搭乗券・長い名前(FROM)", view: AnyView(TicketCardV164(tripName: "夏合宿", start: date(2027, 8, 1), end: date(2027, 8, 7), members: 12, fromName: "きたがわたつきひろしのすけくん"))),
    ] }
}

struct ShareCardDebugV164: View {
    @State private var exported: [String] = []
    /// 実際に 書き出す JPEG を そのまま 見せる(ImageRenderer は overlay の 重ね方が 画面と ちがう ため)
    @State private var shown: [String: UIImage] = [:]

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("シェアカード v164").font(.system(size: 22, weight: .heavy)).foregroundStyle(.white)
                section("送る文の例")
                VStack(alignment: .leading, spacing: 10) {
                    sampleText("友だち", ShareTextV108.friend(name: "たつき", link: ShareCardSamplesV164.link))
                    sampleText("Trip", ShareTextV108.trip(host: "たつき", name: "沖縄", dates: nil, members: nil, key: "#maple24"))
                }
                section("友だち(C ロック画面)")
                ForEach(ShareCardSamplesV164.friend()) { card($0) }
                section("Trip(A 搭乗券)").id("trip")
                ForEach(ShareCardSamplesV164.trip()) { card($0) }
                if !exported.isEmpty { Text("書き出し:" + exported.joined(separator: ", ")).font(.system(size: 11)).foregroundStyle(.gray) }
            }.padding(16)
        }
        .onAppear {
            for c in ShareCardSamplesV164.friend() + ShareCardSamplesV164.trip() { if let d = ShareCardRendererV164.jpeg(c.view), let u = UIImage(data: d) { shown[c.id] = u } }
            exportIfAsked(); uploadIfAsked()
            if let to = UserDefaults.standard.string(forKey: "debugShareCardScroll"), !to.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { proxy.scrollTo(to, anchor: .top) } }     // 見本の 位置へ(スクリーンショット用)
        }
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func section(_ t: String) -> some View { Text(t).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(Color(red: 0.78, green: 0.95, blue: 0.35)).padding(.top, 6) }
    private func sampleText(_ k: String, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(k).font(.system(size: 11, weight: .bold)).foregroundStyle(.gray)
            Text(t).font(.system(size: 15)).foregroundStyle(.white).padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
        }
    }
    private func card(_ s: ShareCardSamplesV164.Sample) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.title).font(.system(size: 12, weight: .bold)).foregroundStyle(.gray)
            Group {
                if let img = shown[s.id] { Image(uiImage: img).resizable().aspectRatio(1200.0 / 630.0, contentMode: .fit) }
                else { Color.white.opacity(0.05).aspectRatio(1200.0 / 630.0, contentMode: .fit) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    /// 起動引数 `-debugUploadShareCard YES`:招待リンクを 作り、名前入りの カードを 実際に サーバーへ 上げる(結果は Documents/ShareCards/upload.txt)
    @MainActor private func uploadIfAsked() {
        guard UserDefaults.standard.bool(forKey: "debugUploadShareCard") else { return }
        Task { @MainActor in
            let t0 = Date()
            let url = await LattagInvite.myLink(timeout: 8)
            var line = "link=\(url?.absoluteString ?? "nil")"
            if let url { let ok = await InviteCardShareV164.upload(name: ShareTextV108.me.name.isEmpty ? "たつき" : ShareTextV108.me.name, link: url); line += " uploaded=\(ok) sec=\(String(format: "%.2f", Date().timeIntervalSince(t0)))" }
            let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ShareCards", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? line.write(to: dir.appendingPathComponent("upload.txt"), atomically: true, encoding: .utf8)
            print("[ShareCards] \(line)")
        }
    }

    @MainActor private func exportIfAsked() {
        guard UserDefaults.standard.bool(forKey: "debugExportShareCards") else { return }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ShareCards", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var done: [String] = []
        for s in ShareCardSamplesV164.friend() + ShareCardSamplesV164.trip() {
            guard let d = ShareCardRendererV164.jpeg(s.view), let size = ShareCardRendererV164.pixelSize(of: d) else { continue }
            try? d.write(to: dir.appendingPathComponent("\(s.id).jpg"))
            done.append("\(s.id) \(Int(size.width))x\(Int(size.height)) \(d.count / 1024)KB")
        }
        let texts = "友だち:\n" + ShareTextV108.friend(name: "たつき", link: ShareCardSamplesV164.link) + "\n\nTrip:\n" + ShareTextV108.trip(host: "たつき", name: "沖縄", dates: nil, members: nil, key: "#maple24") + "\n"
        try? texts.write(to: dir.appendingPathComponent("texts.txt"), atomically: true, encoding: .utf8)
        exported = done
        print("[ShareCards] \(done.joined(separator: " | "))")
    }
}
#endif
