import SwiftUI

struct FilterSheetView: View {
    @Binding var query: ExpenseQuery
    let categories: [CategoryOption]

    @Environment(\.dismiss) private var dismiss
    /// Edited copy; applied only on "Apply" so the list does not jump while choosing.
    @State private var draft: ExpenseQuery

    init(query: Binding<ExpenseQuery>, categories: [CategoryOption]) {
        _query = query
        self.categories = categories
        _draft = State(initialValue: query.wrappedValue)
    }

    private var isRangeValid: Bool {
        guard let start = draft.startDate, let end = draft.endDate else { return true }
        return Calendar.current.startOfDay(for: start) <= Calendar.current.startOfDay(for: end)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Sort by") {
                    Picker("Sort by", selection: $draft.sort) {
                        ForEach(ExpenseSort.allCases) { sort in
                            Text(sort.title).tag(sort)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section {
                    Toggle("From", isOn: Binding(
                        get: { draft.startDate != nil },
                        set: { draft.startDate = $0 ? Calendar.current.date(byAdding: .month, value: -1, to: draft.endDate ?? .now) : nil }
                    ))
                    if draft.startDate != nil {
                        DatePicker("Start date", selection: Binding(
                            get: { draft.startDate ?? .now },
                            set: { draft.startDate = $0 }
                        ), in: ...Date.now, displayedComponents: .date)
                    }
                    Toggle("To", isOn: Binding(
                        get: { draft.endDate != nil },
                        set: { draft.endDate = $0 ? .now : nil }
                    ))
                    if draft.endDate != nil {
                        DatePicker("End date", selection: Binding(
                            get: { draft.endDate ?? .now },
                            set: { draft.endDate = $0 }
                        ), in: ...Date.now, displayedComponents: .date)
                    }
                } header: {
                    Text("Date range")
                } footer: {
                    if !isRangeValid {
                        Text("Start date must be on or before end date.")
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    ForEach(categories) { category in
                        Button {
                            if draft.categoryIds.contains(category.id) {
                                draft.categoryIds.remove(category.id)
                            } else {
                                draft.categoryIds.insert(category.id)
                            }
                        } label: {
                            HStack {
                                CategoryIcon(category: category, size: 28)
                                Text(category.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if draft.categoryIds.contains(category.id) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                        .accessibilityAddTraits(draft.categoryIds.contains(category.id) ? .isSelected : [])
                    }
                } header: {
                    Text("Categories")
                } footer: {
                    Text(draft.categoryIds.isEmpty ? "Showing all categories." : "\(draft.categoryIds.count) selected.")
                }
            }
            .navigationTitle("Sort & Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") {
                        draft.clearFilters()
                        draft.sort = .dateDescending
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        draft.searchText = query.searchText
                        query = draft
                        dismiss()
                    }
                    .bold()
                    .disabled(!isRangeValid)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
