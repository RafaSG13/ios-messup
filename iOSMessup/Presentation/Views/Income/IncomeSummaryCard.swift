//
//  IncomeSummaryCard.swift
//  iOSMessup
//

import SwiftUI
import MUDesignSystem

// MARK: - IncomeSummaryCard

/// Received in the period, the change versus the previous one at the same day and the top sources.
/// More income is "positive", so the change carries no color.
struct IncomeSummaryCard: View {
    @Environment(\.currencyCode) private var currencyCode
    let summary: PeriodSummary

    var body: some View {
        MUCard("Received") {
            VStack(alignment: .leading, spacing: MUSpacer.size03) {
                MUHeroAmount(summary.income.formattedMoney(code: currencyCode), value: summary.income)
                if let change = summary.incomeChangeVersusPrevious {
                    HStack(alignment: .firstTextBaseline, spacing: MUSpacer.size02) {
                        Image(systemName: change < 0 ? "arrow.down.right" : "arrow.up.right")
                        summary.period.kind.changeText(change)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .combine)
                }
                if !summary.incomeSourceTotals.isEmpty {
                    Divider()
                    ForEach(summary.incomeSourceTotals.prefix(3)) { total in
                        IncomeSourceRow(total: total)
                    }
                }
            }
        }
    }
}

// MARK: - IncomeSourceRow

private struct IncomeSourceRow: View {
    @Environment(\.currencyCode) private var currencyCode
    let total: IncomeSourceTotal

    var body: some View {
        HStack(spacing: MUSpacer.size03) {
            MUIconTile(systemImage: total.source.icon, tint: total.source.color, size: 28)
            Text(total.source.title)
                .font(.subheadline)
            Spacer(minLength: MUSpacer.size02)
            Text(total.amount.formattedMoney(code: currencyCode))
                .font(MUTypography.bodyAmount)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Preview

#Preview("Regular") {
    IncomeSummaryCard(summary: PeriodSummary(period: Period(kind: .month, containing: .now),
                                             expenses: [],
                                             incomes: Income.mockArray,
                                             debts: []))
        .padding()
        .background(Color(.systemGroupedBackground))
}

#Preview("Accessibility size") {
    IncomeSummaryCard(summary: PeriodSummary(period: Period(kind: .month, containing: .now),
                                             expenses: [],
                                             incomes: Income.mockArray,
                                             debts: []))
        .padding()
        .background(Color(.systemGroupedBackground))
        .environment(\.dynamicTypeSize, .accessibility3)
}
