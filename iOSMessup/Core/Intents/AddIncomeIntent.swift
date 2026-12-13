//
//  AddIncomeIntent.swift
//  iOSMessup
//

import AppIntents
import Foundation

// MARK: - AddIncomeIntent

/// Records income ("I got paid 2,100") from Siri, Shortcuts, Spotlight or the Action button. Runs inside the app
/// process with the same services as the UI.
struct AddIncomeIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Add income"
    nonisolated static let description = IntentDescription("Record income in Messup.")

    @Parameter(title: "Amount")
    var amount: Double

    @Parameter(title: "Name")
    var name: String

    @Parameter(title: "Source", default: .salary)
    var source: IncomeSource

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$amount) of income from \(\.$name)") {
            \.$source
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let code = UserDefaults.standard.string(forKey: AppCurrency.storageKey) ?? AppCurrency.defaultCode
        let income = try await record(in: AppServices.shared.incomeService)
        return .result(dialog: "Added \(income.amount.formattedMoney(code: code)) of income from \(income.concept).")
    }

    /// Validates the input and saves the income dated now.
    @MainActor
    func record(in service: IncomeServiceProtocol, now: Date = .now) async throws -> Income {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard amount > 0 else { throw AddIncomeIntentError.invalidAmount }
        guard !trimmed.isEmpty else { throw AddIncomeIntentError.emptyName }
        let income = Income(concept: trimmed, amount: amount, date: now, source: source)
        try await service.createIncome(income)
        return income
    }
}

enum AddIncomeIntentError: Error, CustomLocalizedStringResourceConvertible {
    case invalidAmount
    case emptyName

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .invalidAmount: "The amount must be greater than zero."
        case .emptyName: "The income needs a name."
        }
    }
}

// MARK: - AppEnum conformance

extension IncomeSource: AppEnum {
    nonisolated static let typeDisplayRepresentation: TypeDisplayRepresentation = "Income source"

    nonisolated static let caseDisplayRepresentations: [IncomeSource: DisplayRepresentation] = [
        .salary: "Salary",
        .freelance: "Freelance",
        .investments: "Investments",
        .rentalIncome: "Rental Income",
        .businessProfits: "Business Profits",
        .gifts: "Gifts",
        .inheritance: "Inheritance",
        .bonuses: "Bonuses",
        .taxRefund: "Tax Refund",
        .passiveIncome: "Passive Income",
        .sellingAssets: "Selling Assets",
        .sideHustle: "Side Hustle",
        .governmentBenefits: "Government Benefits",
        .other: "Other"
    ]
}
