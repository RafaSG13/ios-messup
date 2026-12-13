//
//  Route.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 27/1/25.
//

import SwiftUI

enum Route: Hashable {
    /// Every expense of the period `kind` containing `anchor`.
    case expenseList(kind: PeriodKind, anchor: Date)
    /// The calendar heat map of the month containing `anchor`.
    case expenseCalendar(anchor: Date)
}

// MARK: - RouteDestinationView

struct RouteDestinationView: View {
    let route: Route

    var body: some View {
        switch route {
        case .expenseList(let kind, let anchor): AllExpensesView(period: Period(kind: kind, containing: anchor))
        case .expenseCalendar(let anchor): ExpensesCalendarView(anchor: anchor)
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        RouteDestinationView(route: .expenseList(kind: .month, anchor: .now))
    }
}
