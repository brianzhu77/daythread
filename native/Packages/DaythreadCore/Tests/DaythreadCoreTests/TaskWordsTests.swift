import Testing

@testable import DaythreadCore

/// The Tasks screen's words, against `tasks/words.json`.
@Suite struct TaskWordsTests {
  private static func view(named name: String?) throws -> TaskLists.View {
    switch name {
    case "today": .today
    case "upcoming": .upcoming
    case "open": .open
    case "paused": .notToday
    default: throw Fixtures.Missing(path: name ?? "no view")
    }
  }

  private static func kind(named name: String?) throws -> TaskLists.UpcomingKind {
    switch name {
    case "do": .do
    case "start": .start
    case "due": .due
    default: throw Fixtures.Missing(path: name ?? "no kind")
    }
  }

  /// A row of a list that holds one to-do under a parent outside it.
  private static func childRow(parentTitle: String) throws -> TaskLists.Row {
    let workspace = try TestWorkspace.make(
      pages: [
        TestWorkspace.day(
          "2026-11-26",
          rows: [TestWorkspace.row("parent", role: "reference", children: [TestWorkspace.row("child")])])
      ],
      tasks: [TestWorkspace.task("parent", title: parentTitle), TestWorkspace.task("child", title: "Child")])
    let today = try #require(LocalDate("2026-11-26"))
    let lists = TaskLists.of(
      .today, in: workspace, index: TodoIndex(workspace, ancestry: true), today: today, holding: [])
    return try #require(lists.sections.first?.rows.first)
  }

  @Test func the_words_are_the_webs() throws {
    let words = try Fixtures.object("tasks/words.json")

    for pair in words["views"]?.arrayValue ?? [] {
      let parts = try #require(pair.arrayValue)
      #expect(TaskLists.label(try Self.view(named: parts[0].stringValue)) == parts[1].stringValue)
    }
    for pair in words["empty"]?.arrayValue ?? [] {
      let parts = try #require(pair.arrayValue)
      #expect(TaskLists.emptySentence(try Self.view(named: parts[0].stringValue)) == parts[1].stringValue)
    }
    #expect(TaskLists.loading == words["loading"]?.stringValue)

    for entry in words["upcoming"]?.arrayValue ?? [] {
      let parts = try #require(entry.arrayValue)
      let kinds = try (parts[0].arrayValue ?? []).map { try Self.kind(named: $0.stringValue) }
      let due = parts[1].stringValue.flatMap(LocalDate.init)
      let today = try #require(parts[2].stringValue.flatMap(LocalDate.init))
      #expect(
        TaskLists.upcomingLabel(kinds: kinds, due: due, today: today) == parts[3].stringValue,
        "\(parts[0]) due \(String(describing: due))")
    }

    let circle = TaskLists.Row.sample(words: "Buy paint")
    #expect(circle.circleLabel == "Mark Buy paint done")
    for pair in words["markDone"]?.arrayValue ?? [] {
      let parts = try #require(pair.arrayValue)
      #expect(TaskLists.Row.sample(words: parts[0].stringValue ?? "?").circleLabel == parts[1].stringValue)
    }
    for pair in words["actions"]?.arrayValue ?? [] {
      let parts = try #require(pair.arrayValue)
      #expect(TaskLists.Row.sample(words: parts[0].stringValue ?? "?").menuLabel == parts[1].stringValue)
    }

    for pair in words["parentLine"]?.arrayValue ?? [] {
      let parts = try #require(pair.arrayValue)
      let title = try #require(parts[0].stringValue)
      let child = try Self.childRow(parentTitle: title)
      // The web draws `↳ <title>` or nothing; the row holds the title for the first and nil for the second.
      #expect(child.parentWords == (parts[1].stringValue == nil ? nil : title), "parent: \(title)")
    }
  }
}

extension TaskLists.Row {
  /// A row of no list in particular, for the words that read only its title.
  fileprivate static func sample(words: String) -> TaskLists.Row {
    TaskLists.Row(
      id: TaskLists.ItemID(view: .open, date: nil, taskId: "t"), taskId: "t", words: words, depth: 0,
      parentWords: nil, tag: nil, tagPassed: false, setAside: false, repeatName: nil, repeatLabel: nil, blockedBy: nil,
      blockedByLabel: "Blocked by…", blockers: [], menuKey: TaskLists.MenuKey(setAside: false, plannedToday: false))
  }
}
