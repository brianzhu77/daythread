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
      case .blockerPicker: nil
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

    // Closing forgets the sheet's reading at once; the reading it asks is waited for by its count.
    let applied = tasks.screen.readingsApplied
    tasks.screen.sheet = nil
    #expect(tasks.screen.sheetReading == nil)
    try await soon {
      tasks.drawn()
      return tasks.screen.readingsApplied == applied + 1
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

  @Test func a_reading_found_unchanged_with_no_sheet_hands_no_sheet_reading() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { tasks.screen.readingsApplied == 1 }
    await h.model.refresh()
    try await soon { h.model.state.offline }
    try await soon {
      tasks.drawn()
      return tasks.screen.shown?.readAt == tasks.screen.readAtNow
    }
    #expect(tasks.screen.sheetReading == nil)
    tasks.close()
  }

  // MARK: A reading is kept only for the sheet it was asked for

  /// The screen over the Tasks world, read through `gate`, its first lists applied.
  private func gatedScreen(_ gate: ReadGate) async throws -> TasksScreen {
    let tasks = try TasksScreen(try await TasksScreen.harness(), read: gate.read)
    try await eventually {
      await gate.releaseAll()
      tasks.drawn()
      return tasks.screen.readingsApplied == 1
    }
    return tasks
  }

  /// `sheet` asked and its reading held by `gate` (call number `number`); then the screen off its window, so the
  /// change the test makes next asks nothing until it is back, and the held reading returns into it.
  private func heldThenAway(
    _ tasks: TasksScreen, _ gate: ReadGate, asking sheet: TasksSheet?, number: Int
  ) async throws {
    tasks.screen.sheet = sheet
    tasks.drawn()
    try await eventually { await gate.waits.requested.count == number + 1 }
    tasks.away()
    try await soon { !tasks.screen.inWindow }
  }

  /// Back in the window: the reading it asks (call number `number`) released and applied.
  private func backAndRead(_ tasks: TasksScreen, _ gate: ReadGate, number: Int) async throws {
    tasks.back()
    try await eventually {
      tasks.drawn()
      return await gate.waits.requested.count == number + 1
    }
    let applied = tasks.screen.readingsApplied
    await gate.waits.release(number)
    try await soon { tasks.screen.readingsApplied == applied + 1 }
  }

  @Test func a_reading_of_the_last_sheet_is_not_kept_for_the_new_one() async throws {
    let gate = ReadGate()
    let tasks = try await gatedScreen(gate)
    try await heldThenAway(tasks, gate, asking: .repeatEditor(taskId: "bins"), number: 1)

    tasks.screen.sheet = .repeatEditor(taskId: "bank")
    await gate.waits.release(1)
    try await soon { tasks.screen.readingsApplied == 2 }
    #expect(tasks.screen.sheetReading == nil, "bins' reading is not bank's")

    try await backAndRead(tasks, gate, number: 2)
    let kept = try #require(tasks.screen.sheetReading)
    #expect(kept.sheet == .repeatEditor(taskId: "bank"))
    let editorValue: RepeatEditor.Value? =
      switch kept.reading {
      case .repeatEditor(let found): found
      case .blockerPicker: nil
      }
    #expect(editorValue?.taskId == "bank")
    tasks.close()
  }

  @Test func two_ids_of_one_letter_in_two_forms_are_two_sheets() async throws {
    // "é" as one scalar, and as "e" with a combining acute: one string to Swift, two ids to the web.
    let composed = "\u{E9}"
    let decomposed = "e\u{301}"
    #expect(composed == decomposed, "one string to Swift")
    #expect(TasksSheet.blockerPicker(taskId: composed) != .blockerPicker(taskId: decomposed))
    #expect(TasksSheet.repeatEditor(taskId: composed) != .repeatEditor(taskId: decomposed))
    #expect(TasksSheet.blockerPicker(taskId: composed) == .blockerPicker(taskId: composed))
    #expect(TasksSheet.repeatEditor(taskId: composed) != .blockerPicker(taskId: composed))

    let gate = ReadGate()
    let tasks = try await gatedScreen(gate)
    try await heldThenAway(tasks, gate, asking: .blockerPicker(taskId: composed), number: 1)
    tasks.screen.sheet = .blockerPicker(taskId: decomposed)
    await gate.waits.release(1)
    try await soon { tasks.screen.readingsApplied == 2 }
    #expect(tasks.screen.sheetReading == nil, "the composed id's reading is not the decomposed id's")

    try await backAndRead(tasks, gate, number: 2)
    let kept = try #require(tasks.screen.sheetReading)
    guard case .blockerPicker(let keptId) = kept.sheet else {
      Issue.record("not the picker's reading: \(kept.sheet)")
      return
    }
    #expect(Array(keptId.utf16) == Array(decomposed.utf16))
    tasks.close()
  }

  @Test func a_sheet_closed_with_its_reading_out_gets_no_reading_back() async throws {
    let gate = ReadGate()
    let tasks = try await gatedScreen(gate)
    tasks.screen.sheet = .repeatEditor(taskId: "bins")
    try await eventually {
      await gate.releaseAll()
      tasks.drawn()
      return tasks.screen.sheetReading != nil
    }
    // Another reading of the same sheet, held.
    tasks.screen.select(.open)
    tasks.drawn()
    try await eventually { await gate.waits.requested.count == 3 }
    tasks.away()
    try await soon { !tasks.screen.inWindow }

    tasks.screen.sheet = nil
    #expect(tasks.screen.sheetReading == nil, "at once")
    await gate.waits.release(2)
    try await soon { tasks.screen.readingsApplied == 3 }
    #expect(tasks.screen.sheetReading == nil)
    tasks.close()
  }

  @Test func the_last_sheets_to_do_gone_is_not_the_new_sheets() async throws {
    let gate = ReadGate()
    let tasks = try await gatedScreen(gate)
    // `garage` is done: its reading is the editor's nil.
    try await heldThenAway(tasks, gate, asking: .repeatEditor(taskId: "garage"), number: 1)

    tasks.screen.sheet = .repeatEditor(taskId: "bins")
    await gate.waits.release(1)
    try await soon { tasks.screen.readingsApplied == 2 }
    #expect(tasks.screen.sheetReading == nil, "garage's nil does not close bins' editor")

    try await backAndRead(tasks, gate, number: 2)
    let kept = try #require(tasks.screen.sheetReading)
    #expect(kept.sheet == .repeatEditor(taskId: "bins"))
    #expect(kept.reading != .repeatEditor(nil))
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
