//
//  ExpenseInsights.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 17/11/26.
//

import Foundation

// MARK: - Insight

/// One short observation about the spending of a period. The view turns each case into a sentence.
enum Insight: Hashable {
    /// The biggest category and its share of the period's spending (`0.4` = 40 %).
    case topCategory(Category, share: Double)
    /// Projected total by the end of the period and the monthly limit it is compared against, if any.
    case projection(Double, budgetLimit: Double?)
    /// Spent per elapsed day.
    case dailyAverage(Double)

    /// Most useful first: projection, top category, daily average. The change versus the previous period is not an
    /// insight: the Spent card already shows it. Whatever cannot be computed is omitted: nothing is reported for a
    /// period without spending and the projection needs a period in progress.
    /// `monthlyLimit` is only used to qualify the projection; pass `nil` unless the period is a month.
    static func make(from summary: PeriodSummary, monthlyLimit: Double?) -> [Insight] {
        guard summary.spent > 0 else { return [] }

        var insights: [Insight] = []
        if let projected = summary.projectedSpent {
            let limit = monthlyLimit.flatMap { $0 > 0 ? $0 : nil }
            insights.append(.projection(projected, budgetLimit: limit))
        }
        if let top = summary.categoryTotals.first {
            insights.append(.topCategory(top.category, share: top.amount / summary.spent))
        }
        if summary.elapsedDays > 0 {
            insights.append(.dailyAverage(summary.dailyAverage))
        }
        return insights
    }
}
