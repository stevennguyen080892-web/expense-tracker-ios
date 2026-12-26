import SwiftUI

struct ExpenseFormView: View {
    @State private var viewModel: ExpenseFormViewModel
    let userSession: UserSession

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: ExpenseField?
    @State private var showDiscardConfirm = false
    @State private var showNewCategory = false

    init(viewModel: ExpenseFormViewModel, userSession: UserSession) {
        _viewModel = State(initialValue: viewModel)
        self.userSession = userSession
    }

    var body: some View {
        NavigationStack {
            Form {
                detailsSection
                categorySection
                locationSection
                notesSection
            }
            .navigationTitle(viewModel.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .onChange(of: viewModel.snapshot) {
                viewModel.revalidateIfNeeded()
            }
            .interactiveDismissDisabled(viewModel.hasChanges)
            .confirmationDialog("Discard your changes?", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
            .sheet(isPresented: $showNewCategory) {
                CategoryFormView(
                    viewModel: CategoryViewModel(local: userSession.local, sync: userSession.sync),
                    editing: nil
                ) { newId in
                    viewModel.reloadCategories()
                    viewModel.categoryId = newId
                }
            }
            .alert(
                "Couldn't save",
                isPresented: Binding(get: { viewModel.saveError != nil }, set: { if !$0 { viewModel.saveError = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.saveError ?? "")
            }
        }
    }

    // MARK: - Sections

    private var detailsSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                TextField("Title", text: $viewModel.title)
                    .focused($focusedField, equals: .title)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .amount }
                FieldError(message: viewModel.error(for: .title))
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(Formatting.currencyCode)
                        .foregroundStyle(.secondary)
                        .monospaced()
                    TextField("0", text: $viewModel.amountText)
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .amount)
                        .monospacedDigit()
                        .onChange(of: viewModel.amountText) { oldValue, newValue in
                            viewModel.amountTextChanged(from: oldValue, to: newValue)
                        }
                }
                FieldError(message: viewModel.error(for: .amount))
            }

            VStack(alignment: .leading, spacing: 4) {
                DatePicker(
                    "Date",
                    selection: $viewModel.date,
                    in: ...Date.now,
                    displayedComponents: [.date, .hourAndMinute]
                )
                FieldError(message: viewModel.error(for: .date))
            }
        } header: {
            Text("Details")
        }
    }

    private var categorySection: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Picker("Category", selection: $viewModel.categoryId) {
                    Text("Select…").tag(String?.none)
                    ForEach(viewModel.categories) { category in
                        Label(category.name, systemImage: category.iconName)
                            .tag(Optional(category.id))
                    }
                }
                .pickerStyle(.navigationLink)
                FieldError(message: viewModel.error(for: .category))
            }
            Button {
                showNewCategory = true
            } label: {
                Label("New Category", systemImage: "plus.circle")
            }
        } header: {
            Text("Category")
        }
    }

    private var locationSection: some View {
        Section {
            LocationField(
                text: $viewModel.locationName,
                onPick: { name, latitude, longitude in
                    viewModel.setLocation(name: name, latitude: latitude, longitude: longitude)
                },
                onManualEdit: { viewModel.clearCoordinate() }
            )
            FieldError(message: viewModel.error(for: .location))
        } header: {
            Text("Location")
        } footer: {
            Text("Optional. Type freely or pick a suggestion to save it on a map.")
        }
    }

    private var notesSection: some View {
        Section {
            TextField("Add a note", text: $viewModel.notes, axis: .vertical)
                .lineLimit(3...8)
                .focused($focusedField, equals: .notes)
            HStack {
                FieldError(message: viewModel.error(for: .notes))
                Spacer()
                Text("\(viewModel.notes.count)/\(ExpenseValidator.maxNotesLength)")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(viewModel.notes.count > ExpenseValidator.maxNotesLength ? .red : .secondary)
            }
        } header: {
            Text("Notes")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
                if viewModel.hasChanges {
                    showDiscardConfirm = true
                } else {
                    dismiss()
                }
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Save") {
                focusedField = nil
                if viewModel.save() {
                    dismiss()
                }
            }
            .bold()
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { focusedField = nil }
        }
    }
}
