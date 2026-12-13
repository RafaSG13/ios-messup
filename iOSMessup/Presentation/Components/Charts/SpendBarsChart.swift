//
//  SpendBarsChart.swift
//  iOSMessup
//

import Accessibility
import Charts
import SwiftUI

// MARK: - SpendBarsChart

/// Compact bars of what was spent per day (or per month for a year), without axes. The bar of the day in progress
/// is solid and the rest are softer, so the shape of the period reads at a glance. Meant to live inside a card.
struct SpendBarsChart: View {
    let bars: [SpendBar]
    let currentBar: Int?
    /// Names a bar for VoiceOver and Audio Graphs ("Nov 12"); receives `SpendBar.index`.
    var barName: (Int) -> String = { String($0) }
    var currencyCode = "USD"

    private enum ViewTraits {
        static let barWidthRatio = 0.7
        static let softOpacity = 0.45
        static let barRadius: CGFloat = 2
    }

    var body: some View {
        Chart(bars) { bar in
            BarMark(x: .value("Day", String(bar.index)),
                    y: .value("Spent", bar.amount),
                    width: .ratio(ViewTraits.barWidthRatio))
                .foregroundStyle(Color.accentColor.opacity(bar.index == currentBar ? 1 : ViewTraits.softOpacity))
                .cornerRadius(ViewTraits.barRadius)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityChartDescriptor(SpendBarsDescriptor(bars: bars, barName: barName, currencyCode: currencyCode))
    }
}

// MARK: - SpendBarsDescriptor

/// "Spending per day, highest Nov 12 $210", plus every bar for Audio Graphs.
private struct SpendBarsDescriptor: AXChartDescriptorRepresentable {
    let bars: [SpendBar]
    let barName: (Int) -> String
    let currencyCode: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let maximum = max(bars.map(\.amount).max() ?? 0, 1)
        let highest = bars.max { $0.amount < $1.amount }
        let summary = highest.map { String(localized: "Highest \(barName($0.index)), \($0.amount.formattedMoney(code: currencyCode))") }
            ?? ""
        let xAxis = AXCategoricalDataAxisDescriptor(title: String(localized: "Day"),
                                                    categoryOrder: bars.map { barName($0.index) })
        let yAxis = AXNumericDataAxisDescriptor(title: String(localized: "Spent"),
                                                range: 0...maximum,
                                                gridlinePositions: []) { $0.formattedMoney(code: currencyCode) }
        let series = AXDataSeriesDescriptor(name: String(localized: "Spending"),
                                            isContinuous: false,
                                            dataPoints: bars.map { AXDataPoint(x: barName($0.index), y: $0.amount) })
        return AXChartDescriptor(title: String(localized: "Spending"),
                                 summary: summary,
                                 xAxis: xAxis,
                                 yAxis: yAxis,
                                 additionalAxes: [],
                                 series: [series])
    }
}

// MARK: - Previews

#Preview("Month") {
    SpendBarsChart(bars: (1...30).map { SpendBar(index: $0, amount: Double(($0 * 37) % 90)) }, currentBar: 22)
        .frame(height: 72)
        .padding()
}

#Preview("Year") {
    SpendBarsChart(bars: (1...12).map { SpendBar(index: $0, amount: Double(($0 * 53) % 400)) }, currentBar: 11)
        .frame(height: 72)
        .padding()
}
