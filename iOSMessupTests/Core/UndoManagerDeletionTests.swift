//
//  UndoManagerDeletionTests.swift
//  iOSMessupTests
//

import Foundation
import Testing
@testable import iOSMessup

struct UndoManagerDeletionTests {
    @Test func undoRunsRestoreAndNamesTheAction() async {
        let manager = UndoManager()
        manager.groupsByEvent = false
        var restored = 0
        manager.beginUndoGrouping()
        manager.registerDeletion(named: "Delete Expense") { restored += 1 }
        manager.endUndoGrouping()

        #expect(manager.undoActionName == "Delete Expense")
        manager.undo()
        await Task.yield()
        #expect(restored == 1)
    }
}
