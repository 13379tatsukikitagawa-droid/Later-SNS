import Testing
import Foundation
@testable import Later_再度

struct LegalLinkTests {
    @Test func urlsAreHttpsAndMatchSite() {
        let want: [LegalLink: String] = [
            .terms: "/terms",
            .privacy: "/privacy",
        ]
        #expect(LegalLink.allCases.count == 2)
        for l in LegalLink.allCases {
            #expect(l.url.scheme == "https")
            #expect(l.url.host == "lattag.app")
            #expect(l.url.path == want[l])
            #expect(l.url.query == nil)
        }
    }
}
