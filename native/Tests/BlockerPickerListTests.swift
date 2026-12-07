import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

/// The Tasks world with exactly `pairs` as its links, `(blocked, blocker)` in order, each to-do's fields in `changing`
/// laid over its own.
private func linkedWorld(_ pairs: [(String, String)], changing: [String: JSONObject] = [:]) throws -> Workspace {
  var object = try #require(try TasksFixtures.workspace(changing: changing).json().objectValue)
  object["links"] = .array(
    pairs.map { pair in
      .object([
        "blockedId": .string(pair.0), "blockerId": .string(pair.1),
        "createdAt": .string("2026-11-20T09:00:00.000Z"),
      ])
    })
  return try #require(Workspace(.object(object)))
}

/// A world of its own: one day page holding a row of each to-do, `(id, title)`, in order.
private func listWorld(_ todos: [(id: String, title: String)]) throws -> Workspace {
  let rows: [Block] = todos.map { todo in
    Block(
      id: "row-\(todo.id)", type: "task",
      props: ["taskId": .string(todo.id), "role": .string("plan"), "planDate": .string("2026-11-26")],
      content: .array([.object(["type": .string("text"), "text": .string(todo.title), "styles": .object([:])])]),
      children: [])
  }
  let world: JSONObject = [
    "revision": .number("1"), "timezone": .string("UTC"),
    "pages": .array([
      .object([
        "id": .string("day:2026-11-26"), "type": .string("daily"), "date": .string("2026-11-26"),
        "title": .string(""), "document": .string(Document.write(rows)),
      ])
    ]),
    "tasks": .array(
      todos.map { todo in
        .object([
          "id": .string(todo.id), "title": .string(todo.title), "status": .string("open"), "paused": .bool(false),
          "deadlineOn": .null, "attentionOn": .null, "createdOn": .string("2026-11-20"), "version": .number("1"),
        ])
      }),
  ]
  return try #require(Workspace(.object(world)))
}

/// `count` to-dos, `Book 0`, `Pay 1`, `Book 2`, …: every other one holds an `o`.
private func manyTodos(_ count: Int) -> [(id: String, title: String)] {
  (0..<count).map { number in ("t\(number)", number % 2 == 0 ? "Book \(number)" : "Pay \(number)") }
}

/// The picker's reading of `taskId` in `world`, as the screen's reading makes it.
private func pickerReading(of taskId: String, in world: Workspace) throws -> BlockerPicker.Value {
  try #require(BlockerPicker.Value.of(taskId: taskId, in: world, index: TodoIndex(world, ancestry: true)))
}

/// The picker's list in a phone-wide window, its controller the root of a navigation controller, the window's
/// horizontal size class `sizeClass` when given.
@MainActor
private struct PickerScreen {
  let window: UIWindow
  let navigation: UINavigationController
  let controller: BlockerPickerViewController
  let model: BlockerPickerModel

  init(
    taskId: String = "bike", subtitle: String = "Fix the bike", sizeClass: UIUserInterfaceSizeClass? = nil
  ) throws {
    model = BlockerPickerModel(taskId: taskId, owner: "one")
    controller = BlockerPickerViewController(model: model, subtitle: subtitle)
    window = try testWindow(width: 402)
    if let sizeClass { window.traitOverrides.horizontalSizeClass = sizeClass }
    navigation = UINavigationController(rootViewController: controller)
    navigation.navigationBar.prefersLargeTitles = false
    window.rootViewController = navigation
    window.makeKeyAndVisible()
    window.layoutIfNeeded()
  }

  var search: UISearchController? { controller.navigationItem.searchController }
  var field: UISearchTextField? { search?.searchBar.searchTextField }

  /// What the list's data source answers.
  var itemCount: Int { controller.collectionView(controller.list, numberOfItemsInSection: 0) }

  /// The words of the options listed, in the list's order.
  var texts: [String] {
    guard let shown = model.value else { return [] }
    return model.matches.map { shown.options[$0].words }
  }

  /// The row listing `taskId`, among the matches.
  func row(of taskId: String) throws -> Int {
    let shown = try #require(model.value)
    return try #require(
      model.matches.firstIndex { shown.options[$0].taskId.utf16.elementsEqual(taskId.utf16) }, "no row of \(taskId)")
  }

  /// The cell drawn for `taskId`'s row, laid out.
  func cell(of taskId: String) throws -> UICollectionViewListCell {
    window.layoutIfNeeded()
    let path = IndexPath(item: try row(of: taskId), section: 0)
    return try #require(controller.list.cellForItem(at: path) as? UICollectionViewListCell, "no cell of \(taskId)")
  }

  func content(of taskId: String) throws -> UIListContentConfiguration {
    try #require(try cell(of: taskId).contentConfiguration as? UIListContentConfiguration)
  }

  /// A tap on the row as UIKit hands it: selected only when the list lets it be.
  func tap(_ taskId: String) throws {
    let path = IndexPath(item: try row(of: taskId), section: 0)
    let list = controller.list
    guard controller.collectionView(list, shouldHighlightItemAt: path),
      controller.collectionView(list, shouldSelectItemAt: path)
    else { return }
    list.selectItem(at: path, animated: false, scrollPosition: [])
    controller.collectionView(list, didSelectItemAt: path)
  }

  /// The search bar's text set to `text`, then handed to the controller as UIKit hands it.
  func type(_ text: String) throws {
    let searching = try #require(search)
    searching.searchBar.text = text
    controller.updateSearchResults(for: searching)
  }

  /// The search ended as its Cancel ends it. A hosted window draws no Cancel control (measured: no control labelled
  /// `Cancel`, `showsCancelButton` false, no bar delegate), so the search controller is made inactive, which clears the
  /// bar's text and hands it to `updateSearchResults`, as the Cancel does.
  func cancel() throws {
    try #require(search).isActive = false
  }

  /// The field focused in an active search.
  func focus() async throws {
    let searching = try #require(search)
    let searchField = try #require(field)
    searching.isActive = true
    searchField.becomeFirstResponder()
    try await soon { searching.isActive && searchField.isFirstResponder }
  }

  func close() {
    search?.isActive = false
    window.isHidden = true
  }
}

/// The blocker picker's list (`native-phase-1.md` §17.6): every option of the to-do in the workspace's order, his
/// ticks over the links, an unavailable one greyed with its reason, the query filtering the keys made with the reading,
/// and each reading applied under his query, his picks and his focus.
@MainActor
@Suite struct BlockerPickerListTests {
  @Test func the_title_subtitle_and_search_field_are_set() throws {
    let screen = try PickerScreen()
    let item = screen.controller.navigationItem
    #expect(screen.controller.title == "Blocked by")
    #expect(item.subtitle == "Fix the bike")
    let searching = try #require(screen.search)
    #expect(item.preferredSearchBarPlacement == .stacked)
    #expect(item.hidesSearchBarWhenScrolling == false)
    #expect(searching.obscuresBackgroundDuringPresentation == false)
    #expect(searching.hidesNavigationBarDuringPresentation == false)
    #expect(searching.searchBar.placeholder == "Search")
    #expect(screen.field?.accessibilityLabel == "Search Blocked by")
    let bar = try #require(item.rightBarButtonItem)
    #expect(bar.title == "Done")
    #expect(bar.style == .plain)
    #expect(screen.controller.preferredContentSize == CGSize(width: 320, height: 480))
    screen.close()

    let blank = try pickerReading(of: "bike", in: try linkedWorld([], changing: ["bike": ["title": .string("  ")]]))
    #expect(blank.title == "Untitled")
    let untitled = try PickerScreen(subtitle: blank.title)
    untitled.controller.show(blank)
    #expect(untitled.controller.navigationItem.subtitle == "Untitled")
    untitled.close()
  }

  @Test func it_opens_empty_then_lists_every_option_in_order() throws {
    let screen = try PickerScreen()
    #expect(screen.itemCount == 0)
    #expect(screen.controller.contentUnavailableConfiguration == nil)

    screen.controller.show(try pickerReading(of: "bike", in: try linkedWorld([("bike", "pack"), ("read", "bike")])))
    // `plants` and `passport` have no row on a live page: never offered; `bike` is the to-do itself.
    #expect(
      screen.texts == [
        "Pack the bag", "Buy sunscreen", "Call the bank", "Take out the bins", "Water the ferns", "Read a chapter",
        "Clean the garage", "Sort the boxes", "Book the flights", "Choose seats", "Paint the fence", "Buy paint",
      ])
    #expect(screen.itemCount == screen.texts.count)
    #expect(screen.controller.contentUnavailableConfiguration == nil)

    let packCell = try screen.cell(of: "pack")
    #expect(packCell.accessories.count == 1, "the checkmark")
    #expect(packCell.accessibilityTraits.contains(.selected))
    let bankCell = try screen.cell(of: "bank")
    #expect(bankCell.accessories.isEmpty)
    #expect(!bankCell.accessibilityTraits.contains(.selected))

    let readContent = try screen.content(of: "read")
    #expect(readContent.text == "Read a chapter")
    #expect(readContent.secondaryText == "Waits on this one")
    #expect(readContent.textProperties.color == .tertiaryLabel)
    #expect(readContent.secondaryTextProperties.color == .tertiaryLabel)
    #expect(try screen.content(of: "bank").textProperties.color != .tertiaryLabel)
    let readPath = IndexPath(item: try screen.row(of: "read"), section: 0)
    #expect(!screen.controller.collectionView(screen.controller.list, shouldHighlightItemAt: readPath))
    #expect(!screen.controller.collectionView(screen.controller.list, shouldSelectItemAt: readPath))
    screen.close()
  }

  @Test func nothing_offered_says_no_options_yet() throws {
    let lonely = try PickerScreen(taskId: "only", subtitle: "Only one")
    lonely.controller.show(try pickerReading(of: "only", in: try listWorld([("only", "Only one")])))
    #expect(lonely.itemCount == 0)
    let empty = try #require(lonely.controller.contentUnavailableConfiguration as? UIContentUnavailableConfiguration)
    #expect(empty.secondaryText == "No options yet")
    lonely.close()

    let screen = try PickerScreen()
    screen.controller.show(try pickerReading(of: "bike", in: try TasksFixtures.workspace()))
    try screen.type("zz")
    #expect(screen.itemCount == 0)
    #expect(screen.controller.contentUnavailableConfiguration == nil)
    screen.close()
  }

  @Test func a_tap_toggles_and_an_unavailable_row_does_nothing() throws {
    let screen = try PickerScreen()
    screen.controller.show(try pickerReading(of: "bike", in: try linkedWorld([("bike", "pack"), ("read", "bike")])))

    try screen.tap("bank")
    #expect(try screen.cell(of: "bank").accessories.count == 1)
    #expect(try screen.cell(of: "bank").accessibilityTraits.contains(.selected))
    #expect(screen.model.change == BlockerPicker.Change(add: ["bank"], remove: []))
    #expect(screen.controller.list.indexPathsForSelectedItems?.isEmpty ?? true, "deselected at once")

    let reconfigured = screen.model.reconfigures
    try screen.tap("read")
    #expect(screen.model.tap(try screen.row(of: "read")) == .nothing)
    #expect(screen.model.reconfigures == reconfigured)
    #expect(screen.model.change == BlockerPicker.Change(add: ["bank"], remove: []))

    try screen.tap("bank")
    #expect(try screen.cell(of: "bank").accessories.isEmpty)
    #expect(screen.model.change == nil)
    screen.close()
  }

  /// §17.6: unavailable is "would close a loop, not picked". A to-do he ticked that a later reading finds waiting on
  /// this one stays ticked, not dimmed and with no reason, and a tap unticks it; unticked, it is dimmed with its reason
  /// and takes no tap.
  @Test func a_picked_option_that_now_closes_a_loop_stays_available() throws {
    let screen = try PickerScreen()
    screen.controller.show(try pickerReading(of: "bike", in: try linkedWorld([])))
    try screen.tap("read")
    #expect(screen.model.change == BlockerPicker.Change(add: ["read"], remove: []))

    screen.controller.show(try pickerReading(of: "bike", in: try linkedWorld([("read", "bike")])))
    let readCell = try screen.cell(of: "read")
    let ticked = try screen.content(of: "read")
    #expect(readCell.accessories.count == 1, "still ticked")
    #expect(ticked.secondaryText == nil, "no reason while picked")
    #expect(ticked.textProperties.color != .tertiaryLabel, "not dimmed while picked")
    let readPath = IndexPath(item: try screen.row(of: "read"), section: 0)
    #expect(screen.controller.collectionView(screen.controller.list, shouldSelectItemAt: readPath))

    try screen.tap("read")
    #expect(screen.model.change == nil, "the tick taken back")
    let unticked = try screen.content(of: "read")
    #expect(try screen.cell(of: "read").accessories.isEmpty)
    #expect(unticked.secondaryText == "Waits on this one")
    #expect(unticked.textProperties.color == .tertiaryLabel)
    #expect(!screen.controller.collectionView(screen.controller.list, shouldSelectItemAt: readPath))
    let reconfigured = screen.model.reconfigures
    #expect(screen.model.tap(try screen.row(of: "read")) == .nothing)
    #expect(screen.model.reconfigures == reconfigured)
    #expect(screen.model.change == nil)
    screen.close()
  }

  @Test func a_keystroke_filters_and_reloads_once() throws {
    let screen = try PickerScreen()
    screen.controller.show(try pickerReading(of: "bike", in: try TasksFixtures.workspace()))
    let filtered = screen.model.filters
    let reloaded = screen.model.reloads

    try screen.type("pa")
    #expect(screen.model.filters == filtered + 1)
    #expect(screen.model.reloads == reloaded + 1)
    #expect(screen.model.query == "pa")
    #expect(screen.texts == ["Pack the bag", "Paint the fence", "Buy paint"])
    #expect(screen.itemCount == 3)
    screen.close()
  }

  @Test func the_query_shown_handed_again_filters_nothing() async throws {
    let screen = try PickerScreen()
    screen.controller.show(try pickerReading(of: "bike", in: try TasksFixtures.workspace()))
    try screen.type("pa")
    let filtered = screen.model.filters
    let reloaded = screen.model.reloads
    let searching = try #require(screen.search)

    // On focus the search controller hands its text back unchanged; so it does on Cancel with nothing typed.
    searching.isActive = true
    try await soon { searching.isActive }
    screen.controller.updateSearchResults(for: searching)
    #expect(screen.model.filters == filtered)
    #expect(screen.model.reloads == reloaded)
    #expect(screen.model.search("pa") == .nothing)
    #expect(screen.texts == ["Pack the bag", "Paint the fence", "Buy paint"])
    screen.close()
  }

  @Test func a_reading_with_one_title_changed_reconfigures_the_visible_row_only() throws {
    let before = try pickerReading(of: "bike", in: try TasksFixtures.workspace())
    let after = try pickerReading(
      of: "bike", in: try TasksFixtures.workspace(changing: ["pack": ["title": .string("Pack the bags")]]))
    let alone = BlockerPickerModel(taskId: "bike", owner: "one")
    #expect(alone.show(before) == .reload)
    #expect(alone.show(after) == .reconfigure(["pack"]))
    #expect(alone.show(after) == .nothing)

    let screen = try PickerScreen()
    screen.controller.show(before)
    let reloaded = screen.model.reloads
    let reconfigured = screen.model.reconfigures
    screen.controller.show(after)
    #expect(screen.model.reloads == reloaded)
    #expect(screen.model.reconfigures == reconfigured + 1)
    #expect(try screen.content(of: "pack").text == "Pack the bags")
    screen.close()
  }

  @Test func a_reading_applied_mid_search_keeps_the_query_its_text_and_focus_and_clamps_the_offset() async throws {
    let todos = manyTodos(80)
    let screen = try PickerScreen(taskId: "t0", subtitle: "Book 0")
    screen.controller.show(try pickerReading(of: "t0", in: try listWorld(todos)))
    let searching = try #require(screen.search)
    let searchField = try #require(screen.field)
    searching.isActive = true
    searchField.becomeFirstResponder()
    try await soon { searchField.isFirstResponder }
    try screen.type("o")
    try screen.tap("t2")
    #expect(screen.model.change == BlockerPicker.Change(add: ["t2"], remove: []))

    let shownList = screen.controller.list
    screen.window.layoutIfNeeded()
    let lowest = shownList.contentSize.height + shownList.adjustedContentInset.bottom - shownList.bounds.height
    #expect(lowest > 0, "the list scrolls")
    shownList.contentOffset = CGPoint(x: 0, y: lowest)
    screen.window.layoutIfNeeded()

    let half = try pickerReading(of: "t0", in: try listWorld(Array(todos.prefix(40))))
    screen.controller.show(half)
    screen.window.layoutIfNeeded()

    #expect(searchField.text == "o")
    #expect(searchField.isFirstResponder)
    #expect(screen.model.query == "o")
    #expect(screen.texts == half.options.map(\.words).filter { $0.contains("o") })
    #expect(screen.texts.count == 19, "Book 2 to Book 38")
    let top = -shownList.adjustedContentInset.top
    let newLowest = shownList.contentSize.height + shownList.adjustedContentInset.bottom - shownList.bounds.height
    #expect(newLowest < lowest, "the list is shorter")
    #expect(shownList.contentOffset.y <= max(top, newLowest) + 0.5, "clamped")
    #expect(shownList.contentOffset.y >= top - 0.5, "not above the top")
    #expect(screen.model.change == BlockerPicker.Change(add: ["t2"], remove: []), "his pick kept")
    #expect(try screen.cell(of: "t2").accessories.count == 1)
    screen.close()
  }

  @Test func a_link_made_elsewhere_while_it_is_open_is_kept() throws {
    let screen = try PickerScreen()
    screen.controller.show(try pickerReading(of: "bike", in: try linkedWorld([("bike", "pack")])))
    try screen.tap("bank")
    screen.controller.show(try pickerReading(of: "bike", in: try linkedWorld([("bike", "pack"), ("bike", "flights")])))
    #expect(screen.model.change == BlockerPicker.Change(add: ["bank"], remove: []))
    #expect(try screen.cell(of: "flights").accessories.count == 1)
    screen.close()
  }

  @Test func a_reading_looks_up_the_checks_only_when_what_is_picked_changes() throws {
    let alone = BlockerPickerModel(taskId: "bike", owner: "one")
    _ = alone.show(try pickerReading(of: "bike", in: try linkedWorld([("bike", "pack")])))
    let looked = alone.pickLookups
    let retitled: [String: JSONObject] = ["bank": ["title": .string("Call the banks")]]
    #expect(
      alone.show(try pickerReading(of: "bike", in: try linkedWorld([("bike", "pack")], changing: retitled)))
        == .reconfigure(["bank"]))
    #expect(alone.pickLookups == looked, "no check changed: no id looked up")

    let relinked = try pickerReading(
      of: "bike", in: try linkedWorld([("bike", "pack"), ("bike", "flights")], changing: retitled))
    #expect(alone.show(relinked) == .reconfigure(["flights"]))
    #expect(alone.pickLookups - looked <= relinked.options.count, "one lookup a row at most")
  }

  @Test func an_offset_the_new_list_allows_is_kept_across_a_reload() throws {
    let todos = manyTodos(80)
    let screen = try PickerScreen(taskId: "t0", subtitle: "Book 0")
    screen.controller.show(try pickerReading(of: "t0", in: try listWorld(todos)))
    let shownList = screen.controller.list
    screen.window.layoutIfNeeded()
    shownList.contentOffset = CGPoint(x: 0, y: 300)
    screen.window.layoutIfNeeded()
    let reloaded = screen.model.reloads

    screen.controller.show(try pickerReading(of: "t0", in: try listWorld(Array(todos.dropLast()))))
    screen.window.layoutIfNeeded()
    #expect(screen.model.reloads == reloaded + 1)
    #expect(shownList.contentOffset.y == 300)
    screen.close()
  }

  @Test func cancel_with_nothing_typed_filters_nothing() async throws {
    let screen = try PickerScreen()
    screen.controller.show(try pickerReading(of: "bike", in: try TasksFixtures.workspace()))
    try await screen.focus()
    let untyped = screen.model.filters
    let reloaded = screen.model.reloads
    try screen.cancel()
    try await soon { screen.search?.isActive == false }
    // Whether or not the deactivation handed the bar's text back, the empty query handed explicitly, as the Cancel
    // hands it, filters nothing.
    let searching = try #require(screen.search)
    #expect((searching.searchBar.text ?? "").isEmpty)
    screen.controller.updateSearchResults(for: searching)
    #expect(screen.model.filters == untyped)
    #expect(screen.model.reloads == reloaded)
    screen.close()
  }

  /// Ids are compared by code units: two to-dos whose ids are one letter in two forms (composed, decomposed) are two
  /// options, ticked apart.
  @Test func two_ids_of_one_letter_in_two_forms_are_two_options_ticked_apart() throws {
    let composed = "caf\u{E9}"
    let decomposed = "cafe\u{301}"
    let world = try listWorld([("only", "Only one"), (composed, "Cafe composed"), (decomposed, "Cafe decomposed")])
    let screen = try PickerScreen(taskId: "only", subtitle: "Only one")
    screen.controller.show(try pickerReading(of: "only", in: world))
    #expect(screen.texts == ["Cafe composed", "Cafe decomposed"])

    try screen.tap(composed)
    let shownValue = try #require(screen.model.value)
    let composedOption = try #require(shownValue.options.first { $0.taskId.hasSameCodeUnits(as: composed) })
    let decomposedOption = try #require(shownValue.options.first { $0.taskId.hasSameCodeUnits(as: decomposed) })
    #expect(screen.model.isPicked(composedOption))
    #expect(!screen.model.isPicked(decomposedOption))
    #expect(try screen.cell(of: composed).accessories.count == 1)
    #expect(try screen.cell(of: decomposed).accessories.isEmpty)
    let sent = try #require(screen.model.change)
    #expect(sent.add.count == 1 && sent.add[0].hasSameCodeUnits(as: composed))
    #expect(sent.remove.isEmpty)
    screen.close()
  }

  @Test func cancel_with_a_query_clears_it_to_every_option() async throws {
    let screen = try PickerScreen()
    screen.controller.show(try pickerReading(of: "bike", in: try TasksFixtures.workspace()))
    let everything = screen.texts
    try await screen.focus()
    try screen.type("pa")
    #expect(screen.texts == ["Pack the bag", "Paint the fence", "Buy paint"])
    let typed = screen.model.filters
    try screen.cancel()
    try await soon { screen.search?.isActive == false }
    #expect(screen.search?.searchBar.text == "")
    #expect(screen.model.query == "")
    #expect(screen.model.filters == typed + 1, "one filter")
    #expect(screen.texts == everything)
    #expect(screen.itemCount == everything.count)
    screen.close()
  }

  @Test func a_reconfigure_skips_rows_off_screen() throws {
    let todos = manyTodos(80)
    let screen = try PickerScreen(taskId: "t0", subtitle: "Book 0")
    screen.controller.show(try pickerReading(of: "t0", in: try listWorld(todos)))
    screen.window.layoutIfNeeded()
    let redrawn = screen.controller.rowsReconfigured
    let reconfigured = screen.model.reconfigures

    var lastRenamed = todos
    lastRenamed[79].title = "Pay 79, later"
    screen.controller.show(try pickerReading(of: "t0", in: try listWorld(lastRenamed)))
    #expect(screen.model.reconfigures == reconfigured + 1)
    #expect(screen.controller.rowsReconfigured == redrawn, "the last row is off screen")

    // `t79` named back as well: two ids, one row on screen.
    var firstRenamed = todos
    firstRenamed[1].title = "Pay 1, sooner"
    screen.controller.show(try pickerReading(of: "t0", in: try listWorld(firstRenamed)))
    #expect(screen.model.reconfigures == reconfigured + 2)
    #expect(screen.controller.rowsReconfigured == redrawn + 1)
    #expect(try screen.content(of: "t1").text == "Pay 1, sooner")
    screen.close()
  }

  @Test func the_keyboard_stays_down_at_compact_width_even_with_nothing_offered() async throws {
    let screen = try PickerScreen(taskId: "only", subtitle: "Only one", sizeClass: .compact)
    screen.controller.show(try pickerReading(of: "only", in: try listWorld([("only", "Only one")])))
    try await soon { screen.controller.hasAppeared }
    try await turns()
    #expect(screen.field?.isFirstResponder == false)
    #expect(screen.search?.isActive == false)
    screen.close()
  }

  @Test func the_field_is_focused_at_regular_width() async throws {
    let screen = try PickerScreen(sizeClass: .regular)
    screen.controller.show(try pickerReading(of: "bike", in: try TasksFixtures.workspace()))
    let searchField = try #require(screen.field)
    try await soon { searchField.isFirstResponder }
    #expect(screen.search?.isActive == true)
    screen.close()
  }

  @Test func a_picker_sheet_asked_reads_its_value_with_the_lists() async throws {
    let world = try TasksFixtures.workspace()
    func reading(of taskId: String) async -> TasksReading {
      let from = OffMainReader<TasksViewController.TasksAsked, TasksReading>.ReadFrom(
        workspace: world,
        asked: TasksViewController.TasksAsked(view: .today, held: [], sheet: .blockerPicker(taskId: taskId)),
        today: TasksFixtures.today)
      return await TasksViewController.readReading(from, nil, TasksViewController.readOffMain).1
    }

    let bike = await reading(of: "bike")
    #expect(bike.sheet?.asked == .blockerPicker(taskId: "bike"))
    guard case .blockerPicker(let read)? = bike.sheet?.reading else {
      Issue.record("no picker's reading: \(String(describing: bike.sheet))")
      return
    }
    let bikeReading = try #require(read)
    #expect(bikeReading.taskId == "bike")
    #expect(bikeReading == (try pickerReading(of: "bike", in: world)))
    #expect(bike.lists == (try TasksFixtures.lists(.today)))

    let nobody = await reading(of: "nobody")
    #expect(nobody.sheet?.reading == .blockerPicker(nil))
  }
}
