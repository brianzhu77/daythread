import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadEditor
@testable import DaythreadUI

/// Thursday, the day these tests run on, and the day after.
private let today = LocalDate("2026-11-26")!
private let tomorrow = LocalDate("2026-11-27")!

/// Noon UTC on Thursday, Nov 26 2026.
@MainActor
private func thursday() -> Clock {
  let clock = Clock()
  clock.date = Date(timeIntervalSince1970: 1_795_694_400)
  return clock
}

private func filler(_ prefix: String, _ count: Int) -> [String] {
  (1...count).map { line("\(prefix)\($0)", "Line \($0)") }
}

/// A blocked to-do and its blocker, by task id.
private typealias Link = (blocked: String, blocker: String)

/// `Sand the door` blocked by `Fix the door`; `Hang the shelf` by `Order tiles`, then `Measure the wall`.
private let allLinks: [Link] = [("sand", "fix"), ("hang", "tiles"), ("hang", "measure")]

/// Today's page: `Water the plants`, `Sand the door`, `Hang the shelf`, 20 lines, `Fix the door`, `Order tiles`, 40
/// lines. Tomorrow's: 20 lines, `Measure the wall` (unless `measureOnTomorrow` is false), 40 lines. A document
/// `Errands` holds `Grout`. Every line jumped to is below a third of the screen when its page is at its top, with 40
/// lines after it.
private func lineWorld(revision: Int = 1, links: [Link] = allLinks, measureOnTomorrow: Bool = true) throws
  -> Workspace
{
  let todayLines =
    [
      row("water", "water", "Water the plants"), row("sand", "sand", "Sand the door"),
      row("hang", "hang", "Hang the shelf"),
    ] + filler("a", 20) + [row("fix", "fix", "Fix the door"), row("tiles", "tiles", "Order tiles")] + filler("b", 40)
  let tomorrowLines =
    filler("c", 20) + (measureOnTomorrow ? [row("measure", "measure", "Measure the wall", on: tomorrow)] : [])
    + filler("d", 40)
  let errands: JSONValue = .object([
    "id": .string("errands"), "type": .string("document"), "title": .string("Errands"),
    "document": .string("[\(row("grout", "grout", "Grout", reference: true))]"),
  ])
  let base = try copy(
    revision: revision, pages: [page(today, todayLines), page(tomorrow, tomorrowLines), errands],
    tasks: [
      task("water", "Water the plants"), task("sand", "Sand the door"), task("hang", "Hang the shelf"),
      task("fix", "Fix the door"), task("tiles", "Order tiles"), task("measure", "Measure the wall"),
      task("grout", "Grout"),
    ])
  var object = try #require(base.json().objectValue)
  object["links"] = .array(
    links.map { link in
      .object([
        "blockedId": .string(link.blocked), "blockerId": .string(link.blocker),
        "createdAt": .string("2026-11-20T09:00:00.000Z"),
      ])
    })
  return try #require(Workspace(.object(object)))
}

/// §18.3, D66: a day row's `Blocked by` line opens its blocker's line, a third of the way down and tinted: at once on
/// the page shown, whether or not an action is out; on another day after its draw, and not while an action is out. A
/// line the row no longer shows, or one on no day's page, opens nothing; one gone by the jump says so.
@MainActor
@Suite(.serialized) struct DayLineTests {
  private func harness(world: Workspace? = nil, relay: StateRelay? = nil) async throws -> Harness {
    try await Harness(copy: try world ?? lineWorld(), clock: thursday(), sleep: neverEnding, relay: relay)
  }

  /// Lets the run loop turn, so the strip's height reaches the list, then lays the screen out.
  private func settled(_ day: RowScreen) async throws {
    day.drawn()
    try await turns()
    day.drawn()
  }

  private func list(_ day: RowScreen) throws -> UICollectionView { try #require(day.screen.list) }

  /// The row's `Blocked by` control.
  private func lineControl(_ day: RowScreen, _ words: String) throws -> UIButton {
    let shown = try #require(try day.cell(words) as? TodoBlockCell, "\(words) is not a to-do row")
    #expect(!shown.blockedControl.isHidden, "\(words) draws its line as a control")
    return shown.blockedControl
  }

  /// The item `title` of the row's `Blocked by` menu, as the menu holds it.
  private func lineMenuItem(_ day: RowScreen, _ words: String, _ title: String) throws -> UIAction {
    let control = try lineControl(day, words)
    #expect(control.showsMenuAsPrimaryAction)
    let items = (control.menu?.children ?? []).compactMap { $0 as? UIAction }
    return try #require(items.first { $0.title == title }, "no \(title) in \(items.map(\.title))")
  }

  // The jump's geometry, as `EventJumpTests` checks it.

  /// Where a jump puts a row's top: a third of the way down the list's frame under its top inset and above its bottom
  /// safe area.
  private func third(_ list: UICollectionView) -> CGFloat {
    let top = list.adjustedContentInset.top
    return top + (list.bounds.height - top - list.safeAreaInsets.bottom) / 3
  }

  /// The line's frame in the list's content as laid out now, without drawing the screen again.
  private func frame(of blockId: String, in editor: DocumentViewController, _ list: UICollectionView) throws -> CGRect {
    list.layoutIfNeeded()
    let index = try #require(editor.orderedItems.firstIndex(of: .line(blockId)), "\(blockId) is not listed")
    return try #require(list.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame)
  }

  /// The line a third of the way down the list and tinted, read without drawing the screen again.
  private func expectJumped(
    _ editor: DocumentViewController, _ list: UICollectionView, to blockId: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) throws {
    let rowFrame = try frame(of: blockId, in: editor, list)
    let top = rowFrame.minY - list.contentOffset.y
    #expect(abs(top - third(list)) <= 1, "\(blockId) at \(top), a third down is \(third(list))", sourceLocation: sourceLocation)
    let tint = try #require(editor.tintView, "nothing is tinted", sourceLocation: sourceLocation)
    #expect(
      abs(tint.frame.minY - rowFrame.minY) <= 1 && abs(tint.frame.height - rowFrame.height) <= 1,
      "the tint is over \(blockId)", sourceLocation: sourceLocation)
  }

  private func expectJumped(_ day: RowScreen, to blockId: String, sourceLocation: SourceLocation = #_sourceLocation)
    throws
  {
    try expectJumped(day.editor, try list(day), to: blockId, sourceLocation: sourceLocation)
  }

  private func atItsTop(_ day: RowScreen) throws -> Bool {
    let shownList = try list(day)
    return abs(shownList.contentOffset.y + shownList.adjustedContentInset.top) <= 0.5
  }

  /// Nothing opened: the day, the list's offset and its tint as they were, no jump waiting, no notice.
  private func expectNothingOpened(
    _ day: RowScreen, offset: CGPoint, sourceLocation: SourceLocation = #_sourceLocation
  ) throws {
    #expect(day.screen.date == today, sourceLocation: sourceLocation)
    #expect(day.screen.pendingJump == nil, sourceLocation: sourceLocation)
    #expect(try list(day).contentOffset == offset, "nothing scrolls", sourceLocation: sourceLocation)
    #expect(day.editor.tintView == nil, sourceLocation: sourceLocation)
    #expect(day.notice == nil, sourceLocation: sourceLocation)
  }

  /// Publishes `world` as the server's at its revision, and waits for the screen to draw it.
  private func publish(_ h: Harness, _ world: Workspace, drawnOn day: RowScreen) async throws {
    await h.engine.settled()
    await h.server.add([.workspace(.full(world, owner: "one"))])
    await h.model.refresh()
    try await soon { h.model.workspace?.revision == world.revision }
    try await settled(day)
  }

  /// A row action out: `Water the plants`' `Tomorrow`, its answer held at the server.
  private func actionHeld(_ h: Harness, _ day: RowScreen) async throws {
    await h.server.hold()
    try day.swipe("Water the plants", "Tomorrow")
    try await eventually { await h.server.waitingCalls > 0 }
    try #require(await h.server.waitingCalls > 0, "no row action waits at the server")
    #expect(h.model.actionIsOut)
  }

  /// Answers the held row action, its slot its own, and returns its operation id once its notice shows.
  @discardableResult
  private func answerHeld(_ h: Harness, _ day: RowScreen) async throws -> String {
    let operationId = try #require(await h.server.operationIds.last)
    await h.server.add([applied(try changes(from: 1, to: 2, undo: operationId))])
    await h.server.release()
    try await soon { day.notice != nil }
    return operationId
  }

  private let notFound = Notice(text: "Couldn't find that line", kind: .notFound, undoing: nil)

  // MARK: On the page shown

  @Test func open_line_on_the_page_shown_jumps_at_once() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(try day.marks("Sand the door") == "Blocked by Fix the door")
    #expect(try atItsTop(day))
    let reads = day.screen.factsReads
    let control = try lineControl(day, "Sand the door")
    let shownList = try list(day)

    control.sendActions(for: .primaryActionTriggered)

    // In the same turn: the jump taken, nothing drawn again.
    #expect(day.screen.pendingJump == nil, "taken at once")
    try expectJumped(day.editor, shownList, to: "fix")
    #expect(day.screen.date == today)
    day.drawn()
    #expect(day.screen.factsReads == reads, "the page shown is not opened again")
    try expectJumped(day, to: "fix")
    day.close()
  }

  @Test func open_line_on_the_page_shown_while_an_action_is_out_still_jumps() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    try await actionHeld(h, day)

    try lineControl(day, "Sand the door").sendActions(for: .primaryActionTriggered)
    #expect(day.screen.pendingJump == nil, "taken at once")
    try expectJumped(day, to: "fix")

    // The action's notice and its Undo still come.
    let operationId = try await answerHeld(h, day)
    #expect(day.notice?.undoing == operationId, "the notice offers Undo")
    #expect(day.screen.date == today)
    day.close()
  }

  // MARK: On another day

  @Test func open_line_on_another_day_opens_it_and_jumps_at_its_draw() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(try day.marks("Hang the shelf") == "Blocked by 2")
    let control = try lineControl(day, "Hang the shelf")
    #expect((control.menu?.children ?? []).map(\.title) == ["Order tiles", "Measure the wall"], "in link order")

    try lineMenuItem(day, "Hang the shelf", "Measure the wall").performWithSender(nil, target: nil)
    try await soon { day.screen.date == tomorrow && day.screen.pendingJump == nil }
    try expectJumped(day, to: "measure")
    day.close()
  }

  @Test func open_line_to_another_day_while_an_action_is_out_does_nothing() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let item = try lineMenuItem(day, "Hang the shelf", "Measure the wall")
    try await actionHeld(h, day)
    let offset = try list(day).contentOffset

    item.performWithSender(nil, target: nil)
    try await turns()
    try expectNothingOpened(day, offset: offset)

    // His notice and its Undo are not dropped by a day opened meanwhile.
    let operationId = try await answerHeld(h, day)
    #expect(day.notice?.undoing == operationId)
    #expect(day.screen.date == today)
    day.close()
  }

  // MARK: A line the row no longer offers

  @Test func a_line_no_longer_shown_by_the_row_does_nothing() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let fix = Blocker.Line(pageId: "day:2026-11-26", blockId: "fix", day: today)
    let measure = Blocker.Line(pageId: "day:2026-11-27", blockId: "measure", day: tomorrow)

    // `Sand the door` is no longer blocked; `Hang the shelf` only by `Order tiles`.
    try await publish(h, try lineWorld(revision: 2, links: [("hang", "tiles")]), drawnOn: day)
    #expect(try day.marks("Sand the door") == nil)
    #expect(try day.marks("Hang the shelf") == "Blocked by Order tiles")
    let offset = try list(day).contentOffset

    // The lines' old requests, as a control or a menu left from the reading before would send them.
    let request = try #require(day.editor.onLineRequested, "the day screen hears the rows' lines")
    request("sand", fix)
    request("hang", measure)
    try await turns()
    try expectNothingOpened(day, offset: offset)
    day.close()
  }

  /// The row draws a line on a document page as words (D56, as on Tasks) and never sends it; the screen's own guard is
  /// a backstop, pinned by sending the line through the editor's `onLineRequested` directly.
  @Test func a_line_on_no_days_page_does_nothing() async throws {
    let h = try await harness(world: try lineWorld(links: [("sand", "grout")]))
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(try day.marks("Sand the door") == "Blocked by Grout")
    let shown = try #require(try day.cell("Sand the door") as? TodoBlockCell)
    #expect(shown.blockedControl.isHidden, "the row draws the line as words")
    let offset = try list(day).contentOffset

    let editor = try #require(day.screen.children.compactMap { $0 as? DocumentViewController }.first)
    editor.onLineRequested?("sand", Blocker.Line(pageId: "errands", blockId: "grout", day: nil))
    try await turns()
    try expectNothingOpened(day, offset: offset)
    day.close()
  }

  @Test func a_line_while_a_sheet_is_coming_or_up_does_nothing() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let control = try lineControl(day, "Sand the door")
    let offset = try list(day).contentOffset

    // His words held in the store: the sheet waits for them (`sheetComing`).
    await h.store.holdPut()
    try day.type("!", atEndOf: "Line 1")
    try await eventually { await h.store.waitingPuts > 0 }
    try day.menu("Water the plants", "Repeat\u{2026}")
    #expect(day.screen.sheetComing)
    control.sendActions(for: .primaryActionTriggered)
    #expect(day.screen.pendingJump == nil)
    #expect(day.editor.tintView == nil)

    await h.store.releasePut()
    try await soon {
      guard let presented = day.screen.presentedViewController else { return false }
      return !presented.isBeingPresented && presented.viewIfLoaded?.window != nil
    }
    control.sendActions(for: .primaryActionTriggered)
    try await turns()
    #expect(day.screen.presentedViewController != nil, "the sheet stays up")
    try expectNothingOpened(day, offset: offset)
    day.close()
  }

  // MARK: A line gone by the jump

  @Test func a_line_gone_by_the_jump_says_couldnt_find_that_line() async throws {
    let relay = StateRelay()
    let h = try await harness(relay: relay)
    let day = try RowScreen(h.model)
    try await settled(day)
    let item = try lineMenuItem(day, "Hang the shelf", "Measure the wall")

    // The server's next state, with `Measure the wall`'s row gone from tomorrow's page, kept back from the model.
    relay.hold()
    await h.engine.settled()
    await h.server.add([.workspace(.full(try lineWorld(revision: 2, measureOnTomorrow: false), owner: "one"))])
    await h.model.refresh()
    try await soon { relay.kept.contains { $0.workspace?.revision == 2 } }
    #expect(h.model.workspace?.revision == 1)

    // The tap is checked against the state drawn (its line is there), then the model takes the state kept back, both
    // before the screen next draws: tomorrow opens on the state without the row. The day screen is out of its window
    // meanwhile, so no update pass can draw tomorrow between the two whatever order the main actor runs its jobs in
    // (one that did took the jump on the state with the row, and said nothing); back in it, its first draw takes the
    // jump.
    let navigation = try #require(day.screen.navigationController)
    navigation.pushViewController(UIViewController(), animated: false)
    try await soon { day.screen.viewIfLoaded?.window == nil }
    item.performWithSender(nil, target: nil)
    #expect(day.screen.pendingJump?.blockId == "measure", "the tap was refused")
    relay.release()
    try await soon { h.model.workspace?.revision == 2 }
    #expect(day.notice == nil, "said before tomorrow was drawn")
    navigation.popViewController(animated: false)

    try await soon { day.notice == notFound }
    #expect(day.notice == notFound)
    #expect(day.screen.date == tomorrow)
    #expect(day.screen.pendingJump == nil)
    #expect(day.editor.tintView == nil)
    #expect(h.model.workspace?.revision == 2)
    day.close()
  }

  // MARK: From Tasks

  @Test func open_line_from_tasks_still_waits_for_the_first_draw() async throws {
    let h = try await harness()
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    let tabBar = try #require(root.children.first as? AppTabBarController)
    let dayScreen = tabBar.dayScreen
    dayScreen.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    defer { window.isHidden = true }
    let editor = try #require(dayScreen.children.compactMap { $0 as? DocumentViewController }.first)

    // Tasks shown over today.
    tabBar.selectedTab = tabBar.tabs[1]
    try await soon {
      window.layoutIfNeeded()
      return dayScreen.viewIfLoaded?.window == nil && tabBar.tasksScreen.reader.readingsApplied >= 1
    }
    #expect(dayScreen.date == today)

    dayScreen.openLine("fix", on: today)
    #expect(dayScreen.pendingJump?.blockId == "fix", "not taken while the day screen is away")
    try await turns()
    #expect(dayScreen.pendingJump?.blockId == "fix", "still waiting")
    #expect(editor.tintView == nil)

    tabBar.selectedTab = tabBar.tabs.first
    var inWindowThen = false
    try await soon {
      guard dayScreen.pendingJump == nil else { return false }
      inWindowThen = dayScreen.viewIfLoaded?.window != nil
      return true
    }
    #expect(inWindowThen, "the jump was taken while the day screen was away")
    let dayList = try #require(dayScreen.list)
    try expectJumped(editor, dayList, to: "fix")
  }
}
