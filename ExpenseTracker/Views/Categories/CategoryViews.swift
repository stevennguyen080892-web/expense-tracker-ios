import SwiftUI

struct CategoryListView: View {
    @State private var viewModel: CategoryViewModel
    @State private var editTarget: EditTarget?
    @State private var pendingDeletion: ExpenseCategory?

    private enum EditTarget: Identifiable {
        case new
        case existing(ExpenseCategory)

        var id: String {
            switch self {
            case .new: return "new"
            case .existing(let category): return category.id
            }
        }

        var category: ExpenseCategory? {
            if case .existing(let category) = self { return category }
            return nil
        }
    }

    init(viewModel: CategoryViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            Section {
                if viewModel.customCategories.isEmpty {
                    Text("No custom categories yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(viewModel.customCategories) { category in
                    Button {
                        editTarget = .existing(category)
                    } label: {
                        CategoryRow(category: category.option, usage: viewModel.usageCount(of: category.id))
                    }
                    .swipeActions {
                        Button { pendingDeletion = category } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(.red)
                    }
                }
            } header: {
                Text("Custom")
            }

            Section {
                ForEach(viewModel.defaultCategories) { category in
                    CategoryRow(category: category, usage: viewModel.usageCount(of: category.id))
                }
            } header: {
                Text("Default")
            } footer: {
                Text("Default categories are available on every account and can't be changed.")
            }
        }
        .navigationTitle("Categories")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { editTarget = .new } label: {
                    Label("New Category", systemImage: "plus")
                }
            }
        }
        .sheet(item: $editTarget) { target in
            CategoryFormView(viewModel: viewModel, editing: target.category)
        }
        .confirmationDialog(
            "Delete this category?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { category in
            Button("Delete", role: .destructive) { viewModel.delete(category) }
        } message: { category in
            let count = viewModel.usageCount(of: category.id)
            Text(count == 0
                 ? "\"\(category.name)\" is not used by any expense."
                 : "\(count) expense\(count == 1 ? "" : "s") will be moved to \"Other\".")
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
}

private struct CategoryRow: View {
    let category: CategoryOption
    let usage: Int

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: category, size: 32)
            Text(category.name)
                .foregroundStyle(.primary)
            Spacer()
            Text("\(usage)")
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityLabel("\(usage) expenses")
        }
    }
}

struct CategoryFormView: View {
    let viewModel: CategoryViewModel
    let editing: ExpenseCategory?
    var onSaved: (String) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var iconName: String
    @State private var colorHex: String
    @State private var errorMessage: String?

    init(viewModel: CategoryViewModel, editing: ExpenseCategory?, onSaved: @escaping (String) -> Void = { _ in }) {
        self.viewModel = viewModel
        self.editing = editing
        self.onSaved = onSaved
        _name = State(initialValue: editing?.name ?? "")
        _iconName = State(initialValue: editing?.iconName ?? DefaultCategories.iconChoices[0])
        _colorHex = State(initialValue: editing?.colorHex ?? DefaultCategories.colorChoices[6])
    }

    private var preview: CategoryOption {
        CategoryOption(id: "preview", name: name, iconName: iconName, colorHex: colorHex, isDefault: false)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        VStack(spacing: 8) {
                            CategoryIcon(category: preview, size: 64)
                            Text(name.isEmpty ? "Category name" : name)
                                .foregroundStyle(name.isEmpty ? .secondary : .primary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }

                Section {
                    TextField("e.g. Coffee", text: $name)
                        .textInputAutocapitalization(.words)
                        .onChange(of: name) { errorMessage = nil }
                    FieldError(message: errorMessage)
                } header: {
                    Text("Name")
                }

                Section("Icon") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 12)], spacing: 12) {
                        ForEach(DefaultCategories.iconChoices, id: \.self) { icon in
                            Button {
                                iconName = icon
                            } label: {
                                Image(systemName: icon)
                                    .font(.title3)
                                    .frame(width: 44, height: 44)
                                    .foregroundStyle(icon == iconName ? Color(hex: colorHex) : .primary)
                                    .background(
                                        icon == iconName ? Color(hex: colorHex).opacity(0.18) : Color(.tertiarySystemFill),
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(icon)
                            .accessibilityAddTraits(icon == iconName ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Color") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 36), spacing: 12)], spacing: 12) {
                        ForEach(DefaultCategories.colorChoices, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 32, height: 32)
                                    .overlay {
                                        if hex == colorHex {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Color \(hex)")
                            .accessibilityAddTraits(hex == colorHex ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(editing == nil ? "New Category" : "Edit Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .bold()
                }
            }
        }
    }

    private func save() {
        switch viewModel.save(name: name, iconName: iconName, colorHex: colorHex, editing: editing) {
        case .success(let id):
            onSaved(id)
            dismiss()
        case .failure(let error):
            errorMessage = error.message
        }
    }
}
