//
//  SettingsView.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 30/1/25.
//

import SwiftUI
import MUDesignSystem

// MARK: - SettingsRoute

private enum SettingsRoute: Hashable {
    case currency
}

// MARK: - SettingsView

struct SettingsView: View {
    @State private var isShowingBudget = false

    var body: some View {
        NavigationStack {
            List {
                SettingsHeaderSection()
                PreferencesSection(isShowingBudget: $isShowingBudget)
                NotificationsSection(isShowingBudget: $isShowingBudget)
                IntelligenceStatusSection()
                DataSection()
                AboutSection()
                #if DEBUG
                DebugSection()
                #endif
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Settings")
            .navigationDestination(for: SettingsRoute.self) { route in
                switch route {
                case .currency: CurrencyPickerView()
                }
            }
            .sheet(isPresented: $isShowingBudget) { BudgetFormView() }
        }
    }
}

// MARK: - SettingsHeaderSection

private struct SettingsHeaderSection: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var logoSize: CGFloat = 72

    var body: some View {
        Section {
            VStack(spacing: MUSpacer.size02) {
                if !dynamicTypeSize.isAccessibilitySize {
                    Image("logoPNG")
                        .resizable()
                        .scaledToFit()
                        .frame(width: logoSize, height: logoSize)
                        .accessibilityHidden(true)
                }
                Text(verbatim: "Messup")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("Your money, on this device only.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .clearListRow()
        }
    }
}

// MARK: - PreferencesSection

private struct PreferencesSection: View {
    @Binding var isShowingBudget: Bool
    @AppStorage(AppCurrency.storageKey) private var currencyCode = AppCurrency.defaultCode

    var body: some View {
        Section("Preferences") {
            NavigationLink(value: SettingsRoute.currency) {
                LabeledContent("Currency", value: "\(AppCurrency.localizedName(for: currencyCode)) (\(currencyCode))")
            }
            BudgetRow(currencyCode: currencyCode, isShowingBudget: $isShowingBudget)
        }
    }
}

// MARK: - BudgetRow

private struct BudgetRow: View {
    @Environment(\.budgetService) private var budgetService
    let currencyCode: String
    @Binding var isShowingBudget: Bool

    var body: some View {
        Button {
            isShowingBudget = true
        } label: {
            LabeledContent {
                HStack(spacing: MUSpacer.size01) {
                    if let budget = budgetService.budget {
                        Text(budget.monthlyLimit.formattedMoney(code: currencyCode))
                            .font(MUTypography.bodyAmount)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Set up")
                            .foregroundStyle(.tint)
                    }
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            } label: {
                Text("Monthly budget")
                    .foregroundStyle(.primary)
            }
            .contentShape(.rect)
        }
        .accessibilityHint("Opens the budget editor")
    }
}

// MARK: - NotificationsSection

private struct NotificationsSection: View {
    @Environment(\.notificationService) private var notificationService
    @Environment(\.budgetService) private var budgetService
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(NotificationPreferences.budgetAlertsKey) private var budgetAlertsEnabled = false
    @AppStorage(NotificationPreferences.weeklySummaryKey) private var weeklySummaryEnabled = false
    @State private var isSystemDenied = false
    @State private var isShowingDenied = false
    @Binding var isShowingBudget: Bool

    var body: some View {
        let hasBudget = budgetService.budget != nil

        Section {
            Toggle("Budget alerts", isOn: $budgetAlertsEnabled)
                .disabled(!hasBudget || (isSystemDenied && !budgetAlertsEnabled))
            Toggle("Weekly reminder", isOn: $weeklySummaryEnabled)
                .disabled(isSystemDenied && !weeklySummaryEnabled)
            if isSystemDenied {
                NotificationsOffRow()
            }
            if !hasBudget {
                Button("Set budget") { isShowingBudget = true }
            }
        } header: {
            Text("Notifications")
        } footer: {
            NotificationsFooter(hasBudget: hasBudget)
        }
        .task { await refreshPermission() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refreshPermission() } }
        }
        .onChange(of: budgetAlertsEnabled) { _, isOn in
            guard isOn else { return }
            Task { if await authorize() == false { budgetAlertsEnabled = false } }
        }
        .onChange(of: weeklySummaryEnabled) { _, isOn in
            Task {
                if isOn, await authorize() == false {
                    weeklySummaryEnabled = false
                    return
                }
                await notificationService.setWeeklySummary(enabled: isOn)
            }
        }
        .alert("Notifications are off", isPresented: $isShowingDenied) {
            Button("Open Settings") { openURL(URL(string: UIApplication.openNotificationSettingsURLString)!) }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Turn on notifications for Messup in the iOS Settings app to use this.")
        }
    }

    /// Asks for permission in context (when a switch is turned on); offers the iOS Settings shortcut when denied.
    private func authorize() async -> Bool {
        let granted = await notificationService.requestAuthorization()
        if !granted { isShowingDenied = true }
        await refreshPermission()
        return granted
    }

    private func refreshPermission() async {
        isSystemDenied = await notificationService.permission() == .denied
    }
}

// MARK: - NotificationsOffRow

private struct NotificationsOffRow: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: MUSpacer.size01) {
            Text("Notifications are off for Messup in iOS Settings.")
                .foregroundStyle(.secondary)
            Button("Open Settings") {
                openURL(URL(string: UIApplication.openNotificationSettingsURLString)!)
            }
        }
    }
}

// MARK: - NotificationsFooter

private struct NotificationsFooter: View {
    let hasBudget: Bool

    var body: some View {
        if hasBudget {
            Text("Budget alerts tell you when you reach \(0.8.formatted(.percent)) of your monthly budget and when you go over it. The weekly reminder arrives every Sunday at 6 PM.")
        } else {
            Text("Set a monthly budget to get budget alerts. The weekly reminder arrives every Sunday at 6 PM.")
        }
    }
}

// MARK: - IntelligenceStatusSection

private struct IntelligenceStatusSection: View {
    @Environment(\.intelligenceService) private var intelligenceService

    var body: some View {
        let availability = intelligenceService.availability

        Section {
            LabeledContent("On-device model") {
                HStack(spacing: MUSpacer.size01) {
                    if availability == .modelNotReady { ProgressView() }
                    Text(availability.shortStatusText)
                }
            }
        } header: {
            Text("Apple Intelligence")
        } footer: {
            if let recovery = availability.recoveryText {
                Text(recovery)
            } else {
                Text("Runs on this device. Your data never leaves it.")
            }
        }
    }
}

// MARK: - DataSection

private struct DataSection: View {
    var body: some View {
        Section {
            ExportDataRow()
            if MUEnvironmentConfigurator.current == .local {
                DeleteAllDataRow()
            }
        } header: {
            Text("Data")
        } footer: {
            Text("Your data is stored only on this iPhone. Export a CSV to keep a copy elsewhere.")
        }
    }
}

// MARK: - ExportDataRow

/// The CSV is not built until the user shares it (`ExportFile` is a `Transferable`), so data changes cost nothing here.
private struct ExportDataRow: View {
    @Environment(\.expenseService) private var expenseService
    @Environment(\.incomeService) private var incomeService
    @Environment(\.debtsService) private var debtsService
    @AppStorage(AppCurrency.storageKey) private var currencyCode = AppCurrency.defaultCode

    var body: some View {
        let hasData = !expenseService.expenses.isEmpty
            || !incomeService.incomes.isEmpty
            || !debtsService.entries.isEmpty

        if hasData {
            let file = ExportFile(expenses: expenseService.expenses,
                                  incomes: incomeService.incomes,
                                  debts: debtsService.entries,
                                  people: debtsService.people,
                                  currencyCode: currencyCode,
                                  fileName: CSVExporter.fileName())
            ShareLink(item: file, preview: SharePreview(file.fileName)) {
                Label("Export data", systemImage: "square.and.arrow.up")
            }
        } else {
            Button {} label: {
                Label("Export data", systemImage: "square.and.arrow.up")
            }
            .disabled(true)
            .accessibilityHint("Add an expense, income or debt first")
        }
    }
}

// MARK: - ExportFile

/// A snapshot of the data that becomes a dated CSV only when it is shared.
private struct ExportFile: Transferable {
    let expenses: [Expense]
    let incomes: [Income]
    let debts: [DebtEntry]
    let people: [Person]
    let currencyCode: String
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            let csv = await file.csv()
            let url = FileManager.default.temporaryDirectory.appending(path: file.fileName)
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }

    @MainActor
    private func csv() -> String {
        CSVExporter.csv(expenses: expenses, incomes: incomes, debts: debts, people: people, currencyCode: currencyCode)
    }
}

// MARK: - DeleteAllDataRow

private struct DeleteAllDataRow: View {
    @Environment(\.expenseService) private var expenseService
    @Environment(\.incomeService) private var incomeService
    @Environment(\.budgetService) private var budgetService
    @Environment(\.debtsService) private var debtsService
    @State private var isConfirming = false
    @State private var error: (any Error)?

    var body: some View {
        Button("Delete all data", role: .destructive) {
            isConfirming = true
        }
        .confirmationDialog("Delete all data?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Delete all data", role: .destructive) { deleteAll() }
        } message: {
            Text("This removes every expense, income, budget and person from this device. This cannot be undone.")
        }
        .errorAlert("Couldn't delete data", error: $error)
    }

    private func deleteAll() {
        Task {
            do {
                try DataReset.deleteAllData(in: .shared)
                try await expenseService.loadExpenses()
                try await incomeService.load()
                try await budgetService.load()
                try await debtsService.load()
            } catch {
                self.error = error
            }
        }
    }
}

// MARK: - AboutSection

private struct AboutSection: View {
    var body: some View {
        Section {
            LabeledContent("Version", value: version)
        } header: {
            Text("About")
        } footer: {
            Text("Messup keeps all data and AI processing on this device. No account, no servers.")
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}

// MARK: - CurrencyPickerView

struct CurrencyPickerView: View {
    @Environment(\.expenseService) private var expenseService
    @Environment(\.incomeService) private var incomeService
    @Environment(\.debtsService) private var debtsService
    @AppStorage(AppCurrency.storageKey) private var currencyCode = AppCurrency.defaultCode
    @State private var searchText = ""
    @State private var pendingCode: String?

    private var codes: [String] {
        let all = AppCurrency.supportedCodes
        guard !searchText.isEmpty else { return all }
        return all.filter {
            AppCurrency.localizedName(for: $0).localizedStandardContains(searchText)
                || $0.localizedStandardContains(searchText)
        }
    }

    /// The selected currency and the region's, pinned above the full list.
    private var suggestedCodes: [String] {
        var suggested = [currencyCode]
        if let region = Locale.current.currency?.identifier, region != currencyCode,
           AppCurrency.supportedCodes.contains(region) {
            suggested.append(region)
        }
        return suggested
    }

    var body: some View {
        let codes = self.codes

        List {
            if searchText.isEmpty {
                Section("Suggested") {
                    CurrencyRows(codes: suggestedCodes, selected: currencyCode, onPick: pick)
                }
            }
            Section {
                CurrencyRows(codes: codes, selected: currencyCode, onPick: pick)
            } header: {
                if searchText.isEmpty { Text("All currencies") }
            } footer: {
                Text("Existing amounts keep their numbers; only the symbol changes. Messup does not convert currencies.")
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if codes.isEmpty { ContentUnavailableView.search(text: searchText) }
        }
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always))
        .navigationTitle("Currency")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(pendingCode.map { "Change currency to \(AppCurrency.localizedName(for: $0))?" } ?? "",
                            isPresented: Binding(get: { pendingCode != nil }, set: { if !$0 { pendingCode = nil } }),
                            titleVisibility: .visible,
                            presenting: pendingCode) { code in
            Button("Change", role: .destructive) { currencyCode = code }
        } message: { _ in
            Text("Existing amounts keep their numbers; only the symbol changes. Messup does not convert currencies.")
        }
    }

    private func pick(_ code: String) {
        guard code != currencyCode else { return }
        let hasData = !expenseService.expenses.isEmpty
            || !incomeService.incomes.isEmpty
            || !debtsService.entries.isEmpty
        if hasData {
            pendingCode = code
        } else {
            currencyCode = code
        }
    }
}

// MARK: - CurrencyRows

private struct CurrencyRows: View {
    let codes: [String]
    let selected: String
    let onPick: (String) -> Void

    var body: some View {
        ForEach(codes, id: \.self) { code in
            Button {
                onPick(code)
            } label: {
                CurrencyOptionLabel(code: code, isSelected: code == selected)
            }
            .foregroundStyle(.primary)
            .accessibilityAddTraits(code == selected ? .isSelected : [])
        }
    }
}

// MARK: - CurrencyOptionLabel

private struct CurrencyOptionLabel: View {
    let code: String
    let isSelected: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(AppCurrency.localizedName(for: code))
                Text(code).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
    }
}

// MARK: - Previews

#Preview("Mock data") {
    SettingsView()
}

#Preview("Currency picker") {
    NavigationStack { CurrencyPickerView() }
}
