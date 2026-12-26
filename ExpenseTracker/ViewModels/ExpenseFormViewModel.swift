import Foundation
import Observation

@Observable
@MainActor
final class ExpenseFormViewModel {
    enum Mode {
        case add
        case edit(Expense)
    }

    struct Snapshot: Equatable {
        var title: String
        var amountText: String
        var date: Date
        var categoryId: String?
        var locationName: String
        var latitude: Double?
        var longitude: Double?
        var notes: String
    }

    var title = ""
    var amountText = ""
    var date = Date()
    var categoryId: String?
    var locationName = ""
    private(set) var latitude: Double?
    private(set) var longitude: Double?
    var notes = ""

    private(set) var categories: [CategoryOption] = DefaultCategories.all
    private(set) var errors: [ExpenseField: String] = [:]
    var saveError: String?

    let mode: Mode
    @ObservationIgnored private let local: LocalStore
    @ObservationIgnored private let sync: SyncViewModel
    @ObservationIgnored private let validator: ExpenseValidator
    @ObservationIgnored private var initialSnapshot: Snapshot!
    @ObservationIgnored private var didAttemptSave = false

    init(mode: Mode, local: LocalStore, sync: SyncViewModel, validator: ExpenseValidator = ExpenseValidator(locale: AmountInputFormatter.locale)) {
        self.mode = mode
        self.local = local
        self.sync = sync
        self.validator = validator

        if case .edit(let expense) = mode {
            title = expense.title
            amountText = AmountInputFormatter.string(from: expense.amount)
            date = expense.date
            categoryId = expense.categoryId
            locationName = expense.locationName
            latitude = expense.latitude
            longitude = expense.longitude
            notes = expense.notes
        }
        reloadCategories()
        initialSnapshot = snapshot
    }

    var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    var navigationTitle: String { isEditing ? "Edit Expense" : "New Expense" }

    var snapshot: Snapshot {
        Snapshot(
            title: title, amountText: amountText, date: date, categoryId: categoryId,
            locationName: locationName, latitude: latitude, longitude: longitude, notes: notes
        )
    }

    var hasChanges: Bool { snapshot != initialSnapshot }

    func error(for field: ExpenseField) -> String? { errors[field] }

    func reloadCategories() {
        categories = (try? local.categoryOptions()) ?? DefaultCategories.all
        // The category of an edited expense may have been deleted on another device.
        if let categoryId, !categories.contains(where: { $0.id == categoryId }) {
            self.categoryId = DefaultCategories.otherId
        }
    }

    /// A suggestion was picked: keep its coordinate.
    func setLocation(name: String, latitude: Double?, longitude: Double?) {
        locationName = name
        self.latitude = latitude
        self.longitude = longitude
    }

    /// The location text was typed by hand: an old coordinate no longer matches it.
    func clearCoordinate() {
        latitude = nil
        longitude = nil
    }

    /// Keeps the amount field to digits with `,` grouping and an optional `.` decimal part.
    func amountTextChanged(from oldValue: String, to newValue: String) {
        let formatted = AmountInputFormatter.format(newValue, previous: oldValue)
        if formatted != newValue {
            amountText = formatted
        }
    }

    /// Live validation once the user has tried to save.
    func revalidateIfNeeded() {
        guard didAttemptSave else { return }
        _ = validate()
    }

    /// - Returns: `true` when saved and the form can be dismissed.
    func save() -> Bool {
        didAttemptSave = true
        guard let value = validate() else { return false }

        do {
            switch mode {
            case .add:
                let expense = try local.addExpense(value, latitude: latitude, longitude: longitude)
                sync.didWriteLocally(expenseIds: [expense.id])
            case .edit(let expense):
                guard hasChanges else { return true }
                try local.updateExpense(expense, with: value, latitude: latitude, longitude: longitude)
                sync.didWriteLocally(expenseIds: [expense.id])
            }
            return true
        } catch {
            saveError = "Couldn't save the expense. \(error.localizedDescription)"
            return false
        }
    }

    private func validate() -> ValidatedExpense? {
        let input = ExpenseInput(
            title: title,
            amountText: amountText,
            date: date,
            categoryId: categoryId,
            locationName: locationName,
            notes: notes
        )
        switch validator.validate(input) {
        case .success(let value):
            errors = [:]
            return value
        case .failure(let failure):
            errors = failure.errors.mapValues(\.message)
            return nil
        }
    }
}
