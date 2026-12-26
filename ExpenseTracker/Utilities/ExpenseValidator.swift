import Foundation

// MARK: - Expense

enum ExpenseField: Hashable {
    case title, amount, date, category, location, notes
}

enum ExpenseValidationError: Equatable {
    case titleEmpty
    case titleTooLong(max: Int)
    case amountEmpty
    case amountInvalid
    case amountNotPositive
    case amountTooLarge
    case amountTooManyDecimals
    case dateInFuture
    case categoryMissing
    case locationTooLong(max: Int)
    case notesTooLong(max: Int)

    var message: String {
        switch self {
        case .titleEmpty: return "Title is required."
        case .titleTooLong(let max): return "Title must be at most \(max) characters."
        case .amountEmpty: return "Amount is required."
        case .amountInvalid: return "Enter a valid number."
        case .amountNotPositive: return "Amount must be greater than zero."
        case .amountTooLarge: return "Amount is too large."
        case .amountTooManyDecimals: return "Use at most 2 decimal places."
        case .dateInFuture: return "Date cannot be in the future."
        case .categoryMissing: return "Choose a category."
        case .locationTooLong(let max): return "Location must be at most \(max) characters."
        case .notesTooLong(let max): return "Notes must be at most \(max) characters."
        }
    }
}

struct ExpenseInput {
    var title: String
    var amountText: String
    var date: Date
    var categoryId: String?
    var locationName: String
    var notes: String
}

struct ValidatedExpense: Equatable {
    let title: String
    let amount: Decimal
    let date: Date
    let categoryId: String
    let locationName: String
    let notes: String
}

struct ExpenseValidationFailure: Error, Equatable {
    let errors: [ExpenseField: ExpenseValidationError]
}

struct ExpenseValidator {
    static let maxTitleLength = 100
    static let maxNotesLength = 500
    static let maxLocationLength = 200
    static let maxAmount: Decimal = 1_000_000_000

    var locale: Locale = .current
    var calendar: Calendar = .current
    var now: () -> Date = Date.init

    func validate(_ input: ExpenseInput) -> Result<ValidatedExpense, ExpenseValidationFailure> {
        var errors: [ExpenseField: ExpenseValidationError] = [:]

        let title = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty {
            errors[.title] = .titleEmpty
        } else if title.count > Self.maxTitleLength {
            errors[.title] = .titleTooLong(max: Self.maxTitleLength)
        }

        var amount: Decimal?
        let amountText = input.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        if amountText.isEmpty {
            errors[.amount] = .amountEmpty
        } else if let parsed = AmountParser.parse(amountText, locale: locale) {
            if parsed <= 0 {
                errors[.amount] = .amountNotPositive
            } else if parsed > Self.maxAmount {
                errors[.amount] = .amountTooLarge
            } else if Self.hasMoreThanTwoDecimals(parsed) {
                errors[.amount] = .amountTooManyDecimals
            } else {
                amount = parsed
            }
        } else {
            errors[.amount] = .amountInvalid
        }

        // Anything up to the end of today is accepted.
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now()))!
        if input.date >= startOfTomorrow {
            errors[.date] = .dateInFuture
        }

        let categoryId = input.categoryId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if categoryId.isEmpty {
            errors[.category] = .categoryMissing
        }

        let location = input.locationName.trimmingCharacters(in: .whitespacesAndNewlines)
        if location.count > Self.maxLocationLength {
            errors[.location] = .locationTooLong(max: Self.maxLocationLength)
        }

        let notes = input.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if notes.count > Self.maxNotesLength {
            errors[.notes] = .notesTooLong(max: Self.maxNotesLength)
        }

        guard errors.isEmpty, let amount else {
            return .failure(ExpenseValidationFailure(errors: errors))
        }
        return .success(ValidatedExpense(
            title: title,
            amount: amount,
            date: input.date,
            categoryId: categoryId,
            locationName: location,
            notes: notes
        ))
    }

    static func hasMoreThanTwoDecimals(_ value: Decimal) -> Bool {
        var scaled = value * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return rounded != scaled
    }
}

// MARK: - Category

enum CategoryValidationError: Error, Equatable {
    case nameEmpty
    case nameTooLong(max: Int)
    case nameDuplicate
    case saveFailed(String)

    var message: String {
        switch self {
        case .nameEmpty: return "Name is required."
        case .nameTooLong(let max): return "Name must be at most \(max) characters."
        case .nameDuplicate: return "A category with this name already exists."
        case .saveFailed(let reason): return "Couldn't save the category. \(reason)"
        }
    }
}

enum CategoryValidator {
    static let maxNameLength = 30

    /// - Parameters:
    ///   - existing: all visible categories (default + custom).
    ///   - editingId: id of the category being renamed, excluded from the duplicate check.
    static func validate(name: String, existing: [CategoryOption], editingId: String? = nil) -> Result<String, CategoryValidationError> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.nameEmpty) }
        guard trimmed.count <= maxNameLength else { return .failure(.nameTooLong(max: maxNameLength)) }
        let isDuplicate = existing.contains {
            $0.id != editingId &&
            $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        return isDuplicate ? .failure(.nameDuplicate) : .success(trimmed)
    }
}

// MARK: - Credentials

enum CredentialsValidator {
    static let minPasswordLength = 8

    static func emailError(_ email: String) -> String? {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Email is required." }
        let pattern = #"^[A-Z0-9a-z._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$"#
        return trimmed.range(of: pattern, options: .regularExpression) == nil ? "Enter a valid email address." : nil
    }

    /// Stricter than Firebase's minimum (6) on purpose.
    static func passwordError(_ password: String) -> String? {
        if password.isEmpty { return "Password is required." }
        if password.count < minPasswordLength { return "Password must be at least \(minPasswordLength) characters." }
        let hasLetter = password.rangeOfCharacter(from: .letters) != nil
        let hasDigit = password.rangeOfCharacter(from: .decimalDigits) != nil
        if !hasLetter || !hasDigit { return "Password must contain letters and numbers." }
        return nil
    }

    static func confirmError(password: String, confirm: String) -> String? {
        password == confirm ? nil : "Passwords do not match."
    }
}
