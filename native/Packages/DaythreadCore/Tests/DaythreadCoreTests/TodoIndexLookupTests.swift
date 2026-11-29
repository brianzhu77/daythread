import Testing

@testable import DaythreadCore

/// `TodoIndex.task(_:)`: a to-do by its id, as `Workspace.task(_:)` finds it, without a search from the first.
@Suite struct TodoIndexLookupTests {
  @Test func a_to_do_is_found_by_its_id() throws {
    let workspace = try TestWorkspace.make(tasks: [TestWorkspace.task("a"), TestWorkspace.task("b", status: "done")])
    let index = TodoIndex(workspace)
    #expect(index.task("b")?.status == .done)
    #expect(index.task("a")?.id == "a")
  }

  @Test func an_id_no_to_do_has_is_nil() throws {
    let index = TodoIndex(try TestWorkspace.make(tasks: [TestWorkspace.task("a")]))
    #expect(index.task("z") == nil)
    #expect(index.task("") == nil)
  }

  @Test func of_two_to_dos_with_one_id_the_first_is_found() throws {
    let workspace = try TestWorkspace.make(tasks: [
      TestWorkspace.task("dup", title: "first", status: "done"), TestWorkspace.task("dup", title: "second"),
    ])
    #expect(TodoIndex(workspace).task("dup")?.title == "first")
    #expect(TodoIndex(workspace).task("dup") == workspace.task("dup"))
  }

  @Test func ids_are_compared_by_code_units_not_by_canonical_equivalence() throws {
    // "é" as one scalar, and as "e" with a combining acute: one string to Swift, two ids to the web.
    let precomposed = "caf\u{00E9}"
    let decomposed = "cafe\u{0301}"
    #expect(precomposed == decomposed)
    let index = TodoIndex(try TestWorkspace.make(tasks: [TestWorkspace.task(precomposed)]))
    #expect(index.task(precomposed)?.id == precomposed)
    #expect(index.task(decomposed) == nil)
  }

  @Test func every_to_do_of_a_workspace_is_found_as_the_workspace_finds_it() throws {
    var tasks = (0..<200).map { TestWorkspace.task("t\($0)", status: $0 % 3 == 0 ? "done" : "open", paused: $0 % 5 == 0) }
    tasks.append(TestWorkspace.task("t7", title: "again", status: "cancelled"))
    let workspace = try TestWorkspace.make(tasks: tasks)
    let index = TodoIndex(workspace)
    for task in workspace.tasks { #expect(index.task(task.id) == workspace.task(task.id), "\(task.id)") }
    #expect(index.task("t200") == nil)
  }
}
