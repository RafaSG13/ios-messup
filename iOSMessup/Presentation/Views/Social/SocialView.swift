//
//  SocialView.swift
//  iOSMessup
//
//  Created by Rafael Serrano Gamarra on 19/11/26.
//

import SwiftUI
import MUDesignSystem

// MARK: - SocialRoute

private enum SocialRoute: Hashable {
    case person(String)
}

// MARK: - SocialView

/// Money lent to and borrowed from people. Owns the screen state; the lists read the service in child sections.
struct SocialView: View {
    @Environment(\.debtsService) private var debtsService
    @Environment(\.contactsService) private var contactsService
    @State private var path: [SocialRoute] = []
    @State private var isAddingPerson = false
    @State private var formMode: DebtEntryFormView.Mode?
    @State private var personToDelete: Person?
    @State private var searchText = ""
    @State private var error: (any Error)?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                DebtSummarySection(formMode: $formMode)
                PeopleSection(searchText: searchText, formMode: $formMode, personToDelete: $personToDelete)
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(MUSpacer.size04)
            .readableListWidth()
            .navigationTitle("People")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchText, placement: .toolbar, prompt: "Search people")
            .searchToolbarBehavior(.minimize)
            .navigationDestination(for: SocialRoute.self) { route in
                switch route {
                case .person(let id): PersonDetailView(personID: id)
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add person", systemImage: "person.badge.plus") {
                        isAddingPerson = true
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add entry", systemImage: "plus") {
                        formMode = .addForAnyone
                    }
                    .buttonStyle(.glassProminent)
                }
            }
            .errorAlert("Couldn't delete person", error: $error)
            .deletePersonDialog(person: $personToDelete, error: $error)
            .debtEntrySheet(mode: $formMode) { try await debtsService.saveEntry($0) }
            .sheet(isPresented: $isAddingPerson) {
                AddPersonView(contactsAuthorization: contactsService.authorization, onSelect: choose)
            }
        }
    }
}

// MARK: - Actions

private extension SocialView {
    /// A contact that is already in the list opens that person instead of creating a duplicate.
    func choose(_ person: Person) async throws {
        if let contactIdentifier = person.contactIdentifier,
           let existing = debtsService.person(withContactIdentifier: contactIdentifier) {
            path.append(.person(existing.id))
        } else {
            try await debtsService.addPerson(person)
            path.append(.person(person.id))
        }
    }
}

// MARK: - DebtSummarySection

private struct DebtSummarySection: View {
    @Environment(\.debtsService) private var debtsService
    @Environment(\.loadStatus) private var loadStatus
    @Environment(\.retryLoad) private var retryLoad
    @Binding var formMode: DebtEntryFormView.Mode?

    var body: some View {
        let summary = debtsService.debtSummary
        Section {
            if case .error = loadStatus, debtsService.people.isEmpty {
                ContentUnavailableView {
                    Label("Couldn't load people", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Your data could not be read. Try again.")
                } actions: {
                    Button("Try Again", action: retryLoad)
                }
                .clearListRow()
            } else if debtsService.people.isEmpty {
                MUEmptyState("No people yet",
                             systemImage: "person.2",
                             description: "Add someone to track money you lend or borrow.",
                             actionTitle: "Add entry") {
                    formMode = .addForAnyone
                }
                .clearListRow()
            } else {
                DebtSummaryCard(owedToMe: summary.owedToMe, iOwe: summary.iOwe, net: summary.net)
                    .clearListRow(insets: EdgeInsets())
            }
        } footer: {
            if !debtsService.people.isEmpty {
                Text("Money you lend lowers your period balance; repayments raise it.")
            }
        }
    }
}

// MARK: - DebtSummaryCard

/// The two totals you can act on lead; the net is a secondary line, and a fully settled book is one line.
private struct DebtSummaryCard: View {
    @Environment(\.currencyCode) private var currencyCode
    let owedToMe: Double
    let iOwe: Double
    let net: Double

    var body: some View {
        MUCard {
            if owedToMe == 0 && iOwe == 0 {
                Label("All settled up", systemImage: "checkmark.circle")
                    .font(.headline)
                    .foregroundStyle(.tint)
            } else {
                MUAdaptiveStack {
                    Total(caption: "They owe you", amount: owedToMe)
                    Total(caption: "You owe", amount: iOwe)
                }
                if owedToMe > 0 && iOwe > 0 {
                    let amount = abs(net).formattedMoney(code: currencyCode)
                    Text(net >= 0 ? "Net owed to you \(amount)" : "Net you owe \(amount)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Total

private struct Total: View {
    @Environment(\.currencyCode) private var currencyCode
    let caption: LocalizedStringKey
    let amount: Double

    var body: some View {
        VStack(alignment: .leading, spacing: MUSpacer.size01) {
            MUHeroAmount(amount.formattedMoney(code: currencyCode), value: amount)
            Text(caption)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - PeopleSection

private struct PeopleSection: View {
    @Environment(\.debtsService) private var debtsService
    let searchText: String
    @Binding var formMode: DebtEntryFormView.Mode?
    @Binding var personToDelete: Person?

    var body: some View {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = debtsService.debtSummary.balances
        let balances = query.isEmpty ? all : all.filter { $0.person.name.localizedStandardContains(query) }
        // Pending balances and people with no entries yet; settled people (with history) go below.
        let pending = balances.filter { $0.state != .settled || $0.lastActivity == nil }
        let settled = balances.filter { $0.state == .settled && $0.lastActivity != nil }
        if balances.isEmpty && !all.isEmpty {
            Section {
                ContentUnavailableView.search(text: query)
                    .clearListRow()
            }
        }
        if !pending.isEmpty {
            Section {
                PersonRows(items: pending, formMode: $formMode, personToDelete: $personToDelete)
            } header: {
                SectionTitle("Balances")
            }
        }
        if !settled.isEmpty {
            Section {
                PersonRows(items: settled, formMode: $formMode, personToDelete: $personToDelete)
            } header: {
                SectionTitle("Settled")
            }
        }
    }
}

// MARK: - SectionTitle

private struct SectionTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.title3.bold())
            .foregroundStyle(Color.primary)
            .textCase(nil)
    }
}

// MARK: - PersonRows

private struct PersonRows: View {
    let items: [PersonBalance]
    @Binding var formMode: DebtEntryFormView.Mode?
    @Binding var personToDelete: Person?

    var body: some View {
        ForEach(items) { item in
            NavigationLink(value: SocialRoute.person(item.person.id)) {
                PersonCellView(item: item)
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                if item.state != .settled {
                    Button("Settle up") { settleUp(item) }
                        .tint(.accentColor)
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                // Not `role: .destructive`: the row is not removed until the user confirms, and UIKit expects a
                // destructive swipe action to remove its row at once.
                Button("Delete") { personToDelete = item.person }
                    .tint(Color.designSystem.critical)
            }
            .contextMenu {
                Button("Add entry", systemImage: "plus") { formMode = .add(personID: item.person.id) }
                if item.state != .settled {
                    Button("Settle up", systemImage: "checkmark.circle") { settleUp(item) }
                }
                Button("Delete person", systemImage: "trash", role: .destructive) { personToDelete = item.person }
            }
        }
    }

    private func settleUp(_ item: PersonBalance) {
        formMode = .settleUp(personID: item.person.id, balance: item.balance)
    }
}

// MARK: - Preview

#Preview("Mock data") {
    SocialView()
}

#Preview("Empty") {
    SocialView()
        .environment(\.debtsService, MockDebtsService(initialPeople: [], initialEntries: [], delay: 0))
}

#Preview("Failing service") {
    SocialView()
        .environment(\.debtsService, MockDebtsService(delay: 0, shouldFail: true))
}
