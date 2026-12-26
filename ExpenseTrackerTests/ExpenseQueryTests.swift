import XCTest
@testable import ExpenseTracker

private struct Item: ExpenseFilterable, Equatable {
    var id: String
    var title: String
    var amount: Decimal
    var date: Date
    var categoryId: String
    var locationName: String = ""
    var notes: String = ""
}

final class ExpenseQueryTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func day(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private lazy var items: [Item] = [
        Item(id: "1", title: "Phở", amount: 50, date: day(1), categoryId: "default.food", locationName: "Quận 1"),
        Item(id: "2", title: "Grab", amount: 120, date: day(3), categoryId: "default.transportation"),
        Item(id: "3", title: "Cinema", amount: 90, date: day(5), categoryId: "default.entertainment", notes: "with friends"),
        Item(id: "4", title: "Bánh mì", amount: 25, date: day(5, hour: 8), categoryId: "default.food")
    ]

    func testDefaultSortIsNewestFirst() {
        let result = ExpenseQuery().apply(to: items, calendar: calendar)
        XCTAssertEqual(result.map(\.id), ["3", "4", "2", "1"])
    }

    func testSortByAmountAndTitle() {
        var query = ExpenseQuery()
        query.sort = .amountDescending
        XCTAssertEqual(query.apply(to: items, calendar: calendar).map(\.id), ["2", "3", "1", "4"])
        query.sort = .amountAscending
        XCTAssertEqual(query.apply(to: items, calendar: calendar).map(\.id), ["4", "1", "3", "2"])
        query.sort = .titleAscending
        XCTAssertEqual(query.apply(to: items, calendar: calendar).map(\.title), ["Bánh mì", "Cinema", "Grab", "Phở"])
    }

    func testFilterByCategories() {
        var query = ExpenseQuery()
        query.categoryIds = ["default.food"]
        XCTAssertEqual(Set(query.apply(to: items, calendar: calendar).map(\.id)), ["1", "4"])
    }

    func testDateRangeIsInclusiveOfWholeDays() {
        var query = ExpenseQuery()
        query.startDate = day(3, hour: 23)
        query.endDate = day(5, hour: 0)
        XCTAssertEqual(Set(query.apply(to: items, calendar: calendar).map(\.id)), ["2", "3", "4"])
    }

    func testSearchIgnoresCaseAndDiacriticsAcrossFields() {
        var query = ExpenseQuery()
        query.searchText = "pho"
        XCTAssertEqual(query.apply(to: items, calendar: calendar).map(\.id), ["1"])
        query.searchText = "FRIENDS"
        XCTAssertEqual(query.apply(to: items, calendar: calendar).map(\.id), ["3"])
        query.searchText = "quan 1"
        XCTAssertEqual(query.apply(to: items, calendar: calendar).map(\.id), ["1"])
    }

    func testCombinedFiltersAndCounts() {
        var query = ExpenseQuery()
        query.categoryIds = ["default.food"]
        query.startDate = day(4)
        XCTAssertEqual(query.apply(to: items, calendar: calendar).map(\.id), ["4"])
        XCTAssertEqual(query.activeFilterCount, 2)
        query.clearFilters()
        XCTAssertEqual(query.activeFilterCount, 0)
    }
}
