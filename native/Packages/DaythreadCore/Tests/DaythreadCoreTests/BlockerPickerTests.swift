import Testing

@testable import DaythreadCore

/// The blocker picker's reading: what it offers, what is ticked, and why an option would close a loop
/// (`blockerPicker`, `loopReason` in `task-links.ts:62-79`).
@Suite struct BlockerPickerTests {
  private static func deleted(_ id: String, title: String) -> JSONValue {
    .object(["id": .string(id), "title": .string(title)])
  }

  /// Every to-do of `ids` with a row on one live day page, the links in the order given.
  private static func world(
    _ ids: [String], links: [(blocked: String, blocker: String)], deletedTasks: [JSONValue] = []
  ) throws -> Workspace {
    try TestWorkspace.make(
      pages: [TestWorkspace.day("2026-11-26", rows: ids.map { TestWorkspace.row($0) })],
      tasks: ids.map { TestWorkspace.task($0, title: "To-do \($0)") },
      rest: [
        ("links", .array(links.map { TestWorkspace.link(blocked: $0.blocked, blocker: $0.blocker) })),
        ("deletedTasks", .array(deletedTasks)),
      ])
  }

  private static func reading(of taskId: String, in workspace: Workspace) throws -> BlockerPicker.Value {
    try #require(BlockerPicker.Value.of(taskId: taskId, in: workspace, index: TodoIndex(workspace)))
  }

  private static func why(of optionId: String, in shown: BlockerPicker.Value) throws -> String? {
    try #require(shown.options.first { $0.taskId == optionId }, "option \(optionId)").why
  }

  @Test func the_picker_has_thirteen_shared_cases() throws {
    #expect(try Fixtures.cases("blockers/picker.json").count == 13)
  }

  @Test(arguments: try Fixtures.blockerPickerNames())
  func the_picker_reads_every_shared_case(_ name: String) throws {
    let entry = try #require(try Fixtures.cases("blockers/picker.json").first { $0["name"]?.stringValue == name })
    let workspace = try Fixtures.workspace(of: entry, name)
    let taskId = try #require(entry["taskId"]?.stringValue)
    let shown = try Self.reading(of: taskId, in: workspace)
    #expect(shown.taskId == taskId)
    #expect(shown.title == entry["title"]?.stringValue)
    #expect(shown.label == entry["label"]?.stringValue)
    #expect(shown.linked == (entry["linked"]?.arrayValue ?? []).compactMap(\.stringValue))
    // `two-to-dos-of-one-id`: the app lists the first of an id only (`app`); the web lists both (`options`).
    let wanted = try #require((entry["app"] ?? entry["options"])?.arrayValue).compactMap(\.objectValue)
    #expect(shown.options.map(\.taskId) == wanted.compactMap { $0["taskId"]?.stringValue })
    #expect(shown.options.map(\.words) == wanted.compactMap { $0["words"]?.stringValue })
    #expect(shown.options.map(\.why) == wanted.map { $0["why"]?.stringValue })
    #expect(shown.options.map(\.key) == shown.options.map { BlockerPicker.key($0.words) })
  }

  @Test func a_to_do_gone_has_no_picker() throws {
    let workspace = try Self.world(["a"], links: [])
    #expect(BlockerPicker.Value.of(taskId: "gone", in: workspace, index: TodoIndex(workspace)) == nil)
  }

  @Test func a_cycle_away_from_the_to_do_ends_the_walk() throws {
    let links = [(blocked: "a", blocker: "b"), (blocked: "b", blocker: "c"), (blocked: "c", blocker: "a")]
    let workspace = try Self.world(["a", "b", "c", "t"], links: links)
    var walked = 0
    let shown = try #require(
      BlockerPicker.of(taskId: "t", in: workspace, index: TodoIndex(workspace), walked: &walked))
    #expect(shown.options.map(\.taskId) == ["a", "b", "c"])
    #expect(shown.options.allSatisfy { $0.why == nil })
    #expect(walked <= links.count * 2)
  }

  /// `loopThrough` walks breadth first from the option along what blocks it, by link order: the first path it finds
  /// to the to-do is the one `loopReason` names a deleted to-do from.
  @Test func the_first_breadth_first_path_names_the_deleted_to_do() throws {
    let grout = Self.deleted("g", title: " Grout ")
    let direct = try Self.world(
      ["t", "x"], links: [(blocked: "x", blocker: "t"), (blocked: "x", blocker: "g"), (blocked: "g", blocker: "t")],
      deletedTasks: [grout])
    #expect(try Self.why(of: "x", in: Self.reading(of: "t", in: direct)) == "Waits on this one")

    let through = try Self.world(
      ["t", "x"], links: [(blocked: "g", blocker: "t"), (blocked: "x", blocker: "g")], deletedTasks: [grout])
    #expect(
      try Self.why(of: "x", in: Self.reading(of: "t", in: through)) == "Would make a loop through Grout (deleted)")

    // Two paths of one length: the one through the blocker linked first is found first.
    let liveFirst = try Self.world(
      ["t", "x", "k"],
      links: [
        (blocked: "x", blocker: "k"), (blocked: "x", blocker: "g"), (blocked: "k", blocker: "t"),
        (blocked: "g", blocker: "t"),
      ], deletedTasks: [grout])
    #expect(try Self.why(of: "x", in: Self.reading(of: "t", in: liveFirst)) == "Waits on this one")
    let deletedFirst = try Self.world(
      ["t", "x", "k"],
      links: [
        (blocked: "x", blocker: "g"), (blocked: "x", blocker: "k"), (blocked: "k", blocker: "t"),
        (blocked: "g", blocker: "t"),
      ], deletedTasks: [grout])
    #expect(
      try Self.why(of: "x", in: Self.reading(of: "t", in: deletedFirst))
        == "Would make a loop through Grout (deleted)")
  }

  /// `gone` is `find(Boolean)` over the path: an id that is no to-do and in no `deletedTasks` maps to `undefined` and
  /// is passed over.
  @Test func an_id_in_neither_list_is_passed_over() throws {
    let workspace = try Self.world(
      ["t", "x"], links: [(blocked: "x", blocker: "ghost"), (blocked: "ghost", blocker: "t")])
    #expect(try Self.why(of: "x", in: Self.reading(of: "t", in: workspace)) == "Waits on this one")
  }

  @Test func a_blank_deleted_title_reads_a_to_do() throws {
    let workspace = try Self.world(
      ["hs", "ot"], links: [(blocked: "mw", blocker: "hs"), (blocked: "ot", blocker: "mw")],
      deletedTasks: [Self.deleted("mw", title: "   ")])
    #expect(
      try Self.why(of: "ot", in: Self.reading(of: "hs", in: workspace))
        == "Would make a loop through a to-do (deleted)")
  }

  @Test func ids_are_compared_by_code_units() throws {
    let composed = "\u{E9}"
    let decomposed = "e\u{301}"
    let workspace = try Self.world(["t", composed, decomposed], links: [])
    let shown = try Self.reading(of: "t", in: workspace)
    #expect(shown.options.map { Array($0.taskId.utf16) } == [Array(composed.utf16), Array(decomposed.utf16)])

    let made = try #require(BlockerPicker.change(linked: [composed], picked: [decomposed]))
    #expect(made.add.map { Array($0.utf16) } == [Array(decomposed.utf16)])
    #expect(made.remove.map { Array($0.utf16) } == [Array(composed.utf16)])

    var picks = BlockerPicker.Picks()
    picks.toggle(composed, linked: [])
    #expect(picks.isPicked(composed, linked: []))
    #expect(!picks.isPicked(decomposed, linked: []))
    #expect(picks.picked(linked: []).map { Array($0.utf16) } == [Array(composed.utf16)])
  }

  @Test func the_same_option_ids_are_compared_in_order_by_code_units() throws {
    let composed = "\u{E9}"
    let decomposed = "e\u{301}"
    let first = try Self.reading(of: "t", in: Self.world(["t", "a", composed], links: []))
    let renamed = try Self.reading(
      of: "t",
      in: TestWorkspace.make(
        pages: [TestWorkspace.day("2026-11-26", rows: ["t", "a", composed].map { TestWorkspace.row($0) })],
        tasks: [TestWorkspace.task("t"), TestWorkspace.task("a", title: "Renamed"), TestWorkspace.task(composed)]))
    let otherForm = try Self.reading(of: "t", in: Self.world(["t", "a", decomposed], links: []))
    let reordered = try Self.reading(of: "t", in: Self.world(["t", composed, "a"], links: []))
    #expect(first.sameOptionIds(as: renamed))
    #expect(!first.sameOptionIds(as: otherForm))
    #expect(!first.sameOptionIds(as: reordered))
  }

  @Test func picks_keep_his_ticks_apart_from_the_links() {
    var picks = BlockerPicker.Picks()
    picks.toggle("b", linked: ["a"])
    #expect(picks.picked(linked: ["a"]) == ["a", "b"])
    picks.toggle("a", linked: ["a"])
    #expect(picks.picked(linked: ["a"]) == ["b"])
    #expect(picks.change(linked: ["a"]) == BlockerPicker.Change(add: ["b"], remove: ["a"]))

    // A link made elsewhere while it is open is kept: he never touched `c`.
    #expect(picks.picked(linked: ["a", "c"]) == ["c", "b"])
    #expect(picks.change(linked: ["a", "c"]) == BlockerPicker.Change(add: ["b"], remove: ["a"]))

    picks.toggle("b", linked: ["a", "c"])
    picks.toggle("a", linked: ["a", "c"])
    #expect(picks.change(linked: ["a", "c"]) == nil)
    #expect(picks == BlockerPicker.Picks())
  }

  /// The links change under his ticks (another device): a tap still turns the check over.
  @Test func a_tap_turns_the_check_over_after_the_links_change_under_it() {
    var picks = BlockerPicker.Picks()
    picks.toggle("b", linked: [])
    // `b` linked elsewhere while it was ticked here: unticking it takes it off.
    picks.toggle("b", linked: ["b"])
    #expect(!picks.isPicked("b", linked: ["b"]))
    #expect(picks.change(linked: ["b"]) == BlockerPicker.Change(add: [], remove: ["b"]))

    var unticked = BlockerPicker.Picks()
    unticked.toggle("a", linked: ["a"])
    // `a` taken off elsewhere while it was unticked here: ticking it adds it.
    unticked.toggle("a", linked: [])
    #expect(unticked.isPicked("a", linked: []))
    #expect(unticked.change(linked: []) == BlockerPicker.Change(add: ["a"], remove: []))
  }

  @Test func the_label_counts_the_linked() {
    #expect(BlockerPicker.label(linkedCount: 0) == "Blocked by…")
    #expect(BlockerPicker.label(linkedCount: 1) == "Blocked by 1…")
    #expect(BlockerPicker.label(linkedCount: 2) == "Blocked by 2…")
  }

  @Test func a_blank_title_reads_untitled() throws {
    let workspace = try TestWorkspace.make(
      pages: [TestWorkspace.day("2026-11-26", rows: [TestWorkspace.row("t")])],
      tasks: [TestWorkspace.task("t", title: " \u{FEFF} ")])
    let shown = try Self.reading(of: "t", in: workspace)
    #expect(shown.words == " \u{FEFF} ")
    #expect(shown.title == BlockerPicker.untitled)
  }
}
