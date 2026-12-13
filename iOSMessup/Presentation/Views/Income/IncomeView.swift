//
//  IncomeView.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 17/11/26.
//

import SwiftUI
import MUDesignSystem

// MARK: - IncomeSearchScope

private enum IncomeSearchScope: Hashable {
    case allTime
    case thisPeriod
}

// MARK: - IncomeView

/// Owns the screen state (period, search, sheets). Data reads live in the list's sections, so a keystroke in the
/// search field does not rebuild the summary cards.
struct IncomeView: View {
    @Environment(\.incomeService) private var incomeService
    @Binding private var kind: PeriodKind
    @Binding private var anchor: Date
    @State private var selectedIncome: Income?
    @State private var isAddingIncome = false
    @State private var searchText = ""
    @State private var scope = IncomeSearchScope.allTime

    init(kind: Binding<PeriodKind>, anchor: Binding<Date>) {
        _kind = kind
        _anchor = anchor
    }

    var body: some View {
        NavigationStack {
            IncomeList(kind: $kind,
                       anchor: $anchor,
                       searchesAllTime: !searchText.isEmpty && scope == .allTime,
                       searchText: searchText,
                       selectedIncome: $selectedIncome,
                       isAddingIncome: $isAddingIncome)
                .searchable(text: $searchText, placement: .toolbar)
                .searchScopes($scope, activation: .onSearchPresentation) {
                    Text("All time").tag(IncomeSearchScope.allTime)
                    Text("This period").tag(IncomeSearchScope.thisPeriod)
                }
                .searchToolbarBehavior(.minimize)
                .navigationTitle("Income")
                .navigationBarTitleDisplayMode(.large)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Add income", systemImage: "plus") {
                            isAddingIncome = true
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
                .editIncomeSheet(income: $selectedIncome) { income in
                    try await incomeService.updateIncome(with: income)
                }
                .addIncomeSheet(isPresented: $isAddingIncome,
                                defaultDate: Period(kind: kind, containing: anchor).entryDate()) { income in
                    try await incomeService.createIncome(income)
                }
        }
    }
}

// MARK: - IncomeList

private struct IncomeList: View {
    @Environment(\.incomeService) private var incomeService
    @Environment(\.expenseService) private var expenseService
    @Environment(\.debtsService) private var debtsService
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Binding var kind: PeriodKind
    @Binding var anchor: Date
    let searchesAllTime: Bool
    let searchText: String
    @Binding var selectedIncome: Income?
    @Binding var isAddingIncome: Bool
    @State private var lastDeleted: Income?
    @State private var restoreError: (any Error)?

    var body: some View {
        // The picker and balance make sense with any data (expenses and debts count in the balance), not only income.
        let hasData = !incomeService.incomes.isEmpty
            || !expenseService.expenses.isEmpty
            || !debtsService.entries.isEmpty

        List {
            if hasData {
                if !searchesAllTime {
                    Section {
                        PeriodPicker(kind: $kind, anchor: $anchor)
                    }
                    IncomeSummarySections(kind: kind, anchor: anchor)
                }
                IncomeResultsSections(kind: kind,
                                      anchor: anchor,
                                      searchText: searchText,
                                      searchesAllTime: searchesAllTime,
                                      selectedIncome: $selectedIncome,
                                      isAddingIncome: $isAddingIncome,
                                      lastDeleted: $lastDeleted)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(MUSpacer.size04)
        .frame(maxWidth: horizontalSizeClass == .regular ? 720 : .infinity)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        .overlay {
            if !hasData {
                IncomeEmptyState(isAddingIncome: $isAddingIncome)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let income = lastDeleted {
                UndoDeleteBar(income: income, lastDeleted: $lastDeleted, error: $restoreError)
            }
        }
        .errorAlert("Couldn't restore income", error: $restoreError)
    }
}

// MARK: - IncomeEmptyState

/// "No income" for a brand-new store; a failed initial load shows "Couldn't load" with a retry instead.
private struct IncomeEmptyState: View {
    @Environment(\.loadStatus) private var loadStatus
    @Environment(\.retryLoad) private var retryLoad
    @Binding var isAddingIncome: Bool

    var body: some View {
        if case .error = loadStatus {
            ContentUnavailableView {
                Label("Couldn't load your data", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Your income could not be read.")
            } actions: {
                Button("Try again", action: retryLoad)
            }
        } else {
            MUEmptyState("No income",
                         systemImage: "arrow.down.circle",
                         description: "Add your salary, gifts and other money coming in.",
                         actionTitle: "Add income") {
                isAddingIncome = true
            }
        }
    }
}

// MARK: - UndoDeleteBar

/// Visible undo after a delete (shake-to-undo is not discoverable); disappears after a few seconds.
private struct UndoDeleteBar: View {
    @Environment(\.incomeService) private var incomeService
    let income: Income
    @Binding var lastDeleted: Income?
    @Binding var error: (any Error)?

    var body: some View {
        Button("Undo delete of \(income.concept)", systemImage: "arrow.uturn.backward", action: undo)
            .buttonStyle(.glass)
            .padding(.bottom, MUSpacer.size02)
            .task(id: income.id) {
                try? await Task.sleep(for: .seconds(6))
                lastDeleted = nil
            }
    }

    private func undo() {
        Task {
            do {
                try await incomeService.restore(income)
                lastDeleted = nil
            } catch {
                self.error = error
            }
        }
    }
}

// MARK: - IncomeSummarySections

private struct IncomeSummarySections: View {
    @Environment(\.incomeService) private var incomeService
    @Environment(\.expenseService) private var expenseService
    @Environment(\.debtsService) private var debtsService
    let kind: PeriodKind
    let anchor: Date

    var body: some View {
        let period = Period(kind: kind, containing: anchor)
        let summary = PeriodSummary(period: period,
                                    expenses: expenseService.expenses,
                                    incomes: incomeService.incomes,
                                    debts: debtsService.entries)

        Section {
            IncomeSummaryCard(summary: summary)
                .clearListRow(insets: EdgeInsets())
        }
        Section {
            BalanceSummaryCard(summary: summary, isCurrent: period.contains(.now))
                .clearListRow(insets: EdgeInsets())
        }
    }
}

// MARK: - IncomeResultsSections

private struct IncomeResultsSections: View {
    @Environment(\.incomeService) private var incomeService
    @Environment(\.currencyCode) private var currencyCode
    let kind: PeriodKind
    let anchor: Date
    let searchText: String
    let searchesAllTime: Bool
    @Binding var selectedIncome: Income?
    @Binding var isAddingIncome: Bool
    @Binding var lastDeleted: Income?

    var body: some View {
        let period = Period(kind: kind, containing: anchor)
        let matches = incomeService.filteredIncomes(on: searchText)
        let shown = searchesAllTime ? matches : matches.filter { period.contains($0.date) }
        let byMonth = kind == .year && !searchesAllTime
        let sections = byMonth ? shown.groupedByMonth() : shown.singleSection()

        if sections.isEmpty {
            Section {
                if searchesAllTime || incomeService.incomes.contains(where: { period.contains($0.date) }) {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    EmptyPeriodView(period: period, isAddingIncome: $isAddingIncome)
                }
            }
            .clearListRow()
        }
        ForEach(sections) { section in
            Section {
                ForEach(section.items) { income in
                    IncomeListRow(income: income,
                                  showsYear: searchesAllTime,
                                  selectedIncome: $selectedIncome,
                                  lastDeleted: $lastDeleted)
                }
            } header: {
                let total = section.total.formattedMoney(code: currencyCode)
                if byMonth {
                    Text("\(section.start, format: .dateTime.month(.wide)) · \(total)")
                } else if searchesAllTime {
                    Text("Results · \(total)")
                } else {
                    Text("Received · \(total)")
                }
            }
        }
    }
}

// MARK: - EmptyPeriodView

private struct EmptyPeriodView: View {
    let period: Period
    @Binding var isAddingIncome: Bool

    var body: some View {
        ContentUnavailableView {
            Label("No income in this period", systemImage: "arrow.down.circle")
        } description: {
            Text("Nothing logged for \(label)")
        } actions: {
            Button("Add income") { isAddingIncome = true }
        }
    }

    private var label: String {
        switch period.kind {
        case .week: period.start.formatted(.dateTime.day().month(.abbreviated).year())
        case .month: period.start.formatted(.dateTime.month(.wide).year())
        case .year: period.start.formatted(.dateTime.year())
        }
    }
}

// MARK: - IncomeListRow

private struct IncomeListRow: View {
    @Environment(\.incomeService) private var incomeService
    @Environment(\.undoManager) private var undoManager
    let income: Income
    let showsYear: Bool
    @Binding var selectedIncome: Income?
    @Binding var lastDeleted: Income?
    @State private var deleteError: (any Error)?
    @State private var duplicateError: (any Error)?

    var body: some View {
        IncomeCellView(income: income, showsYear: showsYear)
            .selectableCell { selectedIncome = income }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button("Delete", role: .destructive, action: delete)
            }
            .contextMenu {
                Button("Duplicate", systemImage: "plus.square.on.square", action: duplicate)
                Button("Delete", systemImage: "trash", role: .destructive, action: delete)
            }
            .errorAlert("Couldn't delete income", error: $deleteError, retry: delete)
            .errorAlert("Couldn't duplicate income", error: $duplicateError, retry: duplicate)
    }

    private func delete() {
        let income = income
        let service = incomeService
        Task {
            do {
                try await service.deleteIncome(income)
                lastDeleted = income
                undoManager?.registerDeletion(named: "Delete Income") {
                    try? await service.restore(income)
                }
            } catch {
                deleteError = error
            }
        }
    }

    private func duplicate() {
        let copy = Income(concept: income.concept, amount: income.amount, date: .now, source: income.source)
        Task {
            do {
                try await incomeService.createIncome(copy)
            } catch {
                duplicateError = error
            }
        }
    }
}

// MARK: - IncomeServiceProtocol

private extension IncomeServiceProtocol {
    /// Re-creates a deleted income with its original `id`; no-op when it is already back (undo via the bar and via
    /// the system undo must not duplicate it).
    func restore(_ income: Income) async throws {
        guard !incomes.contains(where: { $0.id == income.id }) else { return }
        try await createIncome(income)
    }
}

// MARK: - Preview

#Preview("Mock data") {
    @Previewable @State var kind = PeriodKind.month
    @Previewable @State var anchor = Date.now
    IncomeView(kind: $kind, anchor: $anchor)
}

#Preview("Year") {
    @Previewable @State var kind = PeriodKind.year
    @Previewable @State var anchor = Date.now
    IncomeView(kind: $kind, anchor: $anchor)
}

#Preview("Empty period") {
    @Previewable @State var kind = PeriodKind.month
    @Previewable @State var anchor = Date.now
    IncomeView(kind: $kind, anchor: $anchor)
        .environment(\.incomeService, MockIncomeService(initialIncomes: [], delay: 0))
}

#Preview("No data") {
    @Previewable @State var kind = PeriodKind.month
    @Previewable @State var anchor = Date.now
    IncomeView(kind: $kind, anchor: $anchor)
        .environment(\.incomeService, MockIncomeService(initialIncomes: [], delay: 0))
        .environment(\.expenseService, MockExpensesService(initialExpenses: [], delay: 0))
        .environment(\.debtsService, MockDebtsService(initialPeople: [], initialEntries: []))
}

#Preview("Load failed") {
    @Previewable @State var kind = PeriodKind.month
    @Previewable @State var anchor = Date.now
    IncomeView(kind: $kind, anchor: $anchor)
        .environment(\.incomeService, MockIncomeService(initialIncomes: [], delay: 0))
        .environment(\.expenseService, MockExpensesService(initialExpenses: [], delay: 0))
        .environment(\.debtsService, MockDebtsService(initialPeople: [], initialEntries: []))
        .environment(\.loadStatus, .error(CocoaError(.fileReadUnknown)))
}

#Preview("Failing service") {
    @Previewable @State var kind = PeriodKind.month
    @Previewable @State var anchor = Date.now
    IncomeView(kind: $kind, anchor: $anchor)
        .environment(\.incomeService, MockIncomeService(delay: 0, shouldFail: true))
}
