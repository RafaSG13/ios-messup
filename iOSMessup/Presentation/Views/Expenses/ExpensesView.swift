//
//  ExpensesView.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 21/1/25.
//

import SwiftUI
import MUDesignSystem

// MARK: - ExpensesView

/// Owns the screen state (sheets, selection) and the toolbar. Every data read lives in `ExpensesDashboard`,
/// so presenting a sheet does not recompute the summary.
struct ExpensesView: View {
    @Environment(\.expenseService) private var expenseService
    @Binding private var kind: PeriodKind
    @Binding private var anchor: Date
    @State private var shouldPresentAddExpense = false
    @State private var addEntry = ExpenseFormView.Entry.manual
    @State private var isPresentingBudget = false
    @State private var selectedItem: Expense?

    init(kind: Binding<PeriodKind>, anchor: Binding<Date>) {
        _kind = kind
        _anchor = anchor
    }

    var body: some View {
        NavigationStack {
            ExpensesDashboard(kind: $kind,
                              anchor: $anchor,
                              isPresentingAddExpense: $shouldPresentAddExpense,
                              isPresentingBudget: $isPresentingBudget,
                              selectedItem: $selectedItem)
                .navigationTitle("Expenses")
                .navigationBarTitleDisplayMode(.large)
                .navigationDestination(for: Route.self) { RouteDestinationView(route: $0) }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        NavigationLink(value: Route.expenseCalendar(anchor: anchor)) {
                            Label("Calendar", systemImage: "calendar")
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        AddExpenseMenu(entry: $addEntry, isPresenting: $shouldPresentAddExpense)
                    }
                }
                .addExpenseSheet(isPresented: $shouldPresentAddExpense,
                                 entry: addEntry,
                                 onSubmit: expenseService.addExpense)
                .editExpenseSheet(item: $selectedItem,
                                  onSubmit: expenseService.updateExpense(with:))
                .sheet(isPresented: $isPresentingBudget) {
                    BudgetFormView()
                }
        }
    }
}

// MARK: - AddExpenseMenu

/// "+" opens the full form; its menu jumps straight into a quick-add capture path when Apple Intelligence can
/// read it. Without Apple Intelligence it is a plain button.
private struct AddExpenseMenu: View {
    @Environment(\.intelligenceService) private var intelligenceService
    @Binding var entry: ExpenseFormView.Entry
    @Binding var isPresenting: Bool

    var body: some View {
        if intelligenceService.availability == .available {
            Menu {
                if intelligenceService.canReadImages {
                    if DocumentScannerView.isSupported {
                        Button("Scan receipt", systemImage: "doc.viewfinder") { present(.scan) }
                    }
                    Button("From photo", systemImage: "photo") { present(.photo) }
                }
                Button("Describe it", systemImage: "text.bubble") { present(.describe) }
            } label: {
                Label("Add expense", systemImage: "plus")
            } primaryAction: {
                present(.manual)
            }
            .buttonStyle(.glassProminent)
        } else {
            Button("Add expense", systemImage: "plus") { present(.manual) }
                .buttonStyle(.glassProminent)
        }
    }

    private func present(_ newEntry: ExpenseFormView.Entry) {
        entry = newEntry
        isPresenting = true
    }
}

// MARK: - ExpensesDashboard

private struct ExpensesDashboard: View {
    @Environment(\.expenseService) private var expenseService
    @Environment(\.loadStatus) private var loadStatus
    @Environment(\.retryLoad) private var retryLoad
    @Binding var kind: PeriodKind
    @Binding var anchor: Date
    @Binding var isPresentingAddExpense: Bool
    @Binding var isPresentingBudget: Bool
    @Binding var selectedItem: Expense?

    var body: some View {
        List {
            if case .error = loadStatus {
                // A failed load must not look like an empty store: it would invite duplicate entries.
                ContentUnavailableView {
                    Label("Couldn't load your expenses", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Your data is safe. Try again in a moment.")
                } actions: {
                    Button("Try Again", action: retryLoad)
                        .buttonStyle(.borderedProminent)
                }
                .clearListRow()
            } else if expenseService.expenses.isEmpty {
                MUEmptyState("No expenses",
                             systemImage: "creditcard",
                             description: "Add your first expense to see your spending here.",
                             actionTitle: "Add expense") {
                    isPresentingAddExpense = true
                }
                .clearListRow()
            } else {
                Section {
                    PeriodPicker(kind: $kind, anchor: $anchor)
                }
                ExpensesContent(kind: kind,
                                anchor: anchor,
                                isPresentingAddExpense: $isPresentingAddExpense,
                                isPresentingBudget: $isPresentingBudget,
                                selectedItem: $selectedItem)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(MUSpacer.size04)
    }
}

// MARK: - ExpensesContent

/// The sections under the period picker. A period without spending collapses into one empty state.
private struct ExpensesContent: View {
    @Environment(\.expenseService) private var expenseService
    @Environment(\.incomeService) private var incomeService
    @Environment(\.debtsService) private var debtsService
    @Environment(\.budgetService) private var budgetService
    let kind: PeriodKind
    let anchor: Date
    @Binding var isPresentingAddExpense: Bool
    @Binding var isPresentingBudget: Bool
    @Binding var selectedItem: Expense?

    var body: some View {
        let period = Period(kind: kind, containing: anchor)
        let summary = PeriodSummary(period: period,
                                    expenses: expenseService.expenses,
                                    incomes: incomeService.incomes,
                                    debts: debtsService.entries)
        // The budget is monthly: months compare with it directly, weeks with the month they fall in.
        let monthlyLimit = kind == .month ? budgetService.budget?.monthlyLimit : nil
        let budget = budgetDisplay(summary: summary)

        if summary.spent == 0 {
            if budgetService.budget != nil {
                Section {
                    ExpensesSummaryCard(summary: summary, budget: budget, isPresentingBudget: $isPresentingBudget)
                        .clearListRow(insets: EdgeInsets())
                }
            }
            Section {
                MUEmptyState("Nothing spent in \(period.label)",
                             systemImage: "creditcard",
                             description: "Expenses you add for this period show up here.",
                             actionTitle: "Add expense") {
                    isPresentingAddExpense = true
                }
                .clearListRow()
            }
        } else {
            let categoryLimits: [Category: BudgetProgress] = kind == .month
                ? Dictionary(uniqueKeysWithValues: summary.categoryTotals.compactMap { item in
                    budgetService.progress(for: item.category, spent: item.amount).map { (item.category, $0) }
                })
                : [:]

            ExpensesCardsSection(summary: summary,
                                 monthlyLimit: monthlyLimit,
                                 budget: budget,
                                 isPresentingBudget: $isPresentingBudget)
            InsightsSummarySection(summary: summary, monthlyLimit: monthlyLimit)
            ExpensesCategoriesSection(summary: summary, categoryLimits: categoryLimits)
            RecentExpensesSection(kind: kind, anchor: anchor, selectedItem: $selectedItem)
        }
    }

    private func budgetDisplay(summary: PeriodSummary) -> ExpensesSummaryCard.BudgetDisplay {
        switch kind {
        case .month:
            return .monthly(budgetService.progress(spent: summary.spent), title: Text("Budget"))
        case .week:
            let month = Period(kind: .month, containing: anchor)
            let spent = expenseService.expenses.reduce(0) { $0 + (month.contains($1.date) ? $1.amount : 0) }
            let name = month.start.formatted(.dateTime.month(.wide))
            return .monthly(budgetService.progress(spent: spent), title: Text("\(name) budget"))
        case .year:
            return .notApplicable
        }
    }
}

// MARK: - ExpensesCardsSection

/// Spent, Spending and Insights. Stacked sections on compact width and at accessibility text sizes, side by side
/// on regular width.
private struct ExpensesCardsSection: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let summary: PeriodSummary
    let monthlyLimit: Double?
    let budget: ExpensesSummaryCard.BudgetDisplay
    @Binding var isPresentingBudget: Bool

    var body: some View {
        let insights = Insight.make(from: summary, monthlyLimit: monthlyLimit)

        if horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize {
            Section {
                HStack(alignment: .top, spacing: MUSpacer.size04) {
                    ExpensesSummaryCard(summary: summary, budget: budget, isPresentingBudget: $isPresentingBudget)
                    SpendingCard(summary: summary, monthlyLimit: monthlyLimit)
                    if !insights.isEmpty {
                        ExpenseInsightsCard(insights: insights)
                    }
                }
                .clearListRow(insets: EdgeInsets())
            }
        } else {
            Section {
                ExpensesSummaryCard(summary: summary, budget: budget, isPresentingBudget: $isPresentingBudget)
                    .clearListRow(insets: EdgeInsets())
            }
            Section {
                SpendingCard(summary: summary, monthlyLimit: monthlyLimit)
                    .clearListRow(insets: EdgeInsets())
            }
            if !insights.isEmpty {
                Section {
                    ExpenseInsightsCard(insights: insights)
                        .clearListRow(insets: EdgeInsets())
                }
            }
        }
    }
}

// MARK: - SpendingCard

/// The cumulative chart, titled by what it compares against.
private struct SpendingCard: View {
    let summary: PeriodSummary
    let monthlyLimit: Double?

    var body: some View {
        let title: LocalizedStringKey = switch summary.period.kind {
        case .week: "Compared with last week"
        case .month: "Compared with last month"
        case .year: "Compared with last year"
        }

        MUCard(title) {
            CumulativeSpendingChart(summary: summary, monthlyLimit: monthlyLimit)
        }
    }
}

// MARK: - ExpensesCategoriesSection

private struct ExpensesCategoriesSection: View {
    let summary: PeriodSummary
    let categoryLimits: [Category: BudgetProgress]

    var body: some View {
        Section {
            MUCard("Categories") {
                CategoryBreakdownView(totals: summary.categoryTotals, limit: 5, limitProgress: categoryLimits)
            }
            .clearListRow(insets: EdgeInsets())
        }
    }
}

// MARK: - RecentExpensesSection

/// The newest expenses of the period, most recent first.
private struct RecentExpensesSection: View {
    @Environment(\.expenseService) private var expenseService
    let kind: PeriodKind
    let anchor: Date
    @Binding var selectedItem: Expense?

    var body: some View {
        let period = Period(kind: kind, containing: anchor)
        let recent = Array(expenseService.expenses.filter { period.contains($0.date) }.sorted().suffix(6).reversed())

        Section {
            ForEach(recent) { expense in
                ExpenseListRow(expense: expense, selectedItem: $selectedItem)
            }
        } header: {
            ListSectionHeaderView(sectionTitle: "Recent expenses",
                                  actionTitle: "View all",
                                  value: Route.expenseList(kind: kind, anchor: anchor))
            .textCase(nil)
        }
    }
}

// MARK: - Previews

#Preview("Mock data") {
    @Previewable @State var kind = PeriodKind.month
    @Previewable @State var anchor = Date.now
    ExpensesView(kind: $kind, anchor: $anchor)
}

#Preview("No budget") {
    @Previewable @State var kind = PeriodKind.month
    @Previewable @State var anchor = Date.now
    ExpensesView(kind: $kind, anchor: $anchor)
        .environment(\.budgetService, MockBudgetService(initialBudget: nil, delay: 0))
}

#Preview("Empty") {
    @Previewable @State var kind = PeriodKind.month
    @Previewable @State var anchor = Date.now
    ExpensesView(kind: $kind, anchor: $anchor)
        .environment(\.expenseService, MockExpensesService(initialExpenses: [], delay: 0))
}

#Preview("Load failed") {
    @Previewable @State var kind = PeriodKind.month
    @Previewable @State var anchor = Date.now
    ExpensesView(kind: $kind, anchor: $anchor)
        .environment(\.loadStatus, .error(CancellationError()))
}

#Preview("Week") {
    @Previewable @State var kind = PeriodKind.week
    @Previewable @State var anchor = Date.now
    ExpensesView(kind: $kind, anchor: $anchor)
}

#Preview("Failing service") {
    @Previewable @State var kind = PeriodKind.month
    @Previewable @State var anchor = Date.now
    ExpensesView(kind: $kind, anchor: $anchor)
        .environment(\.expenseService, MockExpensesService(delay: 0, shouldFail: true))
}
