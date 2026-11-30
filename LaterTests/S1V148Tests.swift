import Testing
import Contacts
@testable import Later_再度

@MainActor
struct S1V148Tests {
    @Test func limitedContactsAreReadable() {
        #expect(ContactInviteV144.isReadable(.limited) && ContactInviteV144.isReadable(.authorized))
        #expect(!ContactInviteV144.isReadable(.denied) && !ContactInviteV144.isReadable(.notDetermined) && !ContactInviteV144.isReadable(.restricted))
    }

    @Test func destinationRowsHaveNoEmptyWords() {
        for row in TripNewV143Rules.Rows.all { #expect(!row.words.isEmpty && row.words.allSatisfy { !$0.isEmpty }) }
    }
}
