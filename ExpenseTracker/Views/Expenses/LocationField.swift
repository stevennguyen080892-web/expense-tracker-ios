import SwiftUI

/// Free-text location with place suggestions from Apple Maps.
struct LocationField: View {
    @Binding var text: String
    let onPick: (_ name: String, _ latitude: Double?, _ longitude: Double?) -> Void
    let onManualEdit: () -> Void

    @StateObject private var search = LocationSearchService()
    @FocusState private var isFocused: Bool
    @State private var ignoreNextChange = false
    @State private var isResolving = false

    var body: some View {
        HStack {
            Image(systemName: "mappin.and.ellipse")
                .foregroundStyle(.secondary)
            TextField("Place or address", text: $text)
                .focused($isFocused)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
            if isResolving {
                ProgressView()
            } else if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear location")
            }
        }
        .onChange(of: text) { _, newValue in
            if ignoreNextChange {
                ignoreNextChange = false
                return
            }
            onManualEdit()
            if isFocused {
                search.update(query: newValue)
            }
        }
        .onChange(of: isFocused) { _, focused in
            if !focused { search.clear() }
        }

        if isFocused {
            ForEach(search.suggestions) { suggestion in
                Button {
                    pick(suggestion)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(suggestion.title)
                            .foregroundStyle(.primary)
                        if !suggestion.subtitle.isEmpty {
                            Text(suggestion.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func pick(_ suggestion: LocationSearchService.Suggestion) {
        let name = String(suggestion.displayName.prefix(ExpenseValidator.maxLocationLength))
        if text != name {
            // The programmatic text change must not be treated as a manual edit.
            ignoreNextChange = true
            text = name
        }
        search.clear()
        isFocused = false
        isResolving = true
        Task {
            let coordinate = await search.coordinate(for: suggestion)
            isResolving = false
            onPick(name, coordinate?.latitude, coordinate?.longitude)
        }
    }
}
