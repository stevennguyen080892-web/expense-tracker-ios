import Foundation
import Observation

@Observable
@MainActor
final class CategoryViewModel {
    private(set) var customCategories: [ExpenseCategory] = []
    var errorMessage: String?

    @ObservationIgnored private let local: LocalStore
    @ObservationIgnored private let sync: SyncViewModel

    init(local: LocalStore, sync: SyncViewModel) {
        self.local = local
        self.sync = sync
        reload()
    }

    var defaultCategories: [CategoryOption] { DefaultCategories.all }

    func reload() {
        customCategories = (try? local.customCategories()) ?? []
    }

    func usageCount(of categoryId: String) -> Int {
        (try? local.expenseCount(categoryId: categoryId)) ?? 0
    }

    /// Creates or updates a custom category.
    /// - Returns: the category id on success.
    func save(name: String, iconName: String, colorHex: String, editing: ExpenseCategory?) -> Result<String, CategoryValidationError> {
        let existing = (try? local.categoryOptions()) ?? DefaultCategories.all
        switch CategoryValidator.validate(name: name, existing: existing, editingId: editing?.id) {
        case .failure(let error):
            return .failure(error)
        case .success(let validName):
            do {
                let id: String
                if let editing {
                    try local.updateCategory(editing, name: validName, iconName: iconName, colorHex: colorHex)
                    id = editing.id
                } else {
                    id = try local.addCategory(name: validName, iconName: iconName, colorHex: colorHex).id
                }
                reload()
                sync.didWriteLocally(categoryIds: [id])
                return .success(id)
            } catch {
                return .failure(.saveFailed(error.localizedDescription))
            }
        }
    }

    /// Expenses using the category are moved to "Other".
    func delete(_ category: ExpenseCategory) {
        let categoryId = category.id
        do {
            let movedExpenseIds = try local.deleteCategory(category)
            reload()
            sync.didWriteLocally(expenseIds: Set(movedExpenseIds), categoryIds: [categoryId])
        } catch {
            errorMessage = "Couldn't delete the category. \(error.localizedDescription)"
        }
    }
}
