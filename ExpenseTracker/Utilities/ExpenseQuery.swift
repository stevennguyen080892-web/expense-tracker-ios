import Foundation

/// The fields sorting and filtering need. Lets the query logic be tested with plain structs.
protocol ExpenseFilterable {
    var id: String { get }
    var title: String { get }
    var amount: Decimal { get }
    var date: Date { get }
    var categoryId: String { get }
    var locationName: String { get }
    var notes: String { get }
}

enum ExpenseSort: String, CaseIterable, Identifiable {
    case dateDescending
    case dateAscending
    case amountDescending
    case amountAscending
    case titleAscending

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dateDescending: return "Newest first"
        case .dateAscending: return "Oldest first"
        case .amountDescending: return "Highest amount"
        case .amountAscending: return "Lowest amount"
        case .titleAscending: return "Title A–Z"
        }
    }
}

struct ExpenseQuery: Equatable {
    var sort: ExpenseSort = .dateDescending
    var categoryIds: Set<String> = []
    var startDate: Date?
    var endDate: Date?
    var searchText: String = ""

    var activeFilterCount: Int {
        (categoryIds.isEmpty ? 0 : 1) + (startDate == nil && endDate == nil ? 0 : 1)
    }

    var isFiltering: Bool {
        activeFilterCount > 0 || !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    mutating func clearFilters() {
        categoryIds = []
        startDate = nil
        endDate = nil
    }

    func apply<T: ExpenseFilterable>(to items: [T], calendar: Calendar = .current) -> [T] {
        let lowerBound = startDate.map { calendar.startOfDay(for: $0) }
        // End date is inclusive: everything before the start of the following day.
        let upperBound = endDate.flatMap { calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: $0)) }
        let search = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        let filtered = items.filter { item in
            if !categoryIds.isEmpty && !categoryIds.contains(item.categoryId) { return false }
            if let lowerBound, item.date < lowerBound { return false }
            if let upperBound, item.date >= upperBound { return false }
            if !search.isEmpty {
                let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
                let hit = item.title.range(of: search, options: options) != nil
                    || item.notes.range(of: search, options: options) != nil
                    || item.locationName.range(of: search, options: options) != nil
                if !hit { return false }
            }
            return true
        }

        return filtered.sorted { lhs, rhs in
            switch sort {
            case .dateDescending:
                if lhs.date != rhs.date { return lhs.date > rhs.date }
            case .dateAscending:
                if lhs.date != rhs.date { return lhs.date < rhs.date }
            case .amountDescending:
                if lhs.amount != rhs.amount { return lhs.amount > rhs.amount }
            case .amountAscending:
                if lhs.amount != rhs.amount { return lhs.amount < rhs.amount }
            case .titleAscending:
                let result = lhs.title.localizedStandardCompare(rhs.title)
                if result != .orderedSame { return result == .orderedAscending }
            }
            // Stable tie-breaker so the list does not jump around.
            return lhs.id < rhs.id
        }
    }
}
