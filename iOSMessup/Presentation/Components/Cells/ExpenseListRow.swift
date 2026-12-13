//
//  ExpenseListRow.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 25/11/26.
//

import SwiftUI
import MUDesignSystem

// MARK: - ExpenseListRow

/// Expense cell that opens the edit sheet on tap and deletes on swipe. A delete can be undone (shake to undo) and a
/// failed one offers "Try Again".
struct ExpenseListRow: View {
    @Environment(\.expenseService) private var expenseService
    @Environment(\.undoManager) private var undoManager
    @State private var deleteError: (any Error)?
    @State private var deleteCount = 0
    let expense: Expense
    @Binding var selectedItem: Expense?

    var body: some View {
        ExpenseCellView(expense: expense)
            .selectableCell { selectedItem = expense }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button("Delete", role: .destructive, action: delete)
            }
            .sensoryFeedback(.success, trigger: deleteCount)
            .errorAlert("Couldn't delete expense", error: $deleteError, retry: delete)
    }

    private func delete() {
        let service = expenseService
        let expense = expense
        Task {
            do {
                try await service.delete(expense)
                deleteCount += 1
                undoManager?.registerDeletion(named: "Delete Expense") {
                    try? await service.addExpense(expense)
                }
            } catch {
                deleteError = error
            }
        }
    }
}

// MARK: - Preview

#Preview {
    List {
        ExpenseListRow(expense: .mock, selectedItem: .constant(nil))
    }
    .listStyle(.insetGrouped)
}
