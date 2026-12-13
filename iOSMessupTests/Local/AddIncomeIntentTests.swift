//
//  AddIncomeIntentTests.swift
//  iOSMessupTests
//

import Foundation
@testable import iOSMessup
import Testing

struct AddIncomeIntentTests {
    private func intent(amount: Double, name: String) -> AddIncomeIntent {
        var intent = AddIncomeIntent()
        intent.amount = amount
        intent.name = name
        intent.source = .freelance
        return intent
    }

    @Test func recordsTrimmedIncomeWithTheChosenSource() async throws {
        let service = MockIncomeService(initialIncomes: [], delay: 0)
        let income = try await intent(amount: 2100, name: "  Acme  ").record(in: service)
        #expect(service.incomes == [income])
        #expect(income.concept == "Acme")
        #expect(income.source == .freelance)
    }

    @Test func rejectsNonPositiveAmountAndBlankName() async {
        let service = MockIncomeService(initialIncomes: [], delay: 0)
        await #expect(throws: AddIncomeIntentError.self) { try await intent(amount: 0, name: "Acme").record(in: service) }
        await #expect(throws: AddIncomeIntentError.self) { try await intent(amount: 5, name: " ").record(in: service) }
        #expect(service.incomes.isEmpty)
    }
}
