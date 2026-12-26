import SwiftUI
import MapKit

struct ExpenseDetailView: View {
    let expense: Expense
    let category: CategoryOption
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    CategoryIcon(category: category, size: 56)
                    Text(Formatting.currency(expense.amount))
                        .font(.system(.largeTitle, design: .rounded).bold())
                        .monospacedDigit()
                    Text(expense.title)
                        .font(.title3)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("Details") {
                LabeledContent("Category", value: category.name)
                LabeledContent("Date", value: expense.date.formatted(date: .long, time: .shortened))
                LabeledContent("Sync") {
                    Label(
                        expense.isPending ? "Waiting to sync" : "Synced",
                        systemImage: expense.isPending ? "icloud.and.arrow.up" : "checkmark.icloud"
                    )
                    .foregroundStyle(expense.isPending ? .orange : .secondary)
                }
            }

            if !expense.locationName.isEmpty {
                Section("Location") {
                    Text(expense.locationName)
                    if let latitude = expense.latitude, let longitude = expense.longitude {
                        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
                        Map(initialPosition: .region(MKCoordinateRegion(
                            center: coordinate,
                            latitudinalMeters: 800,
                            longitudinalMeters: 800
                        ))) {
                            Marker(expense.title, coordinate: coordinate)
                        }
                        .frame(height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    }
                }
            }

            if !expense.notes.isEmpty {
                Section("Notes") {
                    Text(expense.notes)
                }
            }
        }
        .navigationTitle(expense.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Edit", action: onEdit)
                Button(role: .destructive, action: onDelete) {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }
}
