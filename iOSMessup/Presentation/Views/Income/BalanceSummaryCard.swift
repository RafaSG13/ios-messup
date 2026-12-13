//
//  BalanceSummaryCard.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 17/11/26.
//

import SwiftUI
import MUDesignSystem

// MARK: - BalanceSummaryCard

/// Balance of a period (income − expenses + net debts) with its three components, all with their exact amounts so
/// the sum can be checked.
struct BalanceSummaryCard: View {
    @Environment(\.currencyCode) private var currencyCode
    let summary: PeriodSummary
    /// Whether the period is the one in progress (framing "so far" versus a closed period).
    var isCurrent = true

    var body: some View {
        MUCard("Balance") {
            VStack(alignment: .leading, spacing: MUSpacer.size04) {
                BalanceHeaderView(balance: summary.balance,
                                  period: summary.period,
                                  isCurrent: isCurrent,
                                  hasIncome: summary.income > 0)
                Divider()
                MUAdaptiveStack(alignment: .top) {
                    MUMetricLabel("Income",
                                  systemImage: "arrow.down.circle.fill",
                                  value: signed(summary.income))
                    MUMetricLabel("Expenses",
                                  systemImage: "creditcard.fill",
                                  value: signed(-summary.spent))
                    MUMetricLabel("Lent & borrowed (net)",
                                  systemImage: "arrow.left.arrow.right",
                                  value: summary.debtFlow == 0 ? "—" : signed(summary.debtFlow))
                }
                Text("Income − expenses ± money lent or borrowed")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityHint(Text("Balance is income minus expenses plus net money from debts."))
        }
    }

    /// Always signed, except zero.
    private func signed(_ amount: Double) -> String {
        amount.formatted(.currency(code: currencyCode).sign(strategy: .always(showZero: false)))
    }
}

// MARK: - BalanceHeaderView

private struct BalanceHeaderView: View {
    @Environment(\.currencyCode) private var currencyCode
    let balance: Double
    let period: Period
    let isCurrent: Bool
    let hasIncome: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: MUSpacer.size01) {
            MUHeroAmount(balance.formattedMoney(code: currencyCode),
                         value: balance,
                         tint: balance < 0 ? Color.designSystem.critical : .primary)
            caption
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if isCurrent && !hasIncome {
                Text("No income logged yet this period")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var caption: Text {
        let label = periodLabel
        switch (isCurrent, balance < 0) {
        case (true, false): return Text("left so far")
        case (true, true): return Text("more out than in so far")
        case (false, false): return Text("saved in \(label)")
        case (false, true): return Text("short in \(label)")
        }
    }

    private var periodLabel: String {
        switch period.kind {
        case .week: period.start.formatted(.dateTime.day().month(.abbreviated).year())
        case .month: period.start.formatted(.dateTime.month(.wide).year())
        case .year: period.start.formatted(.dateTime.year())
        }
    }
}

// MARK: - Preview

#Preview("Positive") {
    let period = Period(kind: .month, containing: .now)
    BalanceSummaryCard(summary: PeriodSummary(period: period,
                                              expenses: Expense.mockArray,
                                              incomes: Income.mockArray,
                                              debts: []))
        .padding()
        .background(Color(.systemGroupedBackground))
}

#Preview("Past period") {
    let period = Period(kind: .month, containing: .now).previous()
    BalanceSummaryCard(summary: PeriodSummary(period: period,
                                              expenses: Expense.mockArray,
                                              incomes: Income.mockArray,
                                              debts: []),
                       isCurrent: false)
        .padding()
        .background(Color(.systemGroupedBackground))
}

#Preview("Over, accessibility size") {
    let period = Period(kind: .month, containing: .now)
    BalanceSummaryCard(summary: PeriodSummary(period: period,
                                              expenses: Expense.mockArray,
                                              incomes: [],
                                              debts: []))
        .padding()
        .background(Color(.systemGroupedBackground))
        .environment(\.dynamicTypeSize, .accessibility3)
}
