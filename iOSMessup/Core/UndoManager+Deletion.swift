//
//  UndoManager+Deletion.swift
//  iOSMessup
//

import SwiftUI

extension UndoManager {
    /// Registers the undo of a delete: `restore` re-creates the removed record(s) and runs on the main actor.
    /// Call it right after the delete succeeds, with the deleted value captured by the closure. Views get the
    /// manager from `@Environment(\.undoManager)` (nil when there is no window, hence the optional chain at call sites:
    /// `undoManager?.registerDeletion(named: "Delete Expense") { try? await service.addExpense(expense) }`).
    func registerDeletion(named actionName: LocalizedStringResource,
                          restore: @escaping @MainActor () async -> Void) {
        registerUndo(withTarget: self) { _ in
            Task { @MainActor in await restore() }
        }
        setActionName(String(localized: actionName))
    }
}
