import Foundation
import Observation

struct ExpenseSection: Identifiable {
    let id: String
    let title: String
    let items: [Expense]

    var total: Decimal { items.reduce(0) { $0 + $1.amount } }
}

@Observable
@MainActor
final class ExpenseListViewModel {
    private(set) var expenses: [Expense] = []
    private(set) var categories: [CategoryOption] = DefaultCategories.all
    var query = ExpenseQuery()
    var errorMessage: String?

    @ObservationIgnored let local: LocalStore
    @ObservationIgnored let sync: SyncViewModel

    init(local: LocalStore, sync: SyncViewModel) {
        self.local = local
        self.sync = sync
    }

    var visibleExpenses: [Expense] {
        query.apply(to: expenses)
    }

    var visibleTotal: Decimal {
        visibleExpenses.reduce(0) { $0 + $1.amount }
    }

    /// Grouped by month for date sorting; one flat section otherwise.
    var sections: [ExpenseSection] {
        let items = visibleExpenses
        guard !items.isEmpty else { return [] }

        switch query.sort {
        case .dateDescending, .dateAscending:
            let calendar = Calendar.current
            var result: [ExpenseSection] = []
            var currentKey: DateComponents?
            var bucket: [Expense] = []
            for expense in items {
                let key = calendar.dateComponents([.year, .month], from: expense.date)
                if key != currentKey, let first = bucket.first, let currentKey {
                    result.append(ExpenseSection(id: "\(currentKey.year!)-\(currentKey.month!)", title: Formatting.monthTitle(first.date), items: bucket))
                    bucket = []
                }
                currentKey = key
                bucket.append(expense)
            }
            if let first = bucket.first, let currentKey {
                result.append(ExpenseSection(id: "\(currentKey.year!)-\(currentKey.month!)", title: Formatting.monthTitle(first.date), items: bucket))
            }
            return result
        case .amountDescending, .amountAscending, .titleAscending:
            return [ExpenseSection(id: "all", title: query.sort.title, items: items)]
        }
    }

    func category(for id: String) -> CategoryOption {
        categories.first { $0.id == id } ?? DefaultCategories.option(for: id) ?? DefaultCategories.other
    }

    func expense(id: String) -> Expense? {
        expenses.first { $0.id == id }
    }

    func reload() {
        do {
            expenses = try local.expenses()
            categories = try local.categoryOptions()
            // Drop filters on categories that no longer exist.
            let ids = Set(categories.map(\.id))
            query.categoryIds = query.categoryIds.intersection(ids)
        } catch {
            errorMessage = "Couldn't load expenses. \(error.localizedDescription)"
        }
        sync.refreshStatus()
    }

    func delete(_ expense: Expense) {
        let id = expense.id
        do {
            try local.deleteExpense(expense)
            reload()
            sync.didWriteLocally(expenseIds: [id])
        } catch {
            errorMessage = "Couldn't delete the expense. \(error.localizedDescription)"
        }
    }
}
