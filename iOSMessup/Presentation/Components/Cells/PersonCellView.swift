//
//  PersonCellView.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 19/11/26.
//

import SwiftUI
import MUDesignSystem

// MARK: - PersonCellView

/// Plain row content: the enclosing `List` provides the surface.
struct PersonCellView: View {
    @Environment(\.currencyCode) private var currencyCode
    let item: PersonBalance

    var body: some View {
        MUTransactionRow(systemImage: "person.fill",
                         tint: tint,
                         title: Text(item.person.name),
                         subtitle: stateText,
                         amount: amountText,
                         detail: lastActivityText)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
    }

    /// Settled and new people are neutral; the others take a stable tone from the brand palette (never green).
    private var tint: Color {
        guard item.state != .settled else { return .secondary }
        let palette = [Color.designSystem.tangerine, Color.designSystem.sunYellow,
                       Color.designSystem.bubblegum, Color.designSystem.deepBlue]
        // Not `hashValue`: it changes on every launch.
        let seed = item.person.id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return palette[seed % palette.count]
    }

    private var stateText: Text {
        if item.lastActivity == nil { return Text("No entries yet") }
        return switch item.state {
        case .owesMe: Text("Owes you")
        case .iOwe: Text("You owe")
        case .settled: Text("Settled up")
        }
    }

    private var amountText: Text {
        if item.lastActivity == nil { return Text("Add entry").foregroundStyle(.tint) }
        return switch item.state {
        case .owesMe, .iOwe: Text(abs(item.balance).formattedMoney(code: currencyCode))
        case .settled: Text(0.0.formattedMoney(code: currencyCode))
        }
    }

    /// Last activity, labelled as such for VoiceOver; the year is dropped for the current year.
    private var lastActivityText: Text? {
        item.lastActivity.map { Text($0, format: dateFormat($0)) }
    }

    private func dateFormat(_ date: Date) -> Date.FormatStyle {
        Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
            ? .dateTime.day().month(.abbreviated)
            : .dateTime.day().month(.abbreviated).year()
    }

    private var accessibilityText: String {
        let name = item.person.name
        guard let last = item.lastActivity else { return String(localized: "\(name), no entries yet") }
        let amount = abs(item.balance).formattedMoney(code: currencyCode)
        let date = last.formatted(dateFormat(last))
        return switch item.state {
        case .owesMe: String(localized: "\(name), owes you \(amount), last activity \(date)")
        case .iOwe: String(localized: "\(name), you owe \(amount), last activity \(date)")
        case .settled: String(localized: "\(name), settled up, last activity \(date)")
        }
    }
}

// MARK: - Previews

#Preview("Regular") {
    List(DebtSummary(people: Person.mockArray, entries: DebtEntry.mockArray).balances) { item in
        PersonCellView(item: item)
    }
    .listStyle(.insetGrouped)
}

#Preview("Accessibility size") {
    List(DebtSummary(people: Person.mockArray, entries: DebtEntry.mockArray).balances) { item in
        PersonCellView(item: item)
    }
    .listStyle(.insetGrouped)
    .dynamicTypeSize(.accessibility3)
}
