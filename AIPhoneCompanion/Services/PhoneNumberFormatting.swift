import Foundation

public enum PhoneNumberFormatting {
    public static func digitsOnly(_ value: String) -> String {
        value.filter(\.isNumber)
    }

    public static func display(_ value: String) -> String {
        let digits = digitsOnly(value)
        guard digits.count == 11 else { return digits }
        let firstEnd = digits.index(digits.startIndex, offsetBy: 3)
        let secondEnd = digits.index(firstEnd, offsetBy: 4)
        return "\(digits[..<firstEnd]) \(digits[firstEnd..<secondEnd]) \(digits[secondEnd...])"
    }

    public static func matchesPrefix(entered: String, phoneNumber: String) -> Bool {
        let enteredDigits = digitsOnly(entered)
        guard !enteredDigits.isEmpty else { return false }
        return digitsOnly(phoneNumber).hasPrefix(enteredDigits)
    }
}
