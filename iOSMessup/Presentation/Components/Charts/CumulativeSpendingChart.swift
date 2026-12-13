//
//  CumulativeSpendingChart.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 17/11/26.
//

import Accessibility
import Charts
import SwiftUI
import MUDesignSystem

// MARK: - CumulativeSpendingChart

/// Cumulative spending of a period against the previous one. Dragging shows the day with both amounts; a dashed
/// rule marks the monthly limit when `monthlyLimit` is given. Meant to live inside a card.
struct CumulativeSpendingChart: View {
    let summary: PeriodSummary
    /// Only passed for months with a budget.
    var monthlyLimit: Double?

    var body: some View {
        if summary.spent == 0 {
            Text("No expenses in this period.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: MUSpacer.size03) {
                ChartLegend(kind: summary.period.kind)
                CumulativeSpendingPlot(summary: summary, monthlyLimit: monthlyLimit)
            }
        }
    }
}

// MARK: - ChartLegend

/// Names the two lines: the solid accent one is the period in progress, the dashed one the previous period.
private struct ChartLegend: View {
    let kind: PeriodKind

    var body: some View {
        HStack(spacing: MUSpacer.size04) {
            HStack(spacing: MUSpacer.size02) {
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: 18, height: 3)
                kind.currentName
            }
            HStack(spacing: MUSpacer.size02) {
                Line()
                    .stroke(Color.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .frame(width: 18, height: 3)
                kind.previousName
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    private nonisolated struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }
}

// MARK: - CumulativeSpendingPlot

/// Owns the drag selection and the precomputed axis, so dragging only re-evaluates the chart.
private struct CumulativeSpendingPlot: View {
    @Environment(\.currencyCode) private var currencyCode
    @State private var selectedDay: Int?

    private let summary: PeriodSummary
    private let monthlyLimit: Double?
    private let axisDays: [Int]
    private let axisLabels: [Int: String]

    fileprivate static let minimumHeight: CGFloat = 200

    private enum ViewTraits {
        static let chartMinimumHeight = CumulativeSpendingPlot.minimumHeight
        static let previousDash: [CGFloat] = [4, 3]
        static let limitDash: [CGFloat] = [6, 4]
    }

    init(summary: PeriodSummary, monthlyLimit: Double?) {
        self.summary = summary
        self.monthlyLimit = monthlyLimit

        let period = summary.period
        let dayCount = period.dayCount
        let days: [Int]
        // Few labels: every weekday for a week, every 7th day for a month, the first day of each quarter for a year.
        switch period.kind {
        case .week:
            days = Array(1...max(dayCount, 1))
        case .month:
            days = Array(stride(from: 1, through: dayCount, by: 7))
        case .year:
            days = (0..<4).compactMap {
                period.calendar.date(byAdding: .month, value: $0 * 3, to: period.start).flatMap(period.dayIndex(of:))
            }
        }
        axisDays = days
        axisLabels = Dictionary(uniqueKeysWithValues: days.map { day in
            let date = Self.date(forDay: day, in: period)
            let label = switch period.kind {
            case .week: date.formatted(.dateTime.weekday(.abbreviated))
            case .month: date.formatted(.dateTime.day())
            case .year: date.formatted(.dateTime.month(.abbreviated))
            }
            return (day, label)
        })
    }

    var body: some View {
        Chart {
            ForEach(summary.previousCumulativeSpend) { point in
                LineMark(x: .value("Day", point.day),
                         y: .value("Previous period", point.amount),
                         series: .value("Series", "Previous"))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: ViewTraits.previousDash))
            }
            ForEach(summary.cumulativeSpend) { point in
                AreaMark(x: .value("Day", point.day),
                         y: .value("Spent", point.amount),
                         series: .value("Series", "Area"))
                    .foregroundStyle(LinearGradient(colors: [Color.accentColor.opacity(0.3), Color.accentColor.opacity(0)],
                                                    startPoint: .top,
                                                    endPoint: .bottom))
                LineMark(x: .value("Day", point.day),
                         y: .value("Spent", point.amount),
                         series: .value("Series", "Current"))
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            if let monthlyLimit {
                // Orange/red only once the limit is at risk; a calm secondary line while it is not.
                let limitStyle = limitStyle(for: monthlyLimit)
                RuleMark(y: .value("Monthly limit", monthlyLimit))
                    .foregroundStyle(limitStyle)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: ViewTraits.limitDash))
                    .annotation(position: .top, alignment: .trailing, spacing: 2) {
                        Text("Limit \(monthlyLimit.formattedCompactMoney(code: currencyCode))")
                            .font(.caption2)
                            .foregroundStyle(limitStyle)
                    }
            }
            if let day = selection {
                RuleMark(x: .value("Day", day))
                    .foregroundStyle(Color.secondary.opacity(0.5))
                    .annotation(position: .top,
                                spacing: 0,
                                overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ChartDayCallout(date: date(forDay: day),
                                        current: amount(in: summary.cumulativeSpend, day: day),
                                        previous: amount(in: summary.previousCumulativeSpend, day: day))
                    }
            }
        }
        .chartLegend(.hidden)
        .chartXScale(domain: 1...max(summary.period.dayCount, 2))
        .chartPlotStyle { $0.clipped() }
        .chartXSelection(value: $selectedDay)
        .chartXAxis {
            AxisMarks(values: axisDays) { value in
                AxisGridLine()
                AxisValueLabel(anchor: .top) {
                    if let day = value.as(Int.self), let label = axisLabels[day] {
                        Text(label)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel(anchor: .trailing) {
                    if let amount = value.as(Double.self) {
                        Text(amount.formattedCompactMoney(code: currencyCode))
                    }
                }
            }
        }
        .frame(minHeight: ViewTraits.chartMinimumHeight)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityChartDescriptor(CumulativeChartDescriptor(summary: summary,
                                                                 summaryText: accessibilitySummary,
                                                                 currencyCode: currencyCode))
    }

    private func limitStyle(for limit: Double) -> AnyShapeStyle {
        let state = BudgetProgress(spent: summary.spent, limit: limit).state
        return state == .ok ? AnyShapeStyle(.secondary) : AnyShapeStyle(state.tint)
    }

    /// The selected day clamped to the period.
    private var selection: Int? {
        selectedDay.map { min(max($0, 1), summary.period.dayCount) }
    }

    private func amount(in points: [CumulativePoint], day: Int) -> Double? {
        points.first { $0.day == day }?.amount
    }

    private func date(forDay day: Int) -> Date {
        Self.date(forDay: day, in: summary.period)
    }

    private static func date(forDay day: Int, in period: Period) -> Date {
        let calendar = period.calendar
        return calendar.date(byAdding: .day, value: day - 1, to: calendar.startOfDay(for: period.start))
            ?? period.start
    }

    private var accessibilitySummary: String {
        var parts = [String(localized: "Spent \(summary.spent.formattedMoney(code: currencyCode))")]
        if summary.previousSpent > 0 {
            parts.append(String(localized: "Previous period \(summary.previousSpent.formattedMoney(code: currencyCode))"))
        }
        if let monthlyLimit {
            parts.append(String(localized: "Monthly limit \(monthlyLimit.formattedMoney(code: currencyCode))"))
        }
        return parts.formatted(.list(type: .and, width: .narrow))
    }
}

// MARK: - CumulativeChartDescriptor

/// Audio Graphs support: the running total of this period, one point per day.
private struct CumulativeChartDescriptor: AXChartDescriptorRepresentable {
    let summary: PeriodSummary
    let summaryText: String
    let currencyCode: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let days = summary.cumulativeSpend
        let maximum = max(days.map(\.amount).max() ?? 0, 1)
        let xAxis = AXNumericDataAxisDescriptor(title: String(localized: "Day"),
                                                range: 1...Double(max(summary.period.dayCount, 2)),
                                                gridlinePositions: []) { "\(Int($0))" }
        let yAxis = AXNumericDataAxisDescriptor(title: String(localized: "Spent"),
                                                range: 0...maximum,
                                                gridlinePositions: []) { $0.formattedMoney(code: currencyCode) }
        let series = AXDataSeriesDescriptor(name: String(localized: "Cumulative spending"),
                                            isContinuous: true,
                                            dataPoints: days.map { AXDataPoint(x: Double($0.day), y: $0.amount) })
        return AXChartDescriptor(title: String(localized: "Cumulative spending"),
                                 summary: summaryText,
                                 xAxis: xAxis,
                                 yAxis: yAxis,
                                 additionalAxes: [],
                                 series: [series])
    }
}

// MARK: - ChartDayCallout

private struct ChartDayCallout: View {
    @Environment(\.currencyCode) private var currencyCode
    let date: Date
    let current: Double?
    let previous: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: MUSpacer.size01) {
            Text(date, format: .dateTime.day().month(.abbreviated))
                .font(.caption.bold())
            if let current {
                Text("Spent \(current.formattedMoney(code: currencyCode))")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
            }
            if let previous {
                Text("Previous \(previous.formattedMoney(code: currencyCode))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(MUSpacer.size03)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: MURadius.small))
    }
}

// MARK: - Previews

private extension CumulativeSpendingChart {
    static func previewSummary(kind: PeriodKind) -> PeriodSummary {
        PeriodSummary(period: Period(kind: kind, containing: .now),
                      expenses: Expense.mockArray,
                      incomes: [],
                      debts: [])
    }
}

#Preview("Month with limit") {
    MUCard("Spending") {
        CumulativeSpendingChart(summary: CumulativeSpendingChart.previewSummary(kind: .month), monthlyLimit: 2000)
    }
    .padding()
}

#Preview("Year") {
    MUCard("Spending") {
        CumulativeSpendingChart(summary: CumulativeSpendingChart.previewSummary(kind: .year))
    }
    .padding()
}

#Preview("Empty") {
    MUCard("Spending") {
        CumulativeSpendingChart(summary: PeriodSummary(period: Period(kind: .month, containing: .now),
                                                       expenses: [],
                                                       incomes: [],
                                                       debts: []))
    }
    .padding()
}
