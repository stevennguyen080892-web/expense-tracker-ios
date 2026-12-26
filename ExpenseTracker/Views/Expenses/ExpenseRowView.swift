import SwiftUI

struct ExpenseRowView: View {
    let expense: Expense
    let category: CategoryOption

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: category)

            VStack(alignment: .leading, spacing: 2) {
                Text(expense.title)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(Formatting.currency(expense.amount))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                if expense.isPending {
                    Image(systemName: "icloud.and.arrow.up")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .accessibilityLabel("Not synced yet")
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        var parts = [category.name, expense.date.formatted(date: .abbreviated, time: .omitted)]
        if !expense.locationName.isEmpty {
            parts.append(expense.locationName)
        }
        return parts.joined(separator: " · ")
    }
}
