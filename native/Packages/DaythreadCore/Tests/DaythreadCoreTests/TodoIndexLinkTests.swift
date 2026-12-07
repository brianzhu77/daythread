import Testing

@testable import DaythreadCore

/// The links the index keeps beside the blockers in force: what the picker ticks and the menu counts.
@Suite struct TodoIndexLinkTests {
  /// The web's `linkedBlockers` (`blockers-view.ts:21`): `blockersOf` mapped through `ws.tasks.find`, so a link to a
  /// done to-do is linked though not in force, and a link to an id no to-do has is no entry.
  @Test func linked_blockers_are_every_link_to_a_to_do_in_link_order() throws {
    let rows = [TestWorkspace.row("t"), TestWorkspace.row("done1"), TestWorkspace.row("live2")]
    let workspace = try TestWorkspace.make(
      pages: [TestWorkspace.day("2026-11-26", rows: rows)],
      tasks: [TestWorkspace.task("t"), TestWorkspace.task("done1", status: "done"), TestWorkspace.task("live2")],
      rest: [
        (
          "links",
          .array([
            TestWorkspace.link(blocked: "t", blocker: "done1"),
            TestWorkspace.link(blocked: "t", blocker: "gone"),
            TestWorkspace.link(blocked: "t", blocker: "live2"),
          ])
        )
      ])
    let index = TodoIndex(workspace)
    #expect(index.linkedBlockers(of: "t") == ["done1", "live2"])
    #expect(index.blockers(of: "t").map(\.id) == ["live2"])
    #expect(index.links.map(\.blocker) == ["done1", "gone", "live2"])
  }

  @Test func a_link_whose_to_do_is_not_live_is_still_linked() throws {
    let workspace = try TestWorkspace.make(
      pages: [TestWorkspace.day("2026-11-26", rows: [TestWorkspace.row("b")])],
      tasks: [TestWorkspace.task("t"), TestWorkspace.task("b")],
      rest: [("links", .array([TestWorkspace.link(blocked: "t", blocker: "b")]))])
    let index = TodoIndex(workspace)
    #expect(index.linkedBlockers(of: "t") == ["b"])
    #expect(index.isLive("t") == false)
    #expect(index.isLive("b") == true)
    #expect(index.blockers(of: "t").isEmpty)
  }
}
