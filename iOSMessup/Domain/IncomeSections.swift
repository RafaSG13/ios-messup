//
//  IncomeSections.swift
//  iOSMessup
//

import Foundation

// MARK: - IncomeSourceTotal

struct IncomeSourceTotal: Identifiable, Equatable {
    let source: IncomeSource
    let amount: Double

    var id: IncomeSource { source }
}

extension Sequence where Element == Income {
    /// Total per source, biggest first (ties keep a stable order by source name).
    func totalsBySource() -> [IncomeSourceTotal] {
        Dictionary(grouping: self, by: \.source)
            .map { IncomeSourceTotal(source: $0.key, amount: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { ($0.amount, $1.source.rawValue) > ($1.amount, $0.source.rawValue) }
    }
}

// MARK: - IncomeSection

/// A block of the income list with its total. Income is a handful of events, so lists group per period (one
/// section) or per month (year view) instead of per day.
struct IncomeSection: Identifiable {
    /// Start of the month for month sections; the newest item's date for a single section.
    let start: Date
    /// Newest first.
    let items: [Income]

    var id: Date { start }
    var total: Double { items.reduce(0) { $0 + $1.amount } }
}

extension Sequence where Element == Income {
    /// One section holding everything, newest first (empty input gives no section).
    func singleSection() -> [IncomeSection] {
        let newestFirst = sorted { $0.date > $1.date }
        guard let first = newestFirst.first else { return [] }
        return [IncomeSection(start: first.date, items: newestFirst)]
    }

    /// One section per calendar month, newest month first, items newest first.
    func groupedByMonth(using calendar: Calendar = .current) -> [IncomeSection] {
        let groups = Dictionary(grouping: self) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
        return groups
            .map { IncomeSection(start: $0.key, items: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.start > $1.start }
    }
}

// MARK: - Period

extension Period {
    /// Where a new entry created while viewing this period should be dated: now when the period is in progress,
    /// otherwise its last instant, so the entry shows up in the list being viewed.
    func entryDate(now: Date = .now) -> Date {
        contains(now) ? now : end.addingTimeInterval(-1)
    }
}
