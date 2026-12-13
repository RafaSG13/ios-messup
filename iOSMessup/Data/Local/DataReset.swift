//
//  DataReset.swift
//  iOSMessup
//

import Foundation
import SwiftData

// MARK: - DataReset

/// Erases the user's records. Used by Settings ▸ Data ▸ "Delete all data" (every build) and the Debug seeder.
/// Services keep their own observable copies, so callers reload them afterwards.
enum DataReset {
    static func deleteAllData(in store: LocalStore) throws {
        let context = store.context
        try context.delete(model: ExpenseRecord.self)
        try context.delete(model: IncomeRecord.self)
        try context.delete(model: PersonRecord.self)
        try context.delete(model: DebtEntryRecord.self)
        try context.delete(model: BudgetRecord.self)
        try context.save()
    }
}
