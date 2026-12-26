import Foundation

/// Locale-aware, deterministic amount parser.
///
/// `NumberFormatter` is avoided on purpose: its leniency with grouping separators differs between
/// locales and OS versions, which makes "12.5" vs "1.500" ambiguous in locales like `vi_VN`.
enum AmountParser {
    private static let posix = Locale(identifier: "en_US_POSIX")

    /// Returns `nil` when the text is not a number. Negative numbers are returned as-is
    /// so the validator can report "must be greater than zero" instead of "invalid".
    static func parse(_ text: String, locale: Locale = .current) -> Decimal? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Spaces (including NBSP / narrow NBSP) are used as grouping separators in some locales.
        value = value.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: "\u{202F}", with: "")
        guard !value.isEmpty else { return nil }

        var isNegative = false
        if value.hasPrefix("-") {
            isNegative = true
            value.removeFirst()
        }

        guard let normalized = normalize(value, locale: locale) else { return nil }
        guard let decimal = Decimal(string: normalized, locale: posix) else { return nil }
        return isNegative ? -decimal : decimal
    }

    /// Converts a locale formatted number into POSIX form ("1234.56").
    private static func normalize(_ value: String, locale: Locale) -> String? {
        let decimalSep = locale.decimalSeparator ?? "."
        let groupSep = locale.groupingSeparator ?? ","

        // 1. Plain digits.
        if value.matches(#"^\d+$"#) { return value }

        // 2. Contains the locale's decimal separator: split on the last one.
        if let range = value.range(of: decimalSep, options: .backwards) {
            let intPart = String(value[..<range.lowerBound])
            let fracPart = String(value[range.upperBound...])
            guard !fracPart.isEmpty, fracPart.matches(#"^\d+$"#) else { return nil }
            let cleanInt: String
            if intPart.isEmpty {
                cleanInt = "0"
            } else if intPart.matches(#"^\d+$"#) {
                cleanInt = intPart
            } else if intPart.matches(groupedPattern(groupSep)) {
                cleanInt = intPart.replacingOccurrences(of: groupSep, with: "")
            } else {
                return nil
            }
            return "\(cleanInt).\(fracPart)"
        }

        // 3. Correctly grouped integer, e.g. "1,500" (en) or "1.500" (vi).
        if value.matches(groupedPattern(groupSep)) {
            return value.replacingOccurrences(of: groupSep, with: "")
        }

        // 4. Fallback: the "other" separator with 1-2 fraction digits is treated as decimal
        //    ("12.5" typed on a vi_VN device, "12,5" on en_US).
        if value.matches(#"^\d+[.,]\d{1,2}$"#) {
            return value.replacingOccurrences(of: ",", with: ".")
        }

        return nil
    }

    private static func groupedPattern(_ separator: String) -> String {
        "^\\d{1,3}(" + NSRegularExpression.escapedPattern(for: separator) + "\\d{3})+$"
    }
}

private extension String {
    func matches(_ pattern: String) -> Bool {
        range(of: pattern, options: .regularExpression) != nil
    }
}

/// Live formatting for the amount text field.
///
/// Fixed format regardless of device region: `,` groups thousands, `.` is the decimal point.
/// `1,000` = one thousand, `10,000` = ten thousand, `1.5` = one and a half.
/// Only ASCII digits and one decimal point survive; at most 2 decimals and 10 integer digits.
enum AmountInputFormatter {
    /// Locale whose separators match the format above; used to parse the field's text.
    static let locale = Locale(identifier: "en_US")
    static let maxIntegerDigits = 10
    static let maxFractionDigits = 2

    /// - Parameters:
    ///   - text: the field's new text.
    ///   - previous: the field's text before the edit.
    ///   - decimalKey: the decimal key of the device keyboard. On a `vi_VN` device `.decimalPad`
    ///     shows `,`, which is turned into `.` when the user just typed it at the end.
    static func format(_ text: String, previous: String = "", decimalKey: String = Locale.current.decimalSeparator ?? ".") -> String {
        var input = text
        if decimalKey != ".",
           input.count == previous.count + 1,
           input.hasPrefix(previous),
           input.hasSuffix(decimalKey) {
            input = previous + "."
        }

        var integer = ""
        var fraction = ""
        var hasDecimalPoint = false
        for character in input {
            if ("0"..."9").contains(character) {
                if hasDecimalPoint {
                    if fraction.count < maxFractionDigits { fraction.append(character) }
                } else if integer.count < maxIntegerDigits {
                    integer.append(character)
                }
            } else if character == ".", !hasDecimalPoint {
                hasDecimalPoint = true
            }
            // Everything else (letters, spaces, grouping commas, a second dot) is dropped.
        }

        while integer.count > 1, integer.hasPrefix("0") {
            integer.removeFirst()
        }
        if hasDecimalPoint, integer.isEmpty {
            integer = "0"
        }

        var result = group(integer)
        if hasDecimalPoint {
            result += "." + fraction
        }
        return result
    }

    /// Text shown when editing an existing expense, e.g. `1234.5` → `1,234.5`.
    static func string(from amount: Decimal) -> String {
        format(NSDecimalNumber(decimal: amount).stringValue, decimalKey: ".")
    }

    private static func group(_ digits: String) -> String {
        var groups: [String] = []
        var remaining = Substring(digits)
        while remaining.count > 3 {
            groups.insert(String(remaining.suffix(3)), at: 0)
            remaining = remaining.dropLast(3)
        }
        if !remaining.isEmpty || groups.isEmpty {
            groups.insert(String(remaining), at: 0)
        }
        return groups.joined(separator: ",")
    }
}
