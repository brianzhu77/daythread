import Testing

@testable import DaythreadCore

/// The to-dos due on a day and a day page's place, as the index records them in the walk it already makes.
@Suite struct TodoIndexDueTests {
  private static func dated(_ text: String) throws -> LocalDate { try #require(LocalDate(text), "\(text)") }

  @Test func without_ancestry_the_rows_are_the_open_to_dos_due_that_day() throws {
    let workspace = try CalendarDaysTests.calendarWorld()
    let plain = TodoIndex(workspace)
    let today = try Self.dated("2026-11-26")
    let wanted: [(String, [String])] = [
      // `Call the bank` is planned there too: without ancestry it is in the due part. `File the taxes` is done.
      ("2026-11-26", ["Call the bank", "Pay the rent"]),
      ("2026-11-27", ["Pay the gas", "File the form"]),
      ("2026-11-28", []),
      ("2026-11-29", []),
      // `Mend the fence` is set aside: `paused` is not read.
      ("2026-11-30", ["Water the plants", "Mend the fence"]),
      ("2026-12-01", []), ("2026-12-02", []), ("2026-12-03", []), ("2026-12-04", []), ("2026-12-05", []),
    ]
    for (text, words) in wanted {
      let on = try Self.dated(text)
      #expect(CalendarTasks.rows(on: on, index: plain, today: today).map(\.words) == words, "\(text)")
    }

    let asked = TodoIndex(workspace, ancestry: true)
    var on = try Self.dated("2026-11-16")
    let last = try Self.dated("2027-01-06")
    while on <= last {
      #expect(plain.due(on: on) == asked.due(on: on), "\(on.value)")
      on = try #require(on.adding(days: 1))
    }
  }

  private static func task(_ id: String, status: String = "open", due: String?) -> JSONValue {
    guard case .object(var object) = TestWorkspace.task(id, status: status) else { preconditionFailure("a task object") }
    object["deadlineOn"] = due.map { .string($0) } ?? .null
    return .object(object)
  }

  @Test func the_first_to_do_of_an_id_whatever_its_status() throws {
    let workspace = try TestWorkspace.make(tasks: [
      Self.task("a", status: "done", due: "2026-11-27"),
      Self.task("b", due: "2026-11-27"),
      Self.task("b", due: "2026-11-28"),
      Self.task("c", due: nil),
    ])
    for index in [TodoIndex(workspace), TodoIndex(workspace, ancestry: true)] {
      #expect(index.due(on: try Self.dated("2026-11-27")) == ["a", "b"])
      #expect(index.due(on: try Self.dated("2026-11-28")) == [])
    }
  }

  @Test func the_day_pages_place() throws {
    let workspace = try CalendarDaysTests.calendarWorld()
    let asked = TodoIndex(workspace, ancestry: true)
    let place = try #require(workspace.pages.firstIndex { $0.id == "day:2026-12-02" })
    // Its trash stamp is empty: the page is live.
    #expect(workspace.pages[place].trashedAt == "")
    #expect(asked.dayPagePosition(on: try Self.dated("2026-12-02")) == place)
    #expect(asked.dayPagePosition(on: try Self.dated("2026-12-01")) == nil, "its page is in Trash")
    // The live page of Dec 3 is the second of the date; the first is in Trash.
    let newer = try #require(workspace.pages.firstIndex { $0.id == "day:2026-12-03:2" })
    #expect(asked.dayPagePosition(on: try Self.dated("2026-12-03")) == newer)
    #expect(TodoIndex(workspace).dayPagePosition(on: try Self.dated("2026-12-02")) == nil, "without ancestry")
  }
}
