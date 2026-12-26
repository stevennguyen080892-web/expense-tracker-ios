import SwiftUI

struct CategoryIcon: View {
    let category: CategoryOption
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: category.iconName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color(hex: category.colorHex).gradient, in: Circle())
            .accessibilityHidden(true)
    }
}

struct FieldError: View {
    let message: String?

    var body: some View {
        if let message {
            Label(message, systemImage: "exclamationmark.circle.fill")
                .font(.footnote)
                .foregroundStyle(.red)
                .accessibilityLabel("Error: \(message)")
        }
    }
}

struct SyncStatusButton: View {
    let sync: SyncViewModel

    var body: some View {
        Button {
            Task { await sync.syncNow() }
        } label: {
            Group {
                if sync.isSyncing {
                    ProgressView()
                } else if !sync.isOnline {
                    Image(systemName: "icloud.slash")
                        .foregroundStyle(.secondary)
                } else if sync.pendingCount > 0 {
                    Image(systemName: "arrow.triangle.2.circlepath.icloud")
                        .foregroundStyle(.orange)
                        .overlay(alignment: .topTrailing) {
                            Text("\(min(sync.pendingCount, 99))")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .padding(3)
                                .background(.orange, in: Capsule())
                                .offset(x: 10, y: -8)
                        }
                } else {
                    Image(systemName: "checkmark.icloud")
                }
            }
        }
        .disabled(sync.isSyncing)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        if sync.isSyncing { return "Syncing" }
        if !sync.isOnline { return "Offline" }
        if sync.pendingCount > 0 { return "\(sync.pendingCount) changes not synced. Sync now" }
        return "All changes synced"
    }
}

struct ToastView: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 4, y: 2)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

struct MissingConfigurationView: View {
    var body: some View {
        ContentUnavailableView {
            Label("Firebase is not configured", systemImage: "gearshape.2")
        } description: {
            Text("Add your GoogleService-Info.plist to ExpenseTracker/Resources, run `xcodegen` again and rebuild. See README for details.")
        }
    }
}
