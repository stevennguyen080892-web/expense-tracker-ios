import Foundation

/// Value type used by the UI for both predefined and custom categories.
struct CategoryOption: Identifiable, Hashable {
    let id: String
    let name: String
    let iconName: String
    let colorHex: String
    let isDefault: Bool
}

enum DefaultCategories {
    static let otherId = "default.other"

    static let all: [CategoryOption] = [
        CategoryOption(id: "default.food", name: "Food", iconName: "fork.knife", colorHex: "#FF9500", isDefault: true),
        CategoryOption(id: "default.transportation", name: "Transportation", iconName: "car.fill", colorHex: "#007AFF", isDefault: true),
        CategoryOption(id: "default.entertainment", name: "Entertainment", iconName: "film", colorHex: "#FF2D55", isDefault: true),
        CategoryOption(id: "default.utilities", name: "Utilities", iconName: "bolt.fill", colorHex: "#FFCC00", isDefault: true),
        CategoryOption(id: "default.shopping", name: "Shopping", iconName: "bag.fill", colorHex: "#AF52DE", isDefault: true),
        CategoryOption(id: "default.health", name: "Health", iconName: "cross.case.fill", colorHex: "#FF3B30", isDefault: true),
        CategoryOption(id: "default.education", name: "Education", iconName: "book.fill", colorHex: "#5856D6", isDefault: true),
        CategoryOption(id: otherId, name: "Other", iconName: "ellipsis.circle.fill", colorHex: "#8E8E93", isDefault: true)
    ]

    static var other: CategoryOption { all.first { $0.id == otherId }! }

    static func option(for id: String) -> CategoryOption? {
        all.first { $0.id == id }
    }

    /// Choices offered when creating a custom category.
    static let iconChoices = [
        "tag.fill", "cart.fill", "house.fill", "gift.fill", "pawprint.fill", "airplane",
        "gamecontroller.fill", "cup.and.saucer.fill", "dumbbell.fill", "phone.fill",
        "wrench.and.screwdriver.fill", "heart.fill", "creditcard.fill", "leaf.fill"
    ]

    static let colorChoices = [
        "#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#00C7BE",
        "#30B0C7", "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#A2845E", "#8E8E93"
    ]
}
