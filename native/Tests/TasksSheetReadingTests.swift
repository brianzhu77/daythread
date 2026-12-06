import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

/// The screen's own reading, recording per call whether it was lent an index.
private actor LentRecorder {
  private(set) var lent: [Bool] = []

  func record(_ previous: Bool) { lent.append(previous) }

  nonisolated var read: TasksViewController.Read {
    { [self] workspace, previous, view, today, held in
      await record(previous != nil)
      return await TasksViewController.readOffMain(workspace, previous, view, today, held)
    }
  }
}

/// The Tasks world at `revision`, so a copy of it is a state of its own.
private func tasksWorldAt(revision: Int) throws -> Workspace {
  var object = try #require(try TasksFixtures.workspace().json().objectValue)
  object["revision"] = .number(String(revision))
  return try #require(Workspace(.object(object)))
}

/// A sheet over the Tasks screen reads its value from the same reading as the lists, off the main actor, and knows the
/// state that reading is of (§17.5, §17.8): asked with the lists, read again when the sheet changes, moved on by a
/// reading found unchanged, forgotten with the account.
@MainActor
@Suite struct TasksSheetReadingTests {
  @Test func a_sheet_asked_is_read_with_the_lists() async throws {
    let tasks = try TasksScreen(try await TasksScreen.harness())
    try await soon { tasks.screen.readingsApplied == 1 }
    let applied = tasks.screen.readingsApplied

    tasks.screen.sheet = .repeatEditor(taskId: "bins")
    try await soon {
      tasks.drawn()
      return tasks.screen.sheetReading != nil
    }

    let sheetRead = try #require(tasks.screen.sheetReading)
    let editorValue: RepeatEditor.Value? =
      switch sheetRead.reading {
      case .repeatEditor(let found): found
      }
    let value = try #require(editorValue)
    #expect(value.fields.every == .week)
    #expect(value.nextLine == "Next Thu, Dec 3")
    #expect(value.title == "Take out the bins")
    #expect(sheetRead.readAt == tasks.screen.readAtNow)
    #expect(tasks.screen.readingsApplied == applied + 1)
    #expect(tasks.items(.today) == (try TasksFixtures.lists(.today)).sections.flatMap(\.rows).map(\.id))
    tasks.close()
  }

  @Test func opening_and_closing_a_sheet_asks_a_reading_and_reuses_the_index() async throws {
    let recorder = LentRecorder()
    let tasks = try TasksScreen(try await TasksScreen.harness(), read: recorder.read)
    try await soon { tasks.screen.readingsApplied == 1 }
    let started = tasks.screen.readingsStarted
    #expect(await recorder.lent == [false])

    tasks.screen.sheet = .repeatEditor(taskId: "bins")
    try await soon {
      tasks.drawn()
      return tasks.screen.sheetReading != nil
    }
    #expect(tasks.screen.readingsStarted == started + 1)
    #expect(await recorder.lent == [false, true], "one call, lent the lists' index")

    tasks.screen.sheet = nil
    try await soon {
      tasks.drawn()
      return tasks.screen.sheetReading == nil
    }
    #expect(tasks.screen.readingsStarted == started + 2)
    #expect(await recorder.lent == [false, true, true])
    tasks.close()
  }

  @Test func a_sheet_of_a_to_do_not_open_reads_nil() async throws {
    let tasks = try TasksScreen(try await TasksScreen.harness())
    try await soon { tasks.screen.readingsApplied == 1 }

    tasks.screen.sheet = .repeatEditor(taskId: "garage")
    try await soon {
      tasks.drawn()
      return tasks.screen.readingsApplied == 2
    }
    #expect(tasks.screen.sheetReading?.reading == .repeatEditor(nil), "done")

    tasks.screen.sheet = .repeatEditor(taskId: "nope")
    try await soon {
      tasks.drawn()
      return tasks.screen.readingsApplied == 3
    }
    #expect(tasks.screen.sheetReading?.reading == .repeatEditor(nil), "no such to-do")
    tasks.close()
  }

  @Test func no_sheet_asked_hands_no_sheet_reading() async throws {
    let tasks = try TasksScreen(try await TasksScreen.harness())
    try await soon { tasks.screen.readingsApplied == 1 }

    #expect(tasks.screen.sheet == nil)
    #expect(tasks.screen.sheetReading == nil)
    tasks.close()
  }

  @Test func a_reading_found_unchanged_moves_the_sheets_state() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { tasks.screen.readingsApplied == 1 }
    tasks.screen.sheet = .repeatEditor(taskId: "bins")
    try await soon {
      tasks.drawn()
      return tasks.screen.sheetReading != nil
    }
    let before = try #require(tasks.screen.sheetReading)
    let applied = tasks.screen.readingsApplied

    // A state that changes only the offline flag: the server, asked, does not answer.
    await h.model.refresh()
    try await soon { h.model.state.offline }
    try await soon {
      tasks.drawn()
      return tasks.screen.sheetReading?.readAt == tasks.screen.readAtNow
    }

    #expect(tasks.screen.sheetReading?.readAt != before.readAt, "moved on")
    #expect(tasks.screen.sheetReading?.reading == before.reading)
    #expect(tasks.screen.readingsApplied == applied)
    tasks.close()
  }

  @Test func an_account_change_forgets_the_sheet() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { tasks.screen.readingsApplied == 1 }
    tasks.screen.sheet = .repeatEditor(taskId: "bins")
    try await soon {
      tasks.drawn()
      return tasks.screen.sheetReading != nil
    }

    await h.server.add([.workspace(.full(try tasksWorldAt(revision: 7), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    tasks.drawn()
    #expect(tasks.screen.sheet == nil)
    #expect(tasks.screen.sheetReading == nil)

    // The first reading of `two` asks no sheet: the same to-do there is not read for the last account's sheet.
    try await soon {
      tasks.drawn()
      return tasks.screen.appliedOwner == "two"
    }
    #expect(tasks.screen.sheet == nil)
    #expect(tasks.screen.sheetReading == nil)
    tasks.close()
  }
}
