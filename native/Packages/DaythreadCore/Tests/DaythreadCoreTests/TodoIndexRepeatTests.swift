import Testing

@testable import DaythreadCore

@Suite struct TodoIndexRepeatTests {
  private static func day(_ text: String) throws -> LocalDate { try #require(LocalDate(text), "day: \(text)") }

  /// `TestWorkspace.repeatRecord` with an end and its fields changed or taken out.
  private static func record(
    id: String, every: String = "week", weekdays: JSONValue? = nil, until: JSONValue? = nil,
    changing changes: [(String, JSONValue?)] = []
  ) -> JSONValue {
    var object = TestWorkspace.repeatRecord(id: id, taskId: "bins", every: every, weekdays: weekdays).objectValue ?? [:]
    if let until { object["until"] = until }
    for (key, value) in changes { object[key] = value }
    return .object(object)
  }

  private static func index(_ records: [JSONValue]) throws -> TodoIndex {
    TodoIndex(
      try TestWorkspace.make(
        tasks: [TestWorkspace.task("bins", title: "Take out the bins")], rest: [("todoRepeats", .array(records))]))
  }

  @Test func the_record_is_read_whole() throws {
    let whole = Self.record(
      id: "r9", weekdays: .array([.number("1"), .number("4")]), until: .string("2027-01-31"),
      changing: [("slot", .string("2026-11-30")), ("start", .string("2026-11-23")), ("interval", .number("2"))])
    let found = try #require(try Self.index([whole]).todoRepeat(of: "bins"))
    #expect(found.id == "r9")
    #expect(found.taskId == "bins")
    #expect(found.slot == (try Self.day("2026-11-30")))
    #expect(found.start == (try Self.day("2026-11-23")))
    #expect(found.every == .week)
    #expect(found.interval == 2)
    #expect(found.weekdays == [1, 4])
    #expect(found.from == .schedule)
    #expect(found.until == (try Self.day("2027-01-31")))
    #expect(found.rule == RepeatRule(whole))
    #expect(try Self.index([whole]).repeatRule(of: "bins") == RepeatRule(whole))

    // `repeatsIn`'s Map: of two naming one open to-do, the later wins.
    let daily = Self.record(id: "a", every: "day"), monthly = Self.record(id: "b", every: "month")
    let later = try Self.index([daily, monthly])
    #expect(later.todoRepeat(of: "bins")?.id == "b")
    #expect(later.repeatRule(of: "bins")?.every == .month)
    // A later one whose rule does not read is not in force, and leaves the earlier.
    let unreadable = Self.record(id: "c", every: "decade")
    let kept = try Self.index([daily, unreadable])
    #expect(kept.todoRepeat(of: "bins")?.id == "a")
    #expect(kept.repeatRule(of: "bins")?.every == .day)
    // `id` absent reads as "", and a null end as none.
    let bare = try Self.index([Self.record(id: "x", until: .null, changing: [("id", nil)])])
    #expect(bare.todoRepeat(of: "bins")?.id == "")
    #expect(bare.todoRepeat(of: "bins")?.until == nil)
  }

  /// The web's `repeatsIn` keeps any record of an open to-do, so its mark and menu label stand on the rule alone; only
  /// the editor needs the record whole.
  @Test func a_record_whose_days_do_not_read_keeps_its_rule_and_has_no_whole_record() throws {
    let records = [
      Self.record(id: "a", changing: [("slot", nil)]),
      Self.record(id: "b", changing: [("start", nil)]),
      Self.record(id: "c", changing: [("slot", .string("2026-02-30"))]),
      Self.record(id: "d", changing: [("start", .number("20261126"))]),
      Self.record(id: "e", until: .string("someday")),
    ]
    for written in records {
      // The rule alone reads; the record does not.
      #expect(RepeatRule(written) != nil, "rule: \(written)")
      #expect(TodoRepeat(written) == nil, "record: \(written)")
      let built = try Self.index([written])
      #expect(built.todoRepeat(of: "bins") == nil, "todoRepeat: \(written)")
      #expect(built.repeatRule(of: "bins") == RepeatRule(written), "repeatRule: \(written)")
      // The editor shows Off for it: the design says nothing of a record it cannot walk.
      let shown = RepeatEditor.Value.of(
        taskId: "bins", index: built, today: try Self.day("2026-11-26"), weekStartsOnMonday: false)
      #expect(shown?.fields.every == nil, "editor: \(written)")
    }
    // A later record whose rule reads but whose days do not is the one in force: its rule, and no whole record.
    let both = try Self.index([Self.record(id: "x", every: "day"), Self.record(id: "y", changing: [("slot", nil)])])
    #expect(both.repeatRule(of: "bins")?.every == .week)
    #expect(both.todoRepeat(of: "bins") == nil)
  }

  /// `until: ""` is falsy on the web: no end.
  @Test func an_empty_end_is_no_end() throws {
    let written = Self.record(id: "r", until: .string(""))
    let found = try #require(TodoRepeat(written))
    #expect(found.until == nil)
    #expect(try Self.index([written]).todoRepeat(of: "bins")?.until == nil)
    #expect(RepeatEditor.Fields.of(found).ends == .never)
    var object = try #require(RepeatEditor.Rule(every: .week, interval: 1, from: .schedule, weekdays: nil, until: nil)
      .json.objectValue)
    object["until"] = .string("")
    #expect(RepeatEditor.Sent(.object(object)) == .rule(
      RepeatEditor.Rule(every: .week, interval: 1, from: .schedule, weekdays: nil, until: nil)))
  }

  /// `Page.isInTrash` at each of the index's three reads: an empty stamp is none (`Boolean(p.trashedAt)`).
  @Test func an_empty_trash_stamp_is_live_at_each_of_the_three_reads() throws {
    for (stamp, live) in [("", true), ("2026-11-20T09:00:00.000Z", false)] {
      // A template lends its rows' ancestors.
      let nested = TestWorkspace.row("p", role: "reference", children: [TestWorkspace.row("c", role: "reference")])
      let templated = try TestWorkspace.make(
        pages: [TestWorkspace.page("tpl", type: "template", trashedAt: stamp, document: Document.write([nested]))],
        tasks: [TestWorkspace.task("p"), TestWorkspace.task("c")])
      #expect(
        (TodoIndex(templated, ancestry: true).ancestry(of: "c")?.parents == ["p"]) == live, "template: \(stamp)")

      // A draft page is read.
      let drafted = try TestWorkspace.make(
        pages: [
          TestWorkspace.day("2026-11-26", rows: [TestWorkspace.row("t")]),
          TestWorkspace.draft(of: "day:2026-11-26", applied: ["t"], trashedAt: stamp),
        ],
        tasks: [TestWorkspace.task("t")])
      #expect((TodoIndex(drafted).dayDraft(of: "day:2026-11-26") != nil) == live, "draft: \(stamp)")

      // A page holds rows.
      let paged = try TestWorkspace.make(
        pages: [TestWorkspace.page("doc", trashedAt: stamp, document: Document.write([TestWorkspace.row("t")]))],
        tasks: [TestWorkspace.task("t")])
      #expect(TodoIndex(paged).rows(of: "t").isEmpty == !live, "rows: \(stamp)")
    }
  }
}
