import SwiftUI

struct ExpenseListView: View {
    @Bindable var viewModel: ExpenseListViewModel
    let userSession: UserSession

    @State private var selectedId: String?
    @State private var activeSheet: ActiveSheet?
    @State private var pendingDeletion: Expense?

    enum ActiveSheet: Identifiable {
        case add
        case edit(Expense)
        case filter
        case settings

        var id: String {
            switch self {
            case .add: return "add"
            case .edit(let expense): return "edit-\(expense.id)"
            case .filter: return "filter"
            case .settings: return "settings"
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            list
                .navigationTitle("Expenses")
                .searchable(text: $viewModel.query.searchText, prompt: "Search title, notes, place")
                .toolbar { toolbar }
                .refreshable { await userSession.sync.pull() }
                .overlay { emptyState }
                .safeAreaInset(edge: .bottom) { toast }
        } detail: {
            detail
        }
        .sheet(item: $activeSheet, onDismiss: { viewModel.reload() }) { sheet in
            sheetContent(sheet)
        }
        .confirmationDialog(
            "Delete this expense?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { expense in
            Button("Delete", role: .destructive) {
                if selectedId == expense.id { selectedId = nil }
                viewModel.delete(expense)
            }
        } message: { expense in
            Text("\"\(expense.title)\" will be removed from all your devices.")
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { viewModel.errorMessage != nil }, set: { if !$0 { viewModel.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    // MARK: - List

    private var list: some View {
        List(selection: $selectedId) {
            if !viewModel.expenses.isEmpty {
                Section {
                    SummaryHeader(
                        total: viewModel.visibleTotal,
                        count: viewModel.visibleExpenses.count,
                        isFiltering: viewModel.query.isFiltering
                    )
                }
            }

            ForEach(viewModel.sections) { section in
                Section {
                    ForEach(section.items) { expense in
                        NavigationLink(value: expense.id) {
                            ExpenseRowView(expense: expense, category: viewModel.category(for: expense.categoryId))
                        }
                        .swipeActions(edge: .trailing) {
                            // Not `.destructive`: the row must not disappear before the user confirms.
                            Button { pendingDeletion = expense } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(.red)
                            Button { activeSheet = .edit(expense) } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                        .contextMenu {
                            Button { activeSheet = .edit(expense) } label: { Label("Edit", systemImage: "pencil") }
                            Button(role: .destructive) { pendingDeletion = expense } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                } header: {
                    HStack {
                        Text(section.title)
                        Spacer()
                        Text(Formatting.currency(section.total))
                            .monospacedDigit()
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    @ViewBuilder
    private var emptyState: some View {
        if viewModel.expenses.isEmpty {
            ContentUnavailableView {
                Label("No Expenses Yet", systemImage: "creditcard")
            } description: {
                Text("Track where your money goes. Add your first expense to get started.")
            } actions: {
                Button("Add Expense") { activeSheet = .add }
                    .buttonStyle(.borderedProminent)
            }
        } else if viewModel.visibleExpenses.isEmpty {
            ContentUnavailableView {
                Label("No Matching Expenses", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("Try a different search or adjust the filters.")
            } actions: {
                Button("Clear Filters") {
                    viewModel.query.clearFilters()
                    viewModel.query.searchText = ""
                }
            }
        }
    }

    @ViewBuilder
    private var toast: some View {
        if let message = userSession.sync.statusMessage {
            ToastView(message: message)
                .task(id: message) {
                    try? await Task.sleep(for: .seconds(2.5))
                    withAnimation { userSession.sync.statusMessage = nil }
                }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { activeSheet = .settings } label: {
                Label("Settings", systemImage: "person.crop.circle")
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            SyncStatusButton(sync: userSession.sync)
            Button { activeSheet = .filter } label: {
                Label(
                    "Sort & Filter",
                    systemImage: viewModel.query.activeFilterCount > 0
                        ? "line.3.horizontal.decrease.circle.fill"
                        : "line.3.horizontal.decrease.circle"
                )
            }
            Button { activeSheet = .add } label: {
                Label("Add Expense", systemImage: "plus")
            }
        }
    }

    // MARK: - Detail & sheets

    @ViewBuilder
    private var detail: some View {
        if let id = selectedId, let expense = viewModel.expense(id: id) {
            ExpenseDetailView(
                expense: expense,
                category: viewModel.category(for: expense.categoryId),
                onEdit: { activeSheet = .edit(expense) },
                onDelete: { pendingDeletion = expense }
            )
        } else {
            ContentUnavailableView(
                "No Expense Selected",
                systemImage: "list.bullet.rectangle",
                description: Text("Choose an expense to see its details.")
            )
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: ActiveSheet) -> some View {
        switch sheet {
        case .add:
            ExpenseFormView(
                viewModel: ExpenseFormViewModel(mode: .add, local: userSession.local, sync: userSession.sync),
                userSession: userSession
            )
        case .edit(let expense):
            ExpenseFormView(
                viewModel: ExpenseFormViewModel(mode: .edit(expense), local: userSession.local, sync: userSession.sync),
                userSession: userSession
            )
        case .filter:
            FilterSheetView(query: $viewModel.query, categories: viewModel.categories)
        case .settings:
            SettingsView(userSession: userSession)
        }
    }
}

private struct SummaryHeader: View {
    let total: Decimal
    let count: Int
    let isFiltering: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(isFiltering ? "Filtered total" : "Total spent")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(Formatting.currency(total))
                .font(.largeTitle.bold())
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("\(count) expense\(count == 1 ? "" : "s")")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
