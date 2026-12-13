//
//  IncomeSheetViewModifier.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 2/2/25.
//

import SwiftUI

// MARK: - AddIncomeSheetModifier

struct AddIncomeSheetModifier: ViewModifier {
    @Environment(\.incomeService) private var incomeService
    @Binding var isPresented: Bool
    let defaultDate: Date
    var onSubmit: (Income) async throws -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isPresented) {
                // Read when the sheet opens, so the list does not observe the incomes for this.
                let lastSource = incomeService.lastIncomes(limit: 1).first?.source ?? .salary
                IncomeFormView(mode: .add(defaultDate: defaultDate, defaultSource: lastSource), onSubmit: onSubmit)
            }
    }
}

extension View {
    /// `defaultDate` pre-fills the date (the period being viewed); the source defaults to the latest income's.
    func addIncomeSheet(isPresented: Binding<Bool>,
                        defaultDate: Date = .now,
                        onSubmit: @escaping (Income) async throws -> Void) -> some View {
        modifier(AddIncomeSheetModifier(isPresented: isPresented, defaultDate: defaultDate, onSubmit: onSubmit))
    }
}

// MARK: - EditIncomeSheetModifier

struct EditIncomeSheetModifier: ViewModifier {
    @Binding var income: Income?
    var onSubmit: (Income) async throws -> Void

    func body(content: Content) -> some View {
        content
            .sheet(item: $income) { income in
                IncomeFormView(mode: .edit(income), onSubmit: onSubmit)
            }
    }
}

extension View {
    /// Presents the edit form while `income` is non-nil and clears it on dismiss.
    func editIncomeSheet(income: Binding<Income?>, onSubmit: @escaping (Income) async throws -> Void) -> some View {
        modifier(EditIncomeSheetModifier(income: income, onSubmit: onSubmit))
    }
}
