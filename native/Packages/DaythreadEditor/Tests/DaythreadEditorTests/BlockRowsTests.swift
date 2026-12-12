import DaythreadCore
import Foundation
import Testing

@testable import DaythreadEditor

@Suite struct BlockRowsTests {
  @Test func rowsOfTheDayWithEverythingFixtureInOrder() throws {
    let rows = BlockRows.rows(for: try EditorFixtures.dayPage(), in: try EditorFixtures.workspace())
    let expected: [(String, BlockRow.Kind, Int)] = [
      ("d1", .text(style: .paragraph), 0),
      ("d2", .text(style: .heading(level: 2)), 0),
      ("d3", .todo(taskId: "editor-task:d3", status: .open, paused: false, facts: nil), 0),
      ("d4", .todo(taskId: "editor-task:d4", status: .open, paused: false, facts: nil), 1),
      ("d5", .todo(taskId: "editor-task:d5", status: .open, paused: false, facts: nil), 2),
      ("d6", .todo(taskId: "editor-task:d6", status: .done, paused: false, facts: nil), 0),
      ("d7", .todo(taskId: "editor-task:d7", status: .open, paused: false, facts: nil), 0),
      ("d8", .text(style: .heading(level: 1)), 0),
      ("d9", .text(style: .numbered(1)), 0),
      ("d10", .text(style: .numbered(2)), 0),
      ("d11", .text(style: .bullet), 0),
      ("d12", .text(style: .numbered(1)), 0),
      ("d13", .text(style: .quote), 0),
      ("d14", .separator, 0),
      ("d15", .text(style: .heading(level: 3)), 0),
      ("d16", .text(style: .paragraph), 0),
      ("d17", .text(style: .paragraph), 0),
      ("d18", .text(style: .paragraph), 0),
      ("d19", .placeholder(name: "Page"), 0),
      ("d20", .todo(taskId: "editor-task:d20", status: nil, paused: false, facts: nil), 0),
      ("d21", .placeholder(name: "Database"), 0),
      ("d22", .placeholder(name: "Synced block"), 0),
      ("d23", .placeholder(name: "Button"), 0),
      ("d24", .placeholder(name: "Smart note"), 0),
      ("d25", .placeholder(name: "Image"), 0),
      ("d26", .placeholder(name: "File"), 0),
    ]
    #expect(rows.map(\.id) == expected.map(\.0))
    #expect(rows.map(\.kind) == expected.map(\.1))
    #expect(rows.map(\.depth) == expected.map(\.2))
  }

  @Test func aRowCarriesTheContentOfItsBlock() throws {
    let rows = BlockRows.rows(for: try EditorFixtures.dayPage(), in: try EditorFixtures.workspace())
    #expect(InlineText.plain(rows[0].content, pageDate: nil) == "A top-level paragraph before any heading")
    #expect(rows.first { $0.id == "d14" }?.content == nil)
    #expect(rows.first { $0.id == "d21" }?.content == nil)
  }

  @Test func numberingRestartsAfterANonNumberedSibling() throws {
    let blocks = [
      block("a", "numberedListItem", text: "a"), block("b", "numberedListItem", text: "b"),
      block("c", "paragraph", text: "c"), block("d", "numberedListItem", text: "d"),
      block("e", "numberedListItem", text: "e", children: [
        block("e1", "numberedListItem", text: "e1"), block("e2", "numberedListItem", text: "e2"),
      ]),
      block("f", "numberedListItem", text: "f"),
    ]
    let rows = BlockRows.rows(for: try makePage(blocks), in: try makeWorkspace())
    #expect(rows.map(\.kind) == [
      .text(style: .numbered(1)), .text(style: .numbered(2)), .text(style: .paragraph),
      .text(style: .numbered(1)), .text(style: .numbered(2)),
      .text(style: .numbered(1)), .text(style: .numbered(2)), .text(style: .numbered(3)),
    ])
    #expect(rows.map(\.id) == ["a", "b", "c", "d", "e", "e1", "e2", "f"])
    #expect(rows.map(\.depth) == [0, 0, 0, 0, 0, 1, 1, 0])
  }

  @Test func aToDoTakesItsStatusFromItsTaskNotFromTheRow() throws {
    let blocks = [
      block("t1", "task", ["taskId": .string("k1")], text: "one"),
      block("t2", "task", ["taskId": .string("k2")], text: "two"),
      block("t3", "task", ["taskId": .string("k3")], text: "three"),
      block("t4", "task", ["taskId": .string("absent")], text: "four"),
      block("t5", "task", text: "no task id"),
    ]
    let workspace = try makeWorkspace(tasks: [
      taskJSON("k1", status: "done"), taskJSON("k2", status: "cancelled", paused: true),
      taskJSON("k3", status: "open"),
    ])
    let rows = BlockRows.rows(for: try makePage(blocks), in: workspace)
    #expect(rows.map(\.kind) == [
      .todo(taskId: "k1", status: .done, paused: false, facts: nil), .todo(taskId: "k2", status: .cancelled, paused: true, facts: nil),
      .todo(taskId: "k3", status: .open, paused: false, facts: nil), .todo(taskId: "absent", status: nil, paused: false, facts: nil),
      .todo(taskId: "", status: nil, paused: false, facts: nil),
    ])
  }

  @Test func a_to_do_row_carries_its_to_dos_id() throws {
    let blocks = [block("b1", "task", ["taskId": .string("k1")], text: "one")]
    let rows = BlockRows.rows(for: try makePage(blocks), in: try makeWorkspace(tasks: [taskJSON("k1", status: "open")]))
    #expect(rows.map(\.id) == ["b1"])
    #expect(rows.map(\.kind) == [.todo(taskId: "k1", status: .open, paused: false, facts: nil)])
  }

  @Test func rowsMadeWithTheIndexsLookupAreTheRowsTheWorkspaceSearchGives() throws {
    let blocks = [
      block("t1", "task", ["taskId": .string("k1")], text: "found"),
      block("t2", "task", ["taskId": .string("absent")], text: "not in the workspace"),
      block("t3", "task", ["taskId": .string("k3")], text: "done"),
      block("t4", "task", ["taskId": .string("k4")], text: "paused"),
      block("t5", "task", ["taskId": .string("k1")], text: "found again"),
      block("t6", "task", ["taskId": .string("dup")], text: "one id, two to-dos"),
    ]
    let workspace = try makeWorkspace(tasks: [
      taskJSON("k1", status: "open"), taskJSON("k3", status: "done"), taskJSON("k4", status: "open", paused: true),
      taskJSON("dup", status: "cancelled"), taskJSON("dup", status: "open"),
    ])
    let searched = BlockRows.rows(for: blocks, in: workspace)
    let looked = BlockRows.rows(for: blocks, in: workspace, index: TodoIndex(workspace))
    #expect(looked == searched)
    #expect(looked.map(\.kind) == [
      .todo(taskId: "k1", status: .open, paused: false, facts: nil),
      .todo(taskId: "absent", status: nil, paused: false, facts: nil),
      .todo(taskId: "k3", status: .done, paused: false, facts: nil),
      .todo(taskId: "k4", status: .open, paused: true, facts: nil),
      .todo(taskId: "k1", status: .open, paused: false, facts: nil),
      .todo(taskId: "dup", status: .cancelled, paused: false, facts: nil),
    ])
  }

  /// The two never differ in the app: the index is of the workspace drawn. The test exists so the lookup can never
  /// quietly become "the index, then a search of the workspace", the cost this change removed.
  @Test func rowsMadeWithAnIndexDoNotSearchTheWorkspaceAsWell() throws {
    let blocks = [block("t1", "task", ["taskId": .string("k1")], text: "one")]
    let without = try makeWorkspace(tasks: [])
    let with = try makeWorkspace(tasks: [taskJSON("k1", status: "open")])
    let rows = BlockRows.rows(for: blocks, in: with, index: TodoIndex(without))
    #expect(rows.map(\.kind) == [.todo(taskId: "k1", status: nil, paused: false, facts: nil)])
  }

  /// Today's page holding a plan row of a to-do due tomorrow, in the workspace it is drawn from.
  private func dayDueTomorrow() throws -> (page: Page, workspace: Workspace) {
    let row = block("b1", "task", ["taskId": .string("k1"), "role": .string("plan"), "planDate": .string("2026-11-26")], text: "one")
    let page = try makePage([row], id: "day:2026-11-26", date: "2026-11-26", type: "daily")
    let task: JSONValue = .object([
      "id": .string("k1"), "title": .string("one"), "status": .string("open"), "paused": .bool(false),
      "deadlineOn": .string("2026-11-27"),
    ])
    return (page, try makeWorkspace(pages: [page], tasks: [task]))
  }

  @Test func a_to_do_row_carries_its_facts() throws {
    let (page, workspace) = try dayDueTomorrow()
    let today = try #require(LocalDate("2026-11-26"))
    let rows = BlockRows.rows(for: page, in: workspace, today: today)
    guard case .todo(let taskId, let status, let paused, let facts) = try #require(rows.first).kind else {
      Issue.record("not a to-do row")
      return
    }
    #expect(taskId == "k1")
    #expect(status == .open)
    #expect(paused == false)
    let expected = RowFacts.of(
      row: try #require(Document.blocks(page.document).first), pageDate: page.date, in: workspace,
      index: TodoIndex(workspace), today: today)
    #expect(facts == expected)
    #expect(facts?.marks == [.dateTag("Due tomorrow", passed: false)])
  }

  @Test func without_today_a_row_has_no_facts() throws {
    let (page, workspace) = try dayDueTomorrow()
    #expect(
      BlockRows.rows(for: page, in: workspace, today: nil).map(\.kind) == [
        .todo(taskId: "k1", status: .open, paused: false, facts: nil)
      ])
    // A text row has none either way.
    let text = try makePage([block("p", "paragraph", text: "x")], id: "day:2026-11-26", date: "2026-11-26", type: "daily")
    #expect(BlockRows.rows(for: text, in: workspace, today: LocalDate("2026-11-26")).map(\.kind) == [.text(style: .paragraph)])
  }

  @Test func a_row_can_be_ticked_only_when_open_or_done() throws {
    let blocks = ["o", "d", "c", "w", "gone"].map { block("b-\($0)", "task", ["taskId": .string($0)], text: $0) }
    let workspace = try makeWorkspace(tasks: [
      taskJSON("o", status: "open"), taskJSON("d", status: "done"), taskJSON("c", status: "cancelled"),
      taskJSON("w", status: "waiting"),
    ])
    let rows = BlockRows.rows(for: try makePage(blocks + [block("p", "paragraph", text: "x")]), in: workspace)
    #expect(rows.map(\.canBeTicked) == [true, true, false, false, false, false])
  }

  @Test func aToDoRowIgnoresAStatusWrittenOnTheBlock() throws {
    let blocks = [block("t", "task", ["taskId": .string("k"), "checked": .bool(true), "status": .string("done")])]
    let rows = BlockRows.rows(for: try makePage(blocks), in: try makeWorkspace(tasks: [taskJSON("k", status: "open")]))
    #expect(rows.map(\.kind) == [.todo(taskId: "k", status: .open, paused: false, facts: nil)])
  }

  @Test(arguments: [
    ("database", "Database"), ("pageLink", "Page"), ("image", "Image"), ("file", "File"),
    ("button", "Button"), ("smartNote", "Smart note"), ("syncedBlock", "Synced block"),
    ("table", "Table"), ("codeBlock", "Code"), ("somethingNew", "Block"), ("", "Block"),
  ])
  func aPlaceholderIsNamed(type: String, name: String) throws {
    let rows = BlockRows.rows(
      for: try makePage([block("x", type, children: [block("y", "paragraph", text: "hidden")])]),
      in: try makeWorkspace())
    #expect(rows.map(\.kind) == [.placeholder(name: name)])
    #expect(rows.map(\.id) == ["x"])
  }

  @Test(arguments: [(0, 2), (4, 2), (-1, 2), (1, 1), (2, 2), (3, 3)])
  func aHeadingLevelOutsideOneToThreeReadsAsTwo(level: Int, expected: Int) throws {
    let rows = BlockRows.rows(
      for: try makePage([block("h", "heading", ["level": .number(String(level))], text: "H")]),
      in: try makeWorkspace())
    #expect(rows.map(\.kind) == [.text(style: .heading(level: expected))])
  }

  @Test func aHeadingWithoutAnIntegerLevelReadsAsTwo() throws {
    let blocks = [
      block("a", "heading", text: "A"), block("b", "heading", ["level": .string("1")], text: "B"),
      block("c", "heading", ["level": .number("1.5")], text: "C"),
    ]
    let rows = BlockRows.rows(for: try makePage(blocks), in: try makeWorkspace())
    #expect(rows.map(\.kind) == Array(repeating: .text(style: .heading(level: 2)), count: 3))
  }

  @Test func aRepeatedIdGetsADerivedIdInDocumentOrder() throws {
    let blocks = [
      block("a", "paragraph", text: "1"), block("a", "paragraph", text: "2", children: [
        block("a", "paragraph", text: "3")
      ]),
      block("b", "paragraph", text: "4"), block("a", "bulletListItem", text: "5"),
    ]
    let rows = BlockRows.rows(for: try makePage(blocks), in: try makeWorkspace())
    #expect(rows.map(\.id) == ["a", "a#2", "a#3", "b", "a#4"])
    #expect(Set(rows.map(\.id)).count == rows.count)
  }

  @Test func aDerivedIdNeverTakesAnIdTheDocumentHolds() throws {
    let blocks = [block("a", "paragraph"), block("a", "paragraph"), block("a#2", "paragraph")]
    let rows = BlockRows.rows(for: try makePage(blocks), in: try makeWorkspace())
    #expect(rows.count == 3)
    #expect(Set(rows.map(\.id)).count == 3)
    #expect(rows[0].id == "a")
    #expect(rows[2].id == "a#2")
  }

  @Test func aDocumentThatDoesNotParseHasNoRows() throws {
    let page = try #require(
      Page(.object([
        "id": .string("p"), "type": .string("document"), "date": .null, "title": .string("x"),
        "document": .string("{not json"),
      ])))
    #expect(BlockRows.rows(for: page, in: try makeWorkspace()).isEmpty)
  }

  @Test func aTwoThousandBlockDocumentNestedFiftyDeepIsFast() throws {
    func chain(_ prefix: String, depth: Int) -> Block {
      var node = block("\(prefix)-\(depth - 1)", "bulletListItem", text: "x")
      for level in stride(from: depth - 2, through: 0, by: -1) {
        node = block("\(prefix)-\(level)", "bulletListItem", text: "x", children: [node])
      }
      return node
    }
    let blocks = (0..<40).map { chain("c\($0)", depth: 50) }
    let page = try makePage(blocks)
    let workspace = try makeWorkspace()
    let clock = ContinuousClock()
    var rows: [BlockRow] = []
    // The best of three: CI's simulator once held one walk for 2.4 seconds against its usual 0.06, a stall a single
    // measure takes for slowness.
    let elapsed = (0..<3).map { _ in clock.measure { rows = BlockRows.rows(for: page, in: workspace) } }.min()!
    print("rows for 2,000 blocks nested 50 deep: \(elapsed)")
    #expect(rows.count == 2000)
    #expect(rows.map(\.depth).max() == 49)
    #expect(Set(rows.map(\.id)).count == 2000)
    #expect(elapsed < .seconds(1))
  }
}
