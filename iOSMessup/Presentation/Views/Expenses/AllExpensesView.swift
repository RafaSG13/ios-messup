//
//  AllExpensesView.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 22/1/25.
//

import SwiftUI
import MUDesignSystem

// MARK: - AllExpensesView

/// Every expense of one period, grouped by day, searchable.
struct AllExpensesView: View {
    @Environment(\.expenseService) private var expenseService
    let period: Period
    @State private var selectedItem: Expense?
    @State private var shouldPresentAddExpense = false
    @State private var searchText = ""

    var body: some View {
        List {
            AllExpensesSections(period: period,
                                searchText: searchText,
                                isPresentingAddExpense: $shouldPresentAddExpense,
                                selectedItem: $selectedItem)
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(MUSpacer.size04)
        .searchable(text: $searchText, placement: .toolbar)
        .searchToolbarBehavior(.minimize)
        .navigationTitle("All expenses")
        .navigationSubtitle(period.label)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add expense", systemImage: "plus") {
                    shouldPresentAddExpense = true
                }
                .buttonStyle(.glassProminent)
            }
        }
        .editExpenseSheet(item: $selectedItem,
                          onSubmit: expenseService.updateExpense(with:))
        .addExpenseSheet(isPresented: $shouldPresentAddExpense,
                         onSubmit: expenseService.addExpense)
    }
}

// MARK: - AllExpensesSections

/// Reads and groups the expenses, so presenting a sheet or selecting a row (state of the screen root) does not
/// group every transaction again.
private struct AllExpensesSections: View {
    @Environment(\.expenseService) private var expenseService
    let period: Period
    let searchText: String
    @Binding var isPresentingAddExpense: Bool
    @Binding var selectedItem: Expense?

    var body: some View {
        let sections = expenseService.filteredExpenses(on: searchText)
            .filter { period.contains($0.date) }
            .groupedByDay(date: \.date)

        if sections.isEmpty {
            AllExpensesEmptyState(searchText: searchText, isPresentingAddExpense: $isPresentingAddExpense)
        }
        ForEach(sections) { section in
            Section {
                ForEach(section.items) { expense in
                    ExpenseListRow(expense: expense, selectedItem: $selectedItem)
                }
            } header: {
                Text(section.day, format: .dateTime.weekday(.wide).day().month(.wide))
            }
        }
    }
}

// MARK: - AllExpensesEmptyState

private struct AllExpensesEmptyState: View {
    let searchText: String
    @Binding var isPresentingAddExpense: Bool

    var body: some View {
        Group {
            if searchText.isEmpty {
                MUEmptyState("No expenses",
                             systemImage: "creditcard",
                             description: "Nothing was spent in this period.",
                             actionTitle: "Add expense") {
                    isPresentingAddExpense = true
                }
            } else {
                ContentUnavailableView.search(text: searchText)
            }
        }
        .clearListRow()
    }
}

// MARK: - Previews

#Preview("Mock data") {
    NavigationStack {
        AllExpensesView(period: Period(kind: .month, containing: .now))
    }
}

#Preview("Empty") {
    NavigationStack {
        AllExpensesView(period: Period(kind: .month, containing: .now))
            .environment(\.expenseService, MockExpensesService(initialExpenses: [], delay: 0))
    }
}

#Preview("Failing service") {
    NavigationStack {
        AllExpensesView(period: Period(kind: .month, containing: .now))
            .environment(\.expenseService, MockExpensesService(delay: 0, shouldFail: true))
    }
}
