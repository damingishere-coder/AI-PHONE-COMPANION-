import Testing
@testable import AIPhoneCompanionCore

struct PhoneNumberFormattingTests {
    @Test("Virtual numbers render with phone-like grouping")
    func displaysNumber() {
        #expect(PhoneNumberFormatting.display("13872815200") == "138 7281 5200")
    }

    @Test("Dial pad suggests TA only for a non-empty matching prefix")
    func matchesPrefix() {
        #expect(PhoneNumberFormatting.matchesPrefix(entered: "138 72", phoneNumber: "13872815200"))
        #expect(!PhoneNumberFormatting.matchesPrefix(entered: "", phoneNumber: "13872815200"))
        #expect(!PhoneNumberFormatting.matchesPrefix(entered: "139", phoneNumber: "13872815200"))
    }
}
