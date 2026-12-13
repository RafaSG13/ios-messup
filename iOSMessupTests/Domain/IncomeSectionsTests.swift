//
//  IncomeSectionsTests.swift
//  iOSMessupTests
//

import Foundation
import Testing
@testable import iOSMessup

struct IncomeSectionsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func income(_ amount: Double, _ date: Date, _ source: IncomeSource = .salary) -> Income {
        Income(concept: "i", amount: amount, date: date, source: source)
    }

    @Test func groupsByMonthNewestFirstWithTotals() {
        let sections = [income(10, date(2026, 1, 5)),
                        income(20, date(2026, 3, 1)),
                        income(30, date(2026, 3, 20)),
                        income(40, date(2026, 1, 31))].groupedByMonth(using: calendar)

        #expect(sections.count == 2)
        #expect(sections[0].total == 50)
        #expect(sections[0].items.map(\.amount) == [30, 20])
        #expect(sections[1].items.map(\.amount) == [40, 10])
    }

    @Test func singleSectionIsEmptyWithoutIncome() {
        #expect([Income]().singleSection().isEmpty)
    }

    @Test func totalsBySourceBiggestFirst() {
        let totals = [income(10, .now, .gifts), income(100, .now, .salary), income(5, .now, .gifts)].totalsBySource()
        #expect(totals.map(\.source) == [.salary, .gifts])
        #expect(totals.map(\.amount) == [100, 15])
    }

    @Test func entryDateIsNowInsideThePeriodAndItsLastInstantOtherwise() {
        let november = Period(kind: .month, containing: date(2026, 11, 10), calendar: calendar)
        let now = date(2026, 12, 13)
        #expect(november.entryDate(now: date(2026, 11, 20)) == date(2026, 11, 20))
        let past = november.entryDate(now: now)
        #expect(november.contains(past))
        #expect(past > date(2026, 11, 30))
    }

    @Test func incomeChangeComparesWithPreviousPeriodAtTheSameDay() {
        let november = Period(kind: .month, containing: date(2026, 11, 10), calendar: calendar)
        let summary = PeriodSummary(period: november,
                                    expenses: [],
                                    incomes: [income(100, date(2026, 10, 5)),
                                              income(900, date(2026, 10, 25)),
                                              income(150, date(2026, 11, 3))],
                                    debts: [],
                                    now: date(2026, 11, 10))
        #expect(summary.previousIncomeToDate == 100)
        #expect(summary.incomeChangeVersusPrevious == 0.5)
    }
}
