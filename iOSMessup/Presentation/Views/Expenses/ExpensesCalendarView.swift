//
//  ExpensesCalendarView.swift
//  iOSMessup
//

import SwiftUI
import MUDesignSystem

// MARK: - ExpensesCalendarView

/// A month as a grid where every day is tinted by how much was spent (the more, the stronger), with the expenses of
/// the selected day listed below. Pushed from the overview; it keeps its own month, so going back and forth here
/// does not move the overview's period.
struct ExpensesCalendarView: View {
    @Environment(\.expenseService) private var expenseService
    @State private var anchor: Date
    @State private var selectedDay: Date?
    @State private var selectedItem: Expense?

    init(anchor: Date) {
        _anchor = State(initialValue: anchor)
    }

    var body: some View {
        CalendarContent(anchor: $anchor, selectedDay: $selectedDay, selectedItem: $selectedItem)
            .navigationTitle("Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .editExpenseSheet(item: $selectedItem,
                              onSubmit: expenseService.updateExpense(with:))
    }
}

// MARK: - CalendarContent

/// Reads the expenses to pick the day shown, so editing the screen state does not touch the service.
private struct CalendarContent: View {
    @Environment(\.expenseService) private var expenseService
    @Binding var anchor: Date
    @Binding var selectedDay: Date?
    @Binding var selectedItem: Expense?

    var body: some View {
        let month = CalendarMonth(containing: anchor)
        let day = effectiveDay(in: month.period)

        List {
            Section {
                MUCard {
                    VStack(spacing: MUSpacer.size03) {
                        CalendarMonthHeader(anchor: $anchor, period: month.period)
                        CalendarMonthGrid(month: month, selectedDay: day) { selectedDay = $0 }
                    }
                }
                .clearListRow(insets: EdgeInsets())
            }
            if let day {
                CalendarDaySection(day: day, selectedItem: $selectedItem)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(MUSpacer.size04)
    }

    /// The tapped day when it belongs to the month shown; otherwise today for the current month, or the day with
    /// the highest spending, so the list below the grid is never empty for a month with expenses.
    private func effectiveDay(in period: Period) -> Date? {
        if let selectedDay, period.contains(selectedDay) { return selectedDay }
        if period.contains(.now) { return period.calendar.startOfDay(for: .now) }
        let totals = expenseService.expenses.filter { period.contains($0.date) }.totalsByDay(using: period.calendar)
        return totals.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }
}

// MARK: - CalendarMonthHeader

private struct CalendarMonthHeader: View {
    @Binding var anchor: Date
    let period: Period

    var body: some View {
        HStack {
            Button("Previous period", systemImage: "chevron.left") {
                anchor = period.previous().start
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
            Spacer()
            if period.contains(.now) {
                Text(period.start, format: .dateTime.month(.wide).year())
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            } else {
                Button { anchor = .now } label: {
                    Text(period.start, format: .dateTime.month(.wide).year())
                        .font(.headline)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityHint("Go to current period")
                .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            Button("Next period", systemImage: "chevron.right") {
                anchor = period.next().start
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
            .disabled(period.contains(.now))
        }
    }
}

// MARK: - CalendarMonthGrid

/// Reads the expenses itself, so only the grid is re-evaluated when they change.
private struct CalendarMonthGrid: View {
    @Environment(\.expenseService) private var expenseService
    let month: CalendarMonth
    let selectedDay: Date?
    let onSelect: (Date) -> Void

    private enum ViewTraits {
        static let spacing = MUSpacer.size01
    }

    var body: some View {
        let totals = expenseService.expenses.filter { month.period.contains($0.date) }.totalsByDay()
        let maximum = totals.values.max() ?? 0
        let columns = Array(repeating: GridItem(.flexible(), spacing: ViewTraits.spacing), count: 7)

        LazyVGrid(columns: columns, spacing: ViewTraits.spacing) {
            ForEach(Array(month.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            ForEach(0..<month.leadingBlanks, id: \.self) { _ in
                Color.clear
                    .accessibilityHidden(true)
            }
            ForEach(month.days, id: \.self) { day in
                CalendarDayCell(day: day,
                                amount: totals[day] ?? 0,
                                maximum: maximum,
                                isSelected: day == selectedDay,
                                onSelect: onSelect)
            }
        }
    }
}

// MARK: - CalendarDayCell

private struct CalendarDayCell: View {
    @Environment(\.currencyCode) private var currencyCode
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .callout) private var todayMarkerSize: CGFloat = 28
    let day: Date
    let amount: Double
    /// The biggest day of the month, which gets the strongest tint.
    let maximum: Double
    let isSelected: Bool
    let onSelect: (Date) -> Void

    private enum ViewTraits {
        static let maximumTint = 0.5
        static let maximumDarkTint = 0.35
        static let minimumTint = 0.12
        static let selectionWidth: CGFloat = 2
    }

    var body: some View {
        Button { onSelect(day) } label: {
            VStack(spacing: 0) {
                let isToday = Calendar.current.isDateInToday(day)
                Text(day, format: .dateTime.day())
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Color(.systemBackground) : Color.primary)
                    .frame(minWidth: todayMarkerSize, minHeight: todayMarkerSize)
                    .background {
                        if isToday { Circle().fill(Color.accentColor) }
                    }
                if !dynamicTypeSize.isAccessibilitySize {
                    // A hidden placeholder keeps every row the same height.
                    Text(amount > 0 ? amount.formattedCompactMoney(code: currencyCode) : "0")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .opacity(amount > 0 ? 1 : 0)
                }
            }
            .padding(.vertical, MUSpacer.size02)
            .frame(maxWidth: .infinity)
            .background(tint, in: .rect(cornerRadius: MURadius.small))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: MURadius.small)
                        .strokeBorder(Color.primary, lineWidth: ViewTraits.selectionWidth)
                }
            }
            .contentShape(.rect(cornerRadius: MURadius.small))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(amount > 0 ? Text(amount.formattedMoney(code: currencyCode)) : Text(verbatim: ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Square-root scale, so one very expensive day does not wash out the rest.
    private var tint: Color {
        guard amount > 0, maximum > 0 else { return .clear }
        let intensity = (amount / maximum).squareRoot()
        let maximum = colorScheme == .dark ? ViewTraits.maximumDarkTint : ViewTraits.maximumTint
        let range = maximum - ViewTraits.minimumTint
        return Color.accentColor.opacity(ViewTraits.minimumTint + range * intensity)
    }
}

// MARK: - CalendarDaySection

/// The expenses of the selected day, newest first, with the day's total in the header.
private struct CalendarDaySection: View {
    @Environment(\.expenseService) private var expenseService
    @Environment(\.currencyCode) private var currencyCode
    let day: Date
    @Binding var selectedItem: Expense?

    var body: some View {
        let calendar = Calendar.current
        let expenses = expenseService.expenses
            .filter { calendar.isDate($0.date, inSameDayAs: day) }
            .sorted(by: >)
        let total = expenses.reduce(0) { $0 + $1.amount }

        Section {
            if expenses.isEmpty {
                Text("No expenses on this day")
                    .foregroundStyle(.secondary)
            }
            ForEach(expenses) { expense in
                ExpenseListRow(expense: expense, selectedItem: $selectedItem)
            }
        } header: {
            HStack(alignment: .firstTextBaseline) {
                Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.title3.bold())
                    .foregroundStyle(Color.primary)
                Spacer()
                if total > 0 {
                    Text(total.formattedMoney(code: currencyCode))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .textCase(nil)
        }
    }
}

// MARK: - Previews

#Preview("Mock data") {
    NavigationStack {
        ExpensesCalendarView(anchor: .now)
    }
}

#Preview("Accessibility size") {
    NavigationStack {
        ExpensesCalendarView(anchor: .now)
    }
    .dynamicTypeSize(.accessibility3)
}
