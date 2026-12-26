import XCTest
@testable import ExpenseTracker

final class AmountParserTests: XCTestCase {
    private let us = Locale(identifier: "en_US")
    private let vn = Locale(identifier: "vi_VN")

    func testPlainIntegers() {
        XCTAssertEqual(AmountParser.parse("150", locale: us), 150)
        XCTAssertEqual(AmountParser.parse("  42 ", locale: vn), 42)
    }

    func testLocaleDecimalSeparator() {
        XCTAssertEqual(AmountParser.parse("12.50", locale: us), Decimal(string: "12.50"))
        XCTAssertEqual(AmountParser.parse("12,5", locale: vn), Decimal(string: "12.5"))
    }

    func testGroupingSeparators() {
        XCTAssertEqual(AmountParser.parse("1,234.56", locale: us), Decimal(string: "1234.56"))
        XCTAssertEqual(AmountParser.parse("1.234,56", locale: vn), Decimal(string: "1234.56"))
        XCTAssertEqual(AmountParser.parse("1.500.000", locale: vn), 1_500_000)
        XCTAssertEqual(AmountParser.parse("1,500", locale: us), 1500)
    }

    func testOtherSeparatorWithShortFractionIsDecimal() {
        XCTAssertEqual(AmountParser.parse("12.5", locale: vn), Decimal(string: "12.5"))
        XCTAssertEqual(AmountParser.parse("12,5", locale: us), Decimal(string: "12.5"))
    }

    func testLeadingDecimalSeparator() {
        XCTAssertEqual(AmountParser.parse(".5", locale: us), Decimal(string: "0.5"))
    }

    func testNegativeIsParsedForTheValidatorToReject() {
        XCTAssertEqual(AmountParser.parse("-3", locale: us), -3)
    }

    func testInvalidInput() {
        XCTAssertNil(AmountParser.parse("", locale: us))
        XCTAssertNil(AmountParser.parse("abc", locale: us))
        XCTAssertNil(AmountParser.parse("1.2.3", locale: us))
        XCTAssertNil(AmountParser.parse("12.", locale: us))
        XCTAssertNil(AmountParser.parse("1,23,4", locale: us))
    }
}

final class ExpenseValidatorTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private var validator: ExpenseValidator {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return ExpenseValidator(locale: Locale(identifier: "en_US"), calendar: calendar, now: { [now] in now })
    }

    private func input(
        title: String = "Coffee",
        amount: String = "3.50",
        date: Date? = nil,
        category: String? = "default.food",
        location: String = "",
        notes: String = ""
    ) -> ExpenseInput {
        ExpenseInput(title: title, amountText: amount, date: date ?? now, categoryId: category, locationName: location, notes: notes)
    }

    private func errors(_ input: ExpenseInput) -> [ExpenseField: ExpenseValidationError] {
        if case .failure(let failure) = validator.validate(input) { return failure.errors }
        return [:]
    }

    func testValidInputIsTrimmed() throws {
        let result = try validator.validate(input(title: "  Coffee  ", notes: " hi ")).get()
        XCTAssertEqual(result.title, "Coffee")
        XCTAssertEqual(result.notes, "hi")
        XCTAssertEqual(result.amount, Decimal(string: "3.50"))
    }

    func testTitleRules() {
        XCTAssertEqual(errors(input(title: "   "))[.title], .titleEmpty)
        XCTAssertEqual(errors(input(title: String(repeating: "a", count: 101)))[.title], .titleTooLong(max: 100))
    }

    func testAmountRules() {
        XCTAssertEqual(errors(input(amount: ""))[.amount], .amountEmpty)
        XCTAssertEqual(errors(input(amount: "abc"))[.amount], .amountInvalid)
        XCTAssertEqual(errors(input(amount: "0"))[.amount], .amountNotPositive)
        XCTAssertEqual(errors(input(amount: "-5"))[.amount], .amountNotPositive)
        XCTAssertEqual(errors(input(amount: "1.234"))[.amount], .amountTooManyDecimals)
        XCTAssertEqual(errors(input(amount: "2000000000"))[.amount], .amountTooLarge)
    }

    func testDateRules() {
        let laterToday = now.addingTimeInterval(60)
        XCTAssertNil(errors(input(date: laterToday))[.date], "later today is allowed")
        let tomorrow = now.addingTimeInterval(2 * 86_400)
        XCTAssertEqual(errors(input(date: tomorrow))[.date], .dateInFuture)
    }

    func testCategoryRequired() {
        XCTAssertEqual(errors(input(category: nil))[.category], .categoryMissing)
    }

    func testLengthLimits() {
        XCTAssertEqual(errors(input(notes: String(repeating: "n", count: 501)))[.notes], .notesTooLong(max: 500))
        XCTAssertEqual(errors(input(location: String(repeating: "l", count: 201)))[.location], .locationTooLong(max: 200))
    }

    func testAllErrorsReportedAtOnce() {
        XCTAssertEqual(errors(input(title: "", amount: "", category: nil)).count, 3)
    }
}

final class CategoryValidatorTests: XCTestCase {
    func testRejectsDuplicatesIgnoringCaseAndDiacritics() {
        let result = CategoryValidator.validate(name: "fóod", existing: DefaultCategories.all)
        XCTAssertEqual(result, .failure(.nameDuplicate))
    }

    func testAllowsKeepingOwnNameWhenEditing() {
        let existing = DefaultCategories.all + [CategoryOption(id: "c1", name: "Coffee", iconName: "tag.fill", colorHex: "#000000", isDefault: false)]
        XCTAssertEqual(CategoryValidator.validate(name: "Coffee", existing: existing, editingId: "c1"), .success("Coffee"))
    }

    func testEmptyAndTooLong() {
        XCTAssertEqual(CategoryValidator.validate(name: "  ", existing: []), .failure(.nameEmpty))
        XCTAssertEqual(CategoryValidator.validate(name: String(repeating: "x", count: 31), existing: []), .failure(.nameTooLong(max: 30)))
    }
}

final class CredentialsValidatorTests: XCTestCase {
    func testEmail() {
        XCTAssertNil(CredentialsValidator.emailError("a@b.co"))
        XCTAssertNotNil(CredentialsValidator.emailError("not-an-email"))
        XCTAssertNotNil(CredentialsValidator.emailError(""))
    }

    func testPassword() {
        XCTAssertNil(CredentialsValidator.passwordError("abc12345"))
        XCTAssertNotNil(CredentialsValidator.passwordError("short1"))
        XCTAssertNotNil(CredentialsValidator.passwordError("onlyletters"))
        XCTAssertNotNil(CredentialsValidator.confirmError(password: "a", confirm: "b"))
    }
}

final class AmountInputFormatterTests: XCTestCase {
    private func type(_ keys: String, decimalKey: String = ".") -> String {
        var text = ""
        for key in keys {
            text = AmountInputFormatter.format(text + String(key), previous: text, decimalKey: decimalKey)
        }
        return text
    }

    func testGroupsThousandsWhileTyping() {
        XCTAssertEqual(type("1000"), "1,000")
        XCTAssertEqual(type("10000"), "10,000")
        XCTAssertEqual(type("1500000"), "1,500,000")
        XCTAssertEqual(type("999"), "999")
    }

    func testDotIsDecimalPoint() {
        XCTAssertEqual(type("1.5"), "1.5")
        XCTAssertEqual(type("1234.56"), "1,234.56")
        XCTAssertEqual(type(".5"), "0.5")
    }

    func testVietnameseDecimalKeyBecomesDot() {
        XCTAssertEqual(type("1500,5", decimalKey: ","), "1,500.5")
    }

    func testRejectsNonDigitsAndExtras() {
        XCTAssertEqual(type("1a2b3"), "123")
        XCTAssertEqual(type("1.2.3"), "1.23")
        XCTAssertEqual(type("1.234"), "1.23", "at most 2 decimals")
        XCTAssertEqual(type("007"), "7")
        XCTAssertEqual(type("12345678901"), "1,234,567,890", "at most 10 integer digits")
    }

    func testPastedTextIsCleaned() {
        XCTAssertEqual(AmountInputFormatter.format("1 500 000 VND"), "1,500,000")
    }

    func testFormattedTextParsesBack() {
        XCTAssertEqual(AmountParser.parse("1,500", locale: AmountInputFormatter.locale), 1500)
        XCTAssertEqual(AmountParser.parse("1.5", locale: AmountInputFormatter.locale), Decimal(string: "1.5"))
        XCTAssertEqual(AmountInputFormatter.string(from: Decimal(string: "1234.5")!), "1,234.5")
    }
}
