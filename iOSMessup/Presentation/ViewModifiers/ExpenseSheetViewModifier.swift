//
//  ExpenseSheetViewModifier.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 23/1/25.
//

import SwiftUI

// MARK: - AddExpenseSheetModifier

struct AddExpenseSheetModifier: ViewModifier {
    @Binding var isPresented: Bool
    var entry: ExpenseFormView.Entry
    var onSubmit: (_ expense: Expense) async throws -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isPresented) {
                ExpenseFormView(mode: .add, entry: entry, onSubmit: onSubmit)
            }
    }
}

// MARK: - EditExpenseSheetModifier

struct EditExpenseSheetModifier: ViewModifier {
    @Binding var item: Expense?
    var onSubmit: (_ expense: Expense) async throws -> Void

    func body(content: Content) -> some View {
        content
            .sheet(item: $item) { expense in
                ExpenseFormView(mode: .edit(expense), onSubmit: onSubmit)
            }
    }
}

// MARK: - View API

extension View {
    /// `entry` picks the capture path the form opens straight into (scan, photo, describe); default is the plain form.
    func addExpenseSheet(isPresented: Binding<Bool>,
                         entry: ExpenseFormView.Entry = .manual,
                         onSubmit: @escaping (_ expense: Expense) async throws -> Void) -> some View {
        modifier(AddExpenseSheetModifier(isPresented: isPresented, entry: entry, onSubmit: onSubmit))
    }

    func editExpenseSheet(item: Binding<Expense?>, onSubmit: @escaping (_ expense: Expense) async throws -> Void) -> some View {
        modifier(EditExpenseSheetModifier(item: item, onSubmit: onSubmit))
    }
}
