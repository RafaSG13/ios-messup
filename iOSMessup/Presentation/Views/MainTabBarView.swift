//
//  MainTabBarView.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 22/1/25.
//

import SwiftUI

enum AppTab: String, Hashable {
    case expenses
    case income
    case assistant
    case people
    case settings
}

struct MainTabBarView: View {
    @Environment(\.intelligenceService) private var intelligenceService
    // Restored with the scene (iPad, Stage Manager); a fresh launch opens Expenses.
    @SceneStorage("activeTab") private var activeTab: AppTab = .expenses
    // Shared by Expenses and Income so switching tabs keeps the period.
    @State private var kind = PeriodKind.month
    @State private var anchor = Date.now

    var body: some View {
        TabView(selection: $activeTab) {
            Tab("Expenses", systemImage: "creditcard.fill", value: .expenses) {
                ExpensesView(kind: $kind, anchor: $anchor)
            }
            Tab("Income", systemImage: "tray.and.arrow.down.fill", value: .income) {
                IncomeView(kind: $kind, anchor: $anchor)
            }
            if hasAssistant {
                Tab("Assistant", systemImage: "sparkles", value: .assistant) {
                    AssistantView()
                }
            }
            Tab("People", systemImage: "person.2.fill", value: .people) {
                SocialView()
            }
            Tab("Settings", systemImage: "gearshape.fill", value: .settings) {
                SettingsView()
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .onChange(of: hasAssistant) {
            if !hasAssistant && activeTab == .assistant { activeTab = .expenses }
        }
    }

    /// The assistant needs Apple Intelligence hardware; other unavailable states keep the tab (it explains how to enable it).
    private var hasAssistant: Bool {
        intelligenceService.availability != .deviceNotEligible
    }
}

#Preview {
    MainTabBarView()
}
