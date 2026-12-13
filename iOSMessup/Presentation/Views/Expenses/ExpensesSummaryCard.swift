//
//  ExpensesSummaryCard.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 17/11/26.
//

import SwiftUI
import MUDesignSystem

// MARK: - ExpensesSummaryCard

/// Spent in the period, the change versus the previous one at the same point, the spend bars (they open the
/// calendar) and the budget row. Tapping the budget row presents the budget form.
struct ExpensesSummaryCard: View {
    @Environment(\.currencyCode) private var currencyCode
    @ScaledMetric private var barsHeight: CGFloat = 72

    let summary: PeriodSummary
    /// Months and weeks show the budget row; years show a note that budgets are monthly.
    let budget: BudgetDisplay
    @Binding var isPresentingBudget: Bool

    /// What the budget part of the card shows.
    enum BudgetDisplay {
        /// The monthly budget against the month's spending (`title` names the month for weeks).
        case monthly(BudgetProgress?, title: Text)
        /// Periods longer than a month: a caption instead of a row.
        case notApplicable
    }

    var body: some View {
        MUCard("Spent") {
            VStack(alignment: .leading, spacing: MUSpacer.size03) {
                MUHeroAmount(summary.spent.formattedMoney(code: currencyCode), value: summary.spent)

                if let change = summary.changeVersusPrevious {
                    HStack(alignment: .firstTextBaseline, spacing: MUSpacer.size02) {
                        Image(systemName: change < 0 ? "arrow.down.right" : "arrow.up.right")
                            .accessibilityHidden(true)
                        summary.period.kind.changeText(change)
                    }
                    .font(.subheadline)
                    .foregroundStyle(change < 0
                                     ? AnyShapeStyle(.secondary)
                                     : AnyShapeStyle(Color.designSystem.warning))
                    .accessibilityElement(children: .combine)
                }
                if summary.spent > 0 {
                    NavigationLink(value: Route.expenseCalendar(anchor: summary.period.start)) {
                        SpendBarsChart(bars: summary.spendBars,
                                       currentBar: summary.currentBar,
                                       barName: summary.period.barName(for:),
                                       currencyCode: currencyCode)
                            .frame(height: barsHeight)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityHint("Opens the calendar")
                }
                switch budget {
                case .monthly(let progress, let title):
                    BudgetRowView(progress: progress, title: title, isPresentingBudget: $isPresentingBudget)
                case .notApplicable:
                    Text("Budgets are monthly. Switch to Month to see yours.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - BudgetRowView

private struct BudgetRowView: View {
    @Environment(\.currencyCode) private var currencyCode
    let progress: BudgetProgress?
    let title: Text
    @Binding var isPresentingBudget: Bool

    var body: some View {
        if let progress {
            let amount = abs(progress.remaining).formattedMoney(code: currencyCode)

            Button {
                isPresentingBudget = true
            } label: {
                VStack(alignment: .leading, spacing: MUSpacer.size03) {
                    HStack(alignment: .firstTextBaseline) {
                        title
                            .font(.subheadline.bold())
                        Spacer(minLength: MUSpacer.size03)
                        Group {
                            if progress.remaining >= 0 {
                                Text("\(amount) left")
                            } else {
                                Text("\(amount) over")
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(progress.state.tint)
                    }
                    ProgressBar(progress: progress.fraction, tint: progress.state.tint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Edit budget")
        } else {
            Button("Set a budget", systemImage: "target") {
                isPresentingBudget = true
            }
            .buttonStyle(.bordered)
        }
    }
}

// MARK: - PeriodKind

extension PeriodKind {
    /// "12% less than this time last month" for `-0.12`: the comparison stops at the same point of the previous
    /// period, so it never reads as a comparison with a whole month.
    func changeText(_ change: Double) -> Text {
        let percent = abs(change).formatted(.percent.precision(.fractionLength(0)))
        switch (self, change < 0) {
        case (.week, true): return Text("\(percent) less than this time last week")
        case (.week, false): return Text("\(percent) more than this time last week")
        case (.month, true): return Text("\(percent) less than this time last month")
        case (.month, false): return Text("\(percent) more than this time last month")
        case (.year, true): return Text("\(percent) less than this time last year")
        case (.year, false): return Text("\(percent) more than this time last year")
        }
    }

    var currentName: Text {
        switch self {
        case .week: Text("This week")
        case .month: Text("This month")
        case .year: Text("This year")
        }
    }

    var previousName: Text {
        switch self {
        case .week: Text("Last week")
        case .month: Text("Last month")
        case .year: Text("Last year")
        }
    }
}

// MARK: - Period

extension Period {
    /// "November 2026", "2026" or "9 Nov – 15 Nov", as the period picker shows it.
    var label: String {
        switch kind {
        case .month:
            return start.formatted(.dateTime.month(.wide).year())
        case .year:
            return start.formatted(.dateTime.year())
        case .week:
            let lastDay = calendar.date(byAdding: .day, value: -1, to: end) ?? end
            let style = Date.FormatStyle.dateTime.day().month(.abbreviated)
            return "\(start.formatted(style)) – \(lastDay.formatted(style))"
        }
    }

    /// Spoken name of a `SpendBar.index`: the date for weeks and months, the month for years.
    func barName(for index: Int) -> String {
        switch kind {
        case .year:
            let date = calendar.date(byAdding: .month, value: index - 1, to: start) ?? start
            return date.formatted(.dateTime.month(.wide))
        case .week, .month:
            let date = calendar.date(byAdding: .day, value: index - 1, to: calendar.startOfDay(for: start)) ?? start
            return date.formatted(.dateTime.day().month(.abbreviated))
        }
    }
}

// MARK: - Previews

private extension ExpensesSummaryCard {
    static var previewSummary: PeriodSummary {
        PeriodSummary(period: Period(kind: .month, containing: .now),
                      expenses: Expense.mockArray,
                      incomes: [],
                      debts: [])
    }
}

#Preview("Budget warning") {
    NavigationStack {
        ExpensesSummaryCard(summary: ExpensesSummaryCard.previewSummary,
                            budget: .monthly(BudgetProgress(spent: 1700, limit: 2000), title: Text("Budget")),
                            isPresentingBudget: .constant(false))
            .padding()
    }
}

#Preview("No budget") {
    ExpensesSummaryCard(summary: ExpensesSummaryCard.previewSummary,
                        budget: .monthly(nil, title: Text("Budget")),
                        isPresentingBudget: .constant(false))
        .padding()
}

#Preview("Over, accessibility size") {
    ScrollView {
        ExpensesSummaryCard(summary: ExpensesSummaryCard.previewSummary,
                            budget: .monthly(BudgetProgress(spent: 2300, limit: 2000), title: Text("Budget")),
                            isPresentingBudget: .constant(false))
            .padding()
    }
    .dynamicTypeSize(.accessibility3)
}
