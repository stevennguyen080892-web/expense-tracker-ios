import SwiftUI

enum Formatting {
    /// Currency follows the device region. Multi-currency is out of scope (see README).
    static var currencyCode: String {
        Locale.current.currency?.identifier ?? "USD"
    }

    static func currency(_ amount: Decimal) -> String {
        amount.formatted(.currency(code: currencyCode))
    }

    /// Text shown in the amount field when editing an existing expense.
    static func editableAmount(_ amount: Decimal, locale: Locale = .current) -> String {
        amount.formatted(.number.grouping(.never).precision(.fractionLength(0...2)).locale(locale))
    }

    static func monthTitle(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year())
    }
}

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        var rgb: UInt64 = 0
        guard value.count == 6, Scanner(string: value).scanHexInt64(&rgb) else {
            self = .gray
            return
        }
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}
