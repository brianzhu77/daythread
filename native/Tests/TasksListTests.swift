import DaythreadCore
import Testing
import UIKit

@testable import DaythreadUI

/// A `TasksList` in a phone-wide window of the test host's scene, applied with `lists`, at the text size `size`.
@MainActor
private struct ShownList {
  let window: UIWindow
  let list: TasksList

  init(_ lists: TaskLists, size: UIContentSizeCategory = .large, height: CGFloat = 874) throws {
    window = try testWindow(width: 402, height: height)
    window.traitOverrides.preferredContentSizeCategory = size
    // The drawn-pixel test reads ink as darker than a light page.
    window.overrideUserInterfaceStyle = .light
    let root = UIViewController()
    window.rootViewController = root
    window.makeKeyAndVisible()
    list = TasksList()
    list.selectedView = lists.view
    list.collectionView.frame = root.view.bounds
    list.collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    root.view.addSubview(list.collectionView)
    list.apply(lists)
    window.layoutIfNeeded()
  }

  var sections: [TasksList.Section] { list.dataSource.snapshot().sectionIdentifiers }

  /// The task ids of the rows, in the list's order, every section's.
  var taskIds: [String] {
    list.dataSource.snapshot().itemIdentifiers.compactMap {
      if case .row(let id) = $0 { id.taskId } else { nil }
    }
  }

  func cell(_ item: TasksList.Item) throws -> UICollectionViewCell {
    let path = try #require(list.dataSource.indexPath(for: item), "no index path for \(item)")
    window.layoutIfNeeded()
    return try #require(list.collectionView.cellForItem(at: path), "no cell for \(item)")
  }

  func header(_ section: Int) throws -> UICollectionReusableView {
    try #require(
      list.collectionView.supplementaryView(
        forElementKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: section)))
  }

  func close() { window.isHidden = true }
}

/// The views of `view`'s tree, depth first.
@MainActor
private func descendants(of view: UIView) -> [UIView] {
  view.subviews.flatMap { [$0] + descendants(of: $0) }
}

/// What `TasksList` reported.
@MainActor
private final class Reports {
  var views: [TaskLists.View] = []
  var choices: [(TaskLists.ItemID, RowMenu.Item, LocalDate)] = []
  var more: [TaskLists.ItemID] = []

  init(_ list: TasksList) {
    list.onSelectView = { [unowned self] in views.append($0) }
    list.onChoose = { [unowned self] in choices.append(($0, $1, $2)) }
    list.onMore = { [unowned self] in more.append($0) }
  }
}

@MainActor
private func titles(_ menu: UIMenu) -> [String] { menu.children.map(\.title) }

/// The Tasks list (§15.3, §15.4): its sections, its rows, its control, and every way of choosing a row's item.
@MainActor
@Suite struct TasksListTests {
  @Test func the_control_is_the_first_section_alone() throws {
    let shown = try ShownList(try TasksFixtures.lists(.today))
    #expect(shown.sections == [.control, .list])
    #expect(shown.list.dataSource.snapshot().itemIdentifiers(inSection: .control) == [.control])
    shown.close()
  }

  @Test func each_view_lists_the_rows_in_order() throws {
    let expected: [(TaskLists.View, [String])] = [
      (.today, ["pack", "sun", "bank", "bins", "ferns"]),
      (.open, ["pack", "sun", "bank", "bins", "read", "boxes", "bike", "paint", "buy", "passport"]),
      (.notToday, ["ferns", "plants"]),
      (.upcoming, ["flights", "seats", "passport", "plants", "passport"]),
    ]
    for (view, ids) in expected {
      let viewLists = try TasksFixtures.lists(view)
      let shown = try ShownList(viewLists)
      #expect(shown.taskIds == ids, "\(view)")
      shown.close()
    }
    let today = try TasksFixtures.lists(.today)
    #expect(try TasksFixtures.listed("sun", in: today).depth == 1)
    #expect(try TasksFixtures.listed("seats", in: try TasksFixtures.lists(.upcoming)).depth == 1)
  }

  @Test func upcoming_has_a_header_per_day_that_scrolls_away() throws {
    let shown = try ShownList(try TasksFixtures.lists(.upcoming), height: 200)
    let days = ["2026-11-27", "2026-11-29", "2026-11-30", "2026-12-01"].compactMap(LocalDate.init)
    #expect(shown.sections == [.control] + days.map(TasksList.Section.day))
    let dayHeader = try shown.header(1)
    let content = try #require(dayHeader as? UICollectionViewListCell)
    #expect((content.contentConfiguration as? UIListContentConfiguration)?.text == "Fri, Nov 27")

    let path = IndexPath(item: 0, section: 1)
    let kind = UICollectionView.elementKindSectionHeader
    let before = try #require(shown.list.collectionView.layoutAttributesForSupplementaryElement(ofKind: kind, at: path))
      .frame
    let top = -shown.list.collectionView.adjustedContentInset.top
    shown.list.collectionView.contentOffset = CGPoint(x: 0, y: top + 300)
    shown.window.layoutIfNeeded()
    let after = try #require(shown.list.collectionView.layoutAttributesForSupplementaryElement(ofKind: kind, at: path))
      .frame
    #expect(after == before)
    #expect(after.maxY < shown.list.collectionView.contentOffset.y + shown.list.collectionView.adjustedContentInset.top)
    shown.close()
  }

  @Test func an_empty_list_is_one_row_saying_its_sentence() throws {
    let world = try TasksFixtures.workspace(changing: [
      "ferns": ["paused": .bool(false)], "plants": ["paused": .bool(false)],
    ])
    let shown = try ShownList(try TasksFixtures.lists(.notToday, in: world))
    #expect(shown.sections == [.control, .empty])
    let configuration = try #require(try shown.cell(.empty).contentConfiguration as? UIContentUnavailableConfiguration)
    // The web's quiet empty line: the secondary text alone, no title and no image.
    #expect(configuration.secondaryText == "Nothing set aside.")
    #expect(configuration.text == nil)
    #expect(configuration.image == nil)
    shown.close()
  }

  @Test func a_second_apply_reconfigures_only_the_rows_that_changed() throws {
    let shown = try ShownList(try TasksFixtures.lists(.open))
    let moved = try TasksFixtures.lists(
      .open, in: try TasksFixtures.workspace(changing: ["bank": ["deadlineOn": .string("2026-11-27")]]))
    shown.list.apply(moved)
    #expect(shown.list.reconfigured == [try TasksFixtures.item("bank", in: moved)])
    shown.close()
  }

  /// Lists with the same rows in the same places apply no snapshot: only the changed row is reconfigured, so a state
  /// costs the rows that changed, not the list's length (Task 8). Lists whose rows differ apply one.
  @Test func lists_with_the_same_rows_apply_no_snapshot_and_lists_with_others_apply_one() throws {
    let shown = try ShownList(try TasksFixtures.lists(.open))
    #expect(shown.list.snapshotsApplied == 1)
    let moved = try TasksFixtures.lists(
      .open, in: try TasksFixtures.workspace(changing: ["bank": ["deadlineOn": .string("2026-11-27")]]))
    shown.list.apply(moved)
    #expect(shown.list.snapshotsApplied == 1, "the same rows in the same places")
    let bank = try TasksFixtures.item("bank", in: moved)
    #expect(shown.list.reconfigured == [bank])
    #expect(shown.list.look(of: bank)?.row == moved.row(bank), "the row is drawn from the new lists")

    let left = try TasksFixtures.lists(
      .open, in: try TasksFixtures.workspace(changing: ["bank": ["paused": .bool(true)]]))
    #expect(!left.lists("bank"))
    shown.list.apply(left)
    #expect(shown.list.snapshotsApplied == 2, "a to-do left the list")
    #expect(!shown.taskIds.contains("bank"))
    shown.close()
  }

  /// Lists of another today with the same rows take the in-place path and redraw every row, a row whose `Row` is the
  /// same on both days included: its menu's days are not.
  @Test func lists_of_another_today_with_the_same_rows_redraw_every_row_in_place() throws {
    let world = try TasksFixtures.workspace()
    let shownLists = try TasksFixtures.lists(.notToday, in: world)
    let shown = try ShownList(shownLists)
    let tomorrow = try #require(TasksFixtures.today.adding(days: 1))
    let nextDay = TaskLists.of(
      .notToday, in: world, index: TodoIndex(world, ancestry: true), today: tomorrow, holding: [])
    let shownRows = shownLists.sections.flatMap(\.rows)
    let nextRows = nextDay.sections.flatMap(\.rows)
    #expect(shownRows.map(\.id) == nextRows.map(\.id), "the same rows in the same places")
    #expect(zip(shownRows, nextRows).contains { $0 == $1 }, "a row the same on both days: only the day redraws it")
    shown.list.apply(nextDay)
    #expect(shown.list.snapshotsApplied == 1, "in place")
    #expect(shown.list.reconfigured == nextRows.map(\.id))
    shown.close()
  }

  /// What the reconfigured cell draws, not only the look worked out from the lists: after an in-place change the list
  /// draws, pixel for pixel, what a list given the new lists from the start draws.
  @Test func a_row_changed_in_place_draws_its_new_content() throws {
    let shownLists = try TasksFixtures.lists(.open)
    let shown = try ShownList(shownLists)
    // On the first screen, so the cell redrawn is one already drawn, not one dequeued when scrolled to.
    let bankPath = try #require(
      shown.list.dataSource.indexPath(for: .row(try TasksFixtures.item("bank", in: shownLists))))
    try #require(shown.list.collectionView.indexPathsForVisibleItems.contains(bankPath), "bank is on the first screen")
    let before = try #require(ListDrawing.image(of: shown.list.collectionView, clippingCells: true).pngData())
    let moved = try TasksFixtures.lists(
      .open, in: try TasksFixtures.workspace(changing: ["bank": ["deadlineOn": .string("2026-11-27")]]))
    shown.list.apply(moved)
    #expect(shown.list.snapshotsApplied == 1, "in place")
    shown.window.layoutIfNeeded()
    let after = try #require(ListDrawing.image(of: shown.list.collectionView, clippingCells: true).pngData())
    let fresh = try ShownList(moved)
    let wanted = try #require(ListDrawing.image(of: fresh.list.collectionView, clippingCells: true).pngData())
    #expect(after != before, "the change is drawn")
    #expect(after == wanted, "as a list given the new lists from the start draws it")
    fresh.close()
    shown.close()
  }

  /// A row changed in place while off the screen, just below it, is drawn new once scrolled on. It does not prove the
  /// reconfigure (it passes with the reconfigure removed: the list had no cell prepared for the row, so the one it
  /// dequeues is configured from the new lists anyway); whether a cell UIKit prefetched is redrawn stays a hand check.
  @Test func a_row_changed_off_the_screen_is_drawn_new_when_scrolled_on() throws {
    let moved = try TasksFixtures.lists(
      .open, in: try TasksFixtures.workspace(changing: ["passport": ["deadlineOn": .string("2026-11-30")]]))
    let shown = try ShownList(try TasksFixtures.lists(.open), height: 300)
    let fresh = try ShownList(moved, height: 300)
    // Measured first, so the two lists lay out alike.
    for list in [shown.list, fresh.list] { _ = ListDrawing.image(of: list.collectionView, clippingCells: true) }
    let passport = try TasksFixtures.item("passport", in: moved)
    let path = try #require(shown.list.dataSource.indexPath(for: .row(passport)))
    let frame = try #require(shown.list.collectionView.layoutAttributesForItem(at: path)?.frame)
    let list = shown.list.collectionView
    let below = frame.minY - list.bounds.height - 8
    list.contentOffset = CGPoint(x: 0, y: below)
    shown.window.layoutIfNeeded()
    #expect(!list.indexPathsForVisibleItems.contains(path), "just off the screen")
    shown.list.apply(moved)
    #expect(shown.list.snapshotsApplied == 1, "in place")
    let on = below + frame.height + 32
    for scrolled in [shown, fresh] {
      scrolled.list.collectionView.contentOffset = CGPoint(x: 0, y: on)
      scrolled.window.layoutIfNeeded()
    }
    #expect(list.indexPathsForVisibleItems.contains(path), "scrolled on")
    func screen(_ view: UICollectionView) -> Data? {
      UIGraphicsImageRenderer(size: view.bounds.size).image { _ in
        _ = view.drawHierarchy(in: CGRect(origin: .zero, size: view.bounds.size), afterScreenUpdates: true)
      }.pngData()
    }
    #expect(screen(list) == screen(fresh.list.collectionView), "drawn as a list given the new lists from the start")
    fresh.close()
    shown.close()
  }

  @Test func a_state_change_reconfigures_only_the_rows_it_changes() throws {
    let shownLists = try TasksFixtures.lists(.upcoming)
    let shown = try ShownList(shownLists)
    shown.list.state.held = ["passport": .done]
    let passport = shownLists.rows(of: "passport")
    #expect(passport.count == 2)
    #expect(Set(shown.list.reconfigured) == Set(passport))
    #expect(shown.list.reconfigured.count == 2)
    for passportItem in passport {
      let drawn = try #require(shown.list.look(of: passportItem))
      #expect(drawn.drawnDone)
      #expect(!drawn.actionsEnabled)
    }
    shown.close()
  }

  @Test func the_control_at_the_accessibility_sizes_is_a_pop_up_button() throws {
    let large = try ShownList(try TasksFixtures.lists(.today), size: .accessibilityLarge)
    let reports = Reports(large.list)
    let button = try #require(descendants(of: try large.cell(.control)).compactMap { $0 as? UIButton }.first)
    #expect(descendants(of: try large.cell(.control)).allSatisfy { !($0 is UISegmentedControl) })
    #expect(button.showsMenuAsPrimaryAction)
    #expect(button.changesSelectionAsPrimaryAction)
    #expect(button.configuration?.indicator == .popup)
    let choices = try #require(button.menu)
    #expect(titles(choices) == ["Today", "Upcoming", "Open", "Not today"])
    let actions = choices.children.compactMap { $0 as? UIAction }
    #expect(actions.map(\.state) == [.on, .off, .off, .off])
    actions[2].performWithSender(nil, target: nil)
    #expect(reports.views == [.open])
    large.close()

    let normal = try ShownList(try TasksFixtures.lists(.today), size: .large)
    let normalReports = Reports(normal.list)
    let control = try #require(
      descendants(of: try normal.cell(.control)).compactMap { $0 as? UISegmentedControl }.first)
    #expect((0..<control.numberOfSegments).map { control.titleForSegment(at: $0) } == [
      "Today", "Upcoming", "Open", "Not today",
    ])
    #expect(control.selectedSegmentIndex == 0)
    control.selectedSegmentIndex = 2
    control.sendActions(for: .valueChanged)
    #expect(normalReports.views == [.open])
    normal.close()
  }

  @Test func the_swipe_holds_the_first_item_then_more() throws {
    for (view, taskId, first) in [
      (TaskLists.View.today, "pack", "Not today"), (.open, "read", "Plan today"), (.notToday, "plants", "Bring back"),
    ] {
      let shownLists = try TasksFixtures.lists(view)
      let shown = try ShownList(shownLists)
      let offered = try #require(shown.list.swipe(of: try TasksFixtures.item(taskId, in: shownLists)))
      #expect(offered.actions.map(\.title) == [first, "More"], "\(taskId)")
      #expect(!offered.performsFirstActionWithFullSwipe)
      shown.close()
    }
    let shownLists = try TasksFixtures.lists(.today)
    let shown = try ShownList(shownLists)
    let pack = try TasksFixtures.item("pack", in: shownLists)
    shown.list.state.actionsEnabled = false
    #expect(shown.list.swipe(of: pack) == nil)
    shown.list.state = TasksList.State(held: ["pack": .done])
    #expect(shown.list.swipe(of: pack) == nil)
    #expect(shown.list.swipe(of: try TasksFixtures.item("bank", in: shownLists)) != nil)
    shown.close()
  }

  @Test func the_context_menu_holds_the_menus_groups() throws {
    let shownLists = try TasksFixtures.lists(.open)
    let shown = try ShownList(shownLists)
    let read = try TasksFixtures.item("read", in: shownLists)
    let context = try #require(shown.list.contextMenu(of: read))
    // Then the third group, `Blocked by…` and `Repeat…` (`the_context_menu_holds_repeat_in_its_third_group`).
    #expect(context.children.count == 3)
    let first = try #require(context.children.first as? UIMenu)
    #expect(first.options.contains(.displayInline))
    #expect(titles(first) == ["Plan today"])
    let another = try #require(context.children.dropFirst().first as? UIMenu)
    #expect(another.title == "Another day")
    #expect(!another.options.contains(.displayInline))
    #expect(
      titles(another) == ["Tomorrow · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…"])

    shown.list.state.held = ["read": .done]
    #expect(shown.list.contextMenu(of: read) == nil)
    shown.list.state = TasksList.State(actionsEnabled: false)
    #expect(shown.list.contextMenu(of: read) == nil)
    shown.close()
  }

  @Test func the_context_menu_holds_repeat_in_its_third_group() throws {
    let shownLists = try TasksFixtures.lists(.today)
    let shown = try ShownList(shownLists)
    let reports = Reports(shown.list)
    let bins = try TasksFixtures.item("bins", in: shownLists)
    let context = try #require(shown.list.contextMenu(of: bins))
    #expect(context.children.count == 3)
    let first = try #require(context.children.first as? UIMenu)
    #expect(first.options.contains(.displayInline))
    #expect(titles(first) == ["Not today"])
    let another = try #require(context.children.dropFirst().first as? UIMenu)
    #expect(another.title == "Another day")
    #expect(!another.options.contains(.displayInline))
    #expect(
      titles(another) == ["Tomorrow · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…"])
    let third = try #require(context.children.last as? UIMenu)
    #expect(third.options.contains(.displayInline))
    #expect(third.title.isEmpty)
    #expect(titles(third) == ["Blocked by…", "Repeat · Every week…"])
    let repeatAction = try #require(third.children.last as? UIAction)
    repeatAction.performWithSender(nil, target: nil)
    #expect(reports.choices.last?.0 == bins)
    #expect(reports.choices.last?.1.action == .editRepeat)
    let blockedByAction = try #require(third.children.first as? UIAction)
    blockedByAction.performWithSender(nil, target: nil)
    #expect(reports.choices.last?.0 == bins)
    #expect(reports.choices.last?.1.action == .pickBlockers)

    let pack = try #require(shown.list.contextMenu(of: try TasksFixtures.item("pack", in: shownLists)))
    #expect((pack.children.last as? UIMenu).map(titles) == ["Blocked by…", "Repeat…"])
    shown.close()
  }

  @Test func the_custom_actions_end_with_repeat() throws {
    let shownLists = try TasksFixtures.lists(.today)
    let shown = try ShownList(shownLists)
    let pack = try TasksFixtures.item("pack", in: shownLists)
    let packRow = try #require(shownLists.row(pack))
    let actions = try #require(shown.list.look(of: pack)).customActions(of: shownLists.menu(of: packRow))
    #expect(actions.map(\.title).last == "Repeat…")
    #expect(actions.last?.action == .editRepeat)
    shown.list.state.held = ["pack": .done]
    #expect(try #require(shown.list.look(of: pack)).customActions(of: shownLists.menu(of: packRow)).isEmpty)
    shown.close()
  }

  @Test func a_choice_reports_the_item_and_the_lists_today() throws {
    let shownLists = try TasksFixtures.lists(.open)
    let shown = try ShownList(shownLists)
    let reports = Reports(shown.list)
    let read = try TasksFixtures.item("read", in: shownLists)
    let readSwipe = try #require(shown.list.swipe(of: read))
    readSwipe.actions[0].handler(readSwipe.actions[0], UIView()) { _ in }
    #expect(reports.choices.count == 1)
    #expect(reports.choices.first?.0 == read)
    #expect(reports.choices.first?.1.action == .bringToToday)
    #expect(reports.choices.first?.1.title == "Plan today")
    #expect(reports.choices.first?.2 == TasksFixtures.today)
    readSwipe.actions[1].handler(readSwipe.actions[1], UIView()) { _ in }
    #expect(reports.more == [read])
    #expect(reports.choices.count == 1)
    shown.close()
  }

  @Test func perform_is_the_one_entry_point() throws {
    let shownLists = try TasksFixtures.lists(.open)
    let shown = try ShownList(shownLists)
    let reports = Reports(shown.list)
    let read = try TasksFixtures.item("read", in: shownLists)
    let readMenu = try #require(shownLists.menus[try TasksFixtures.listed("read", in: shownLists).menuKey])
    let tomorrow = try #require(shown.list.look(of: read)).customActions(of: readMenu)[1]
    #expect(tomorrow.title == "Tomorrow · Fri 11/27")
    shown.list.perform(tomorrow, on: read)
    #expect(reports.choices.count == 1)
    #expect(reports.choices.last?.0 == read)
    #expect(reports.choices.last?.1.action == .move(LocalDate("2026-11-27")!))
    #expect(reports.choices.last?.2 == TasksFixtures.today)

    let context = try #require(shown.list.contextMenu(of: read))
    let another = try #require(context.children.dropFirst().first as? UIMenu)
    let nextWeek = try #require(another.children.compactMap { $0 as? UIAction }.first { $0.title.hasPrefix("Next week") })
    nextWeek.performWithSender(nil, target: nil)
    #expect(reports.choices.count == 2)
    #expect(reports.choices.last?.1.action == .move(LocalDate("2026-11-30")!))
    #expect(reports.choices.last?.2 == TasksFixtures.today)

    // While an action is out anywhere (the gate) nothing is reported: the rows are drawn held, as on the day page.
    shown.list.state = TasksList.State(actionsEnabled: false)
    shown.list.perform(tomorrow, on: read)
    #expect(reports.choices.count == 2)
    shown.list.state = TasksList.State()

    // Every other choice is reported, for the screen to check against the row's menu now and to say `Not done` when
    // it no longer holds it (Task 10's review: a refusal here was silent). A held row, an item the row's menu does not
    // hold, and the same action under another title all reach the screen.
    shown.list.state.held = ["read": .done]
    shown.list.perform(tomorrow, on: read)
    #expect(reports.choices.count == 3)
    shown.list.state = TasksList.State()
    let notInTheMenu = try #require(
      shownLists.menus[try TasksFixtures.listed("pack", in: shownLists).menuKey]?.groups.first?.items.first)
    // `pack` is planned today: its first item is `Not today`, which `read`'s menu does not hold.
    #expect(notInTheMenu.title == "Not today")
    shown.list.perform(notInTheMenu, on: read)
    let bringBack = try #require(try TasksFixtures.lists(.notToday).menus.values.first?.groups.first?.items.first)
    shown.list.perform(bringBack, on: read)
    #expect(reports.choices.count == 5)
    shown.close()
  }

  @Test func an_upcoming_header_is_a_header_for_voiceover() throws {
    let shown = try ShownList(try TasksFixtures.lists(.upcoming))
    #expect(try shown.header(1).accessibilityTraits.contains(.header))
    shown.close()
  }

  @Test func the_row_is_at_least_44_points_and_grows_at_the_largest_size() throws {
    let long = (1...60).map { "word\($0)" }.joined(separator: " ")
    let world = try TasksFixtures.workspace(changing: ["pack": ["title": .string(long)]])
    let shownLists = try TasksFixtures.lists(.today, in: world)
    let pack = try TasksFixtures.item("pack", in: shownLists)

    let normal = try ShownList(shownLists, size: .large)
    let normalHeight = try normal.cell(.row(pack)).frame.height
    #expect(normalHeight >= 44)
    for each in shownLists.sections.flatMap(\.rows) {
      #expect(try normal.cell(.row(each.id)).frame.height >= 44, "\(each.taskId)")
    }
    normal.close()

    let largest = try ShownList(shownLists, size: .accessibilityExtraExtraExtraLarge)
    #expect(try largest.cell(.row(pack)).frame.height > normalHeight)
    largest.close()
  }

  @Test func the_list_takes_no_selection() throws {
    let shown = try ShownList(try TasksFixtures.lists(.today))
    #expect(!shown.list.collectionView.allowsSelection)
    shown.close()
  }

  @Test func the_source_rect_is_the_rows_trailing_square() throws {
    let shownLists = try TasksFixtures.lists(.today)
    let shown = try ShownList(shownLists)
    let pack = try TasksFixtures.item("pack", in: shownLists)
    let rect = try #require(shown.list.sourceRect(of: pack))
    let packCell = try shown.cell(.row(pack))
    #expect(rect.width == 44)
    #expect(rect.height == 44)
    let trailing = packCell.frame.maxX - packCell.directionalLayoutMargins.trailing
    #expect(abs(rect.maxX - trailing) <= 1, "\(rect) against \(trailing)")
    #expect(rect.minY >= packCell.frame.minY && rect.maxY <= packCell.frame.maxY)
    #expect(shown.list.sourceRect(of: try TasksFixtures.item("read", in: try TasksFixtures.lists(.open))) == nil)
    shown.close()

    // At the largest size `⋯`'s target is wider than 44: the anchor is that target, on the glyph.
    let largest = try ShownList(shownLists, size: .accessibilityExtraExtraExtraLarge)
    let packRow = try DrawnRow(pack, in: largest)
    let largeRect = try #require(largest.list.sourceRect(of: pack))
    #expect(packRow.actionsTargetWidth > 44)
    #expect(
      abs(largeRect.width - packRow.actionsTargetWidth) <= 0.5, "\(largeRect) against \(packRow.actionsTargetWidth)")
    #expect(abs(largeRect.maxX - packRow.content.maxX) <= 1, "\(largeRect) against \(packRow.content.maxX)")
    largest.close()
  }

  /// The swipe's `More` reads the anchor while the row is still slid left (its cell moved by the open swipe), and the
  /// sheet or `Pick date…`'s calendar shows after the swipe has closed: the anchor is `⋯` at its resting place. The
  /// open swipe is stood for by the cell moved left by hand, as far as two actions slide it.
  @Test func the_source_rect_is_the_rows_resting_place_while_its_swipe_is_open() throws {
    let shownLists = try TasksFixtures.lists(.today)
    let shown = try ShownList(shownLists)
    let pack = try TasksFixtures.item("pack", in: shownLists)
    let resting = try #require(shown.list.sourceRect(of: pack))
    let packCell = try shown.cell(.row(pack))
    packCell.frame.origin.x -= 200

    #expect(shown.list.sourceRect(of: pack) == resting, "slid left, the anchor stays at the row's rest")
    shown.close()
  }

  /// A text size or Bold Text redraws every row (the step, where the tag goes); a width class only the control.
  @Test func a_width_class_change_reconfigures_only_the_control() throws {
    let shownLists = try TasksFixtures.lists(.today)
    let shown = try ShownList(shownLists)
    shown.window.traitOverrides.horizontalSizeClass = .regular
    shown.window.layoutIfNeeded()
    #expect(shown.list.reconfiguredForTraits == [.control])
    shown.window.traitOverrides.legibilityWeight = .bold
    shown.window.layoutIfNeeded()
    #expect(shown.list.reconfiguredForTraits.count == 1 + shownLists.sections.flatMap(\.rows).count)
    shown.close()
  }

  @Test func a_row_scrolled_off_the_screen_has_no_source_rect() throws {
    let shownLists = try TasksFixtures.lists(.open)
    let shown = try ShownList(shownLists, height: 300)
    let passport = try TasksFixtures.item("passport", in: shownLists)
    #expect(shown.list.dataSource.indexPath(for: .row(passport)) != nil, "the row is in the list")
    #expect(shown.list.sourceRect(of: passport) == nil)
    #expect(shown.list.sourceRect(of: try TasksFixtures.item("pack", in: shownLists)) != nil)
    shown.close()
  }

  // MARK: What is drawn

  @Test func at_the_largest_size_nothing_is_cut_and_the_words_keep_a_gap_after_the_circle() throws {
    let long = (1...59).map { "word\($0)" }.joined(separator: " ") + " lastword"
    let world = try TasksFixtures.workspace(changing: ["pack": ["title": .string(long)]])
    let shownLists = try TasksFixtures.lists(.today, in: world)
    let shown = try ShownList(shownLists, size: .accessibilityExtraExtraExtraLarge)
    let free = try Ink.ofEveryCellClippedOrNot(shown.list.collectionView)
    let packRow = try DrawnRow(try TasksFixtures.item("pack", in: shownLists), in: shown)

    // The words are drawn down to their last line: the text's own height at the size, in the column it has.
    let needed = packRow.wordsHeight(long, besides: 0)
    #expect(packRow.frame.height >= needed + 18, "the row is \(packRow.frame.height) tall, its words need \(needed)")
    let wordsInk = try #require(free.inkRows(columns: packRow.wordsColumns(besides: 0), rows: packRow.rows).last)
    #expect(
      CGFloat(wordsInk) >= packRow.frame.minY + 9 + needed - packRow.body.lineHeight,
      "the last line is not drawn: \(wordsInk)")

    // On the first line: the circle's ink, a gap, then the words' first letter; `⋯`'s ink inside the content.
    let runs = free.inkColumns(rows: packRow.firstLine)
    try #require(runs.count >= 3, "runs: \(runs)")
    let gap = runs[1].lowerBound - runs[0].upperBound
    #expect(gap >= 6, "the words start \(gap) points after the circle")
    let moreInk = try #require(runs.last)
    #expect(CGFloat(moreInk.upperBound) <= packRow.content.maxX + 1, "⋯ past the content: \(runs)")
    packRow.expectNothingNearMore(in: free)
    shown.close()
  }

  @Test func at_the_default_size_a_long_tag_pushes_neither_the_words_nor_more_out() throws {
    let words = (1...16).map { "word\($0)" }.joined(separator: " ")
    let world = try TasksFixtures.workspace(changing: ["passport": ["title": .string(words)]])
    let shownLists = try TasksFixtures.lists(.open, in: world)
    let shown = try ShownList(shownLists)
    let free = try Ink.ofEveryCellClippedOrNot(shown.list.collectionView)
    let passport = try DrawnRow(try TasksFixtures.item("passport", in: shownLists), in: shown)
    let tag = try #require(try TasksFixtures.listed("passport", in: shownLists).tag)
    #expect(tag == "Start Sun · Due Tue")
    let footnote = UIFont.preferredFont(
      forTextStyle: .footnote, compatibleWith: shown.list.collectionView.traitCollection)
    let tagWidth = ceil((tag as NSString).size(withAttributes: [.font: footnote]).width) + 8

    // The words wrap in what the tag leaves them, down to their last line.
    let needed = passport.wordsHeight(words, besides: tagWidth)
    #expect(needed > passport.body.lineHeight * 1.5, "the words fit one line: the check would not tell")
    #expect(passport.frame.height >= needed + 18, "the row is \(passport.frame.height) tall, its words need \(needed)")
    let wordsInk = try #require(
      free.inkRows(columns: passport.wordsColumns(besides: tagWidth), rows: passport.rows).last)
    #expect(CGFloat(wordsInk) >= passport.frame.minY + 9 + needed - passport.body.lineHeight)

    // The first line: the circle, the words from their column's start, and `⋯` inside the content.
    let runs = free.inkColumns(rows: passport.firstLine)
    try #require(runs.count >= 3, "runs: \(runs)")
    #expect(CGFloat(runs[1].lowerBound) >= passport.content.minX + passport.step - 1, "runs: \(runs)")
    let moreInk = try #require(runs.last)
    #expect(CGFloat(moreInk.upperBound) <= passport.content.maxX + 1, "⋯ past the content: \(runs)")
    passport.expectNothingNearMore(in: free)
    shown.close()
  }

  @Test func at_the_largest_size_a_level_is_twenty_points() throws {
    let shownLists = try TasksFixtures.lists(.today, in: try TasksFixtures.workspace(grandchild: true))
    let shown = try ShownList(shownLists, size: .accessibilityExtraExtraExtraLarge)
    let free = try Ink.ofEveryCellClippedOrNot(shown.list.collectionView)
    let pack = try DrawnRow(try TasksFixtures.item("pack", in: shownLists), in: shown)
    let cream = try DrawnRow(try TasksFixtures.item("cream", in: shownLists), in: shown)

    // A depth-two row's circle starts two levels of 20 points right of a depth-zero row's.
    let packCircle = try #require(free.inkColumns(rows: pack.firstLine).first)
    let creamCircle = try #require(free.inkColumns(rows: cream.firstLine).first)
    let moved = creamCircle.lowerBound - packCircle.lowerBound
    #expect(abs(moved - 40) <= 1, "the depth-two circle starts \(moved) points in")
    let needed = cream.wordsHeight("Buy sun cream", besides: 0, padding: 40)
    #expect(cream.frame.height <= needed + 18 + 2, "the row is \(cream.frame.height) tall, its words need \(needed)")
    cream.expectNothingNearMore(in: free)
    shown.close()
  }

  /// The repeat mark is a control (D46): a target at least 44 points tall and its glyph plus 8 points each side wide
  /// (`TaskRowLook.repeatMarkWidth` of the glyph measured here). Below the accessibility sizes it stands beside `⋯`,
  /// level with the words' first line, after the tag; from them it goes under the words, on the tag's line, so the
  /// words keep the column a row with no repeat has (Questions 10, overruled in review). Read from the ink: the mark is
  /// in the tertiary colour.
  @Test func the_marks_target_is_drawn_44_tall_and_its_glyph_plus_eight_each_side() throws {
    let faint = 0.95
    let world = try TasksFixtures.workspace(changing: ["bins": ["deadlineOn": .string("2026-11-30")]])
    let shownLists = try TasksFixtures.lists(.today, in: world)
    let binsItem = try TasksFixtures.item("bins", in: shownLists)
    #expect(try TasksFixtures.listed("bins", in: shownLists).tag != nil, "a tag to stand after")

    // The default size: beside `⋯`, after the tag, on the words' first line (the run before `⋯`'s three dots).
    let shown = try ShownList(shownLists, size: .large)
    let free = try Ink.ofEveryCellClippedOrNot(shown.list.collectionView)
    let binsRow = try DrawnRow(binsItem, in: shown)
    let runs = free.inkColumns(rows: binsRow.firstLine, darkerThan: faint)
    try #require(runs.count >= 6, "runs \(runs)")
    let dots = runs[runs.count - 3]
    let markInk = runs[runs.count - 4]
    // The glyphs' side bearings take a point or so of each target's inset.
    #expect(
      dots.lowerBound - markInk.upperBound >= Int(2 * TaskRowLook.moreInset) - 2,
      "the mark's ink \(markInk), `⋯`'s \(dots)")
    // The mark's target ends where `⋯`'s starts, and is the glyph and `moreInset` each side wide.
    let moreTarget = binsRow.content.maxX - binsRow.actionsTargetWidth
    let markTarget = moreTarget - TaskRowLook.repeatMarkWidth(glyph: binsRow.repeatGlyph)
    #expect(
      CGFloat(markInk.upperBound) <= moreTarget - TaskRowLook.moreInset + 1,
      "the mark's ink ends at \(markInk.upperBound), `⋯`'s target starts at \(moreTarget)")
    #expect(
      CGFloat(markInk.lowerBound) >= markTarget + TaskRowLook.moreInset - 1,
      "the mark's ink starts at \(markInk.lowerBound), its target at \(markTarget)")
    let tagInk = runs[runs.count - 5]
    #expect(
      markInk.lowerBound - tagInk.upperBound >= Int(TaskRowLook.moreInset),
      "the mark's ink \(markInk) after the tag's \(tagInk)")
    let markRows = free.inkRows(columns: markInk, rows: binsRow.rows, darkerThan: faint)
    let markTop = try #require(markRows.first)
    let markBottom = try #require(markRows.last)
    let middle = CGFloat(markTop + markBottom) / 2
    let lineTop = binsRow.frame.minY + 9
    #expect(
      middle >= lineTop && middle <= lineTop + binsRow.body.lineHeight,
      "the mark's middle \(middle), the first line \(lineTop) + \(binsRow.body.lineHeight)")
    shown.close()

    // The accessibility sizes: under the words, on the tag's line, after the tag.
    for size in [UIContentSizeCategory.accessibilityMedium, .accessibilityExtraExtraExtraLarge] {
      let tagged = try ShownList(shownLists, size: size)
      let taggedInk = try Ink.ofEveryCellClippedOrNot(tagged.list.collectionView)
      let taggedRow = try DrawnRow(binsItem, in: tagged)
      let wordsBottom = taggedRow.frame.minY + 9 + taggedRow.wordsHeight("Take out the bins", besides: 0)
      let under = Int(wordsBottom)..<Int(taggedRow.frame.maxY)
      let column = taggedRow.wordsColumns(besides: 0)
      let tagRuns = taggedInk.inkColumns(rows: under).filter { $0.lowerBound < column.upperBound }
      let faintRuns = taggedInk.inkColumns(rows: under, darkerThan: faint).filter { $0.lowerBound < column.upperBound }
      let lastTag = try #require(tagRuns.last, "\(size): no tag under the words")
      let underMark = try #require(faintRuns.last, "\(size): no mark under the words")
      #expect(
        underMark.lowerBound - lastTag.upperBound >= Int(TaskRowLook.moreInset),
        "\(size): the mark's ink \(underMark) after the tag's \(lastTag)")
      let tagRows = taggedInk.inkRows(columns: lastTag, rows: under)
      let underMarkRows = taggedInk.inkRows(columns: underMark, rows: under, darkerThan: faint)
      #expect(
        !Set(tagRows).isDisjoint(with: underMarkRows),
        "\(size): the mark on the tag's line: \(tagRows), \(underMarkRows)")
      tagged.close()
    }

    // With no tag the mark stands alone under the words at their leading edge, and the words keep the column of the
    // same words on a row with no repeat: the rightmost ink of their lines after the first is the same.
    let long = "Take out the bins and the recycling before the truck comes round"
    let untaggedWorld = try TasksFixtures.workspace(changing: [
      "bins": ["title": .string(long)], "pack": ["title": .string(long)],
    ])
    let untaggedLists = try TasksFixtures.lists(.today, in: untaggedWorld)
    for size in [UIContentSizeCategory.accessibilityMedium, .accessibilityExtraExtraExtraLarge] {
      let untagged = try ShownList(untaggedLists, size: size)
      let untaggedInk = try Ink.ofEveryCellClippedOrNot(untagged.list.collectionView)
      let repeating = try DrawnRow(try TasksFixtures.item("bins", in: untaggedLists), in: untagged)
      let plain = try DrawnRow(try TasksFixtures.item("pack", in: untaggedLists), in: untagged)
      let needed = repeating.wordsHeight(long, besides: 0)
      #expect(needed > 2 * repeating.body.lineHeight, "\(size): the words wrap")
      func rightmost(_ row: DrawnRow) -> Int? {
        let lines = Int(row.frame.minY + 9 + row.body.lineHeight)..<Int(row.frame.minY + 9 + needed)
        let more = Int(row.content.maxX - row.actionsTargetWidth)
        return untaggedInk.inkColumns(rows: lines).filter { $0.lowerBound < more }.last?.upperBound
      }
      let repeatingEnd = try #require(rightmost(repeating))
      let plainEnd = try #require(rightmost(plain))
      #expect(
        abs(repeatingEnd - plainEnd) <= 1, "\(size): the words end at \(repeatingEnd), without a repeat \(plainEnd)")

      let wordsBottom = repeating.frame.minY + 9 + needed
      let under = Int(wordsBottom)..<Int(repeating.frame.maxY)
      let column = repeating.wordsColumns(besides: 0)
      let alone = untaggedInk.inkColumns(rows: under, darkerThan: faint).filter { $0.lowerBound < column.upperBound }
      let aloneMark = try #require(alone.last, "\(size): no mark under the words")
      // Its target starts at the words' leading edge and is the glyph and `moreInset` each side wide.
      let leading = CGFloat(column.lowerBound)
      let aloneWidth = TaskRowLook.repeatMarkWidth(glyph: repeating.repeatGlyph)
      #expect(
        CGFloat(aloneMark.lowerBound) >= leading + TaskRowLook.moreInset - 1
          && CGFloat(aloneMark.upperBound) <= leading + aloneWidth - TaskRowLook.moreInset + 1,
        "\(size): the mark's ink \(aloneMark) in its target from \(leading), \(aloneWidth) wide")
      let wordsRows = untaggedInk.inkRows(columns: column, rows: repeating.firstLine.lowerBound..<Int(wordsBottom))
      let wordsEnd = try #require(wordsRows.last)
      let aloneRows = untaggedInk.inkRows(columns: aloneMark, rows: under, darkerThan: faint)
      let aloneTop = try #require(aloneRows.first)
      let aloneBottom = try #require(aloneRows.last)
      #expect(aloneTop > wordsEnd, "\(size): the mark's ink from \(aloneTop), the words' to \(wordsEnd)")
      // Its target is 44 points tall under the words (after their stack's 2 points of spacing): its middle there.
      let aloneMiddle = CGFloat(aloneTop + aloneBottom) / 2
      #expect(
        abs(aloneMiddle - (wordsBottom + 2 + 22)) <= 2,
        "\(size): the mark's middle \(aloneMiddle), a 44-point target's \(wordsBottom + 2 + 22)")
      untagged.close()
    }
  }

  /// The `Blocked by` line as a control draws exactly what the same line drawn as words does (Questions 7): its 44-point
  /// target grows over the words and the row's padding, never the row. `bank`'s one blocker opens in the world with
  /// links; with tomorrow's page made a document its line is words, the same words in the same place. At the largest
  /// size the line stands under the words and above the tag (Questions 8). The menu of several (`bike`) keeps the row
  /// and the line where a line of words (`paint`) has them.
  @Test(arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
  func the_line_as_a_control_moves_nothing_drawn(size: UIContentSizeCategory) throws {
    let linked = try TasksFixtures.linkedWorkspace()
    var object = try #require(linked.json().objectValue)
    object["pages"] = .array(
      try #require(object["pages"]?.arrayValue).map { page in
        guard var fields = page.objectValue, fields["id"]?.stringValue == "day:2026-11-27" else { return page }
        fields["type"] = .string("document")
        fields["date"] = nil
        fields["title"] = .string("Trip")
        return .object(fields)
      })
    let wordsWorld = try #require(Workspace(.object(object)))
    let controlLists = try TasksFixtures.lists(.today, in: linked)
    let wordsLists = try TasksFixtures.lists(.today, in: wordsWorld)
    let bankItem = try TasksFixtures.item("bank", in: controlLists)

    let asControl = try ShownList(controlLists, size: size)
    let asWords = try ShownList(wordsLists, size: size)
    guard case .one = try #require(asControl.list.look(of: bankItem)).blockedControl else {
      Issue.record("bank's line is no button")
      return
    }
    #expect(try #require(asWords.list.look(of: bankItem)).blockedControl == .words("Blocked by Book the flights"))
    let controlInk = try Ink.ofEveryCellClippedOrNot(asControl.list.collectionView)
    let wordsInk = try Ink.ofEveryCellClippedOrNot(asWords.list.collectionView)
    let controlRow = try DrawnRow(bankItem, in: asControl)
    let wordsRow = try DrawnRow(bankItem, in: asWords)
    print("TasksListTests: \(size.rawValue) bank's row as a control \(controlRow.frame), as words \(wordsRow.frame)")
    #expect(abs(controlRow.frame.height - wordsRow.frame.height) <= 0.5, "\(size.rawValue)")
    #expect(abs(controlRow.frame.minY - wordsRow.frame.minY) <= 0.5, "\(size.rawValue)")
    #expect(controlInk.width == wordsInk.width && controlInk.height == wordsInk.height, "\(size.rawValue)")
    #expect(controlInk.bytes == wordsInk.bytes, "\(size.rawValue): the list drawn with the control differs from words")

    if size.isAccessibilityCategory {
      // Under the words the line, wrapped (§17.10: from the accessibility sizes it wraps), then the tag's line
      // (`Due today`, the narrower).
      let wordsBottom = controlRow.frame.minY + 9 + controlRow.wordsHeight("Call the bank", besides: 0)
      let under = controlInk.inkRows(
        columns: controlRow.wordsColumns(besides: 0), rows: Int(wordsBottom)..<Int(controlRow.frame.maxY))
      var bands: [Range<Int>] = []
      for y in under {
        if let last = bands.last, last.upperBound == y {
          bands[bands.count - 1] = last.lowerBound..<(y + 1)
        } else {
          bands.append(y..<(y + 1))
        }
      }
      try #require(bands.count >= 3, "\(size.rawValue): ink under the words \(bands)")
      let lineEnd = try #require(controlInk.inkColumns(rows: bands[0]).last).upperBound
      let tagBand = try #require(bands.last)
      let tagEnd = try #require(controlInk.inkColumns(rows: tagBand).last).upperBound
      #expect(lineEnd > tagEnd, "\(size.rawValue): the first line under the words ends at \(lineEnd), the second \(tagEnd)")
    } else {
      let openLists = try TasksFixtures.lists(.open, in: linked)
      let open = try ShownList(openLists, size: size)
      let openInk = try Ink.ofEveryCellClippedOrNot(open.list.collectionView)
      let bikeItem = try TasksFixtures.item("bike", in: openLists)
      let paintItem = try TasksFixtures.item("paint", in: openLists)
      guard case .several = try #require(open.list.look(of: bikeItem)).blockedControl else {
        Issue.record("bike's line is no menu")
        return
      }
      let bike = try DrawnRow(bikeItem, in: open)
      let paint = try DrawnRow(paintItem, in: open)
      #expect(abs(bike.frame.height - paint.frame.height) <= 0.5, "\(bike.frame) against \(paint.frame)")
      // The line's ink, from the row's top: under the words' first line, the same rows for the menu and for words.
      func lineInk(_ row: DrawnRow) -> [Int] {
        let below = Int(row.frame.minY + 9 + row.body.lineHeight)..<Int(row.frame.maxY)
        return openInk.inkRows(columns: row.wordsColumns(besides: 0), rows: below).map { $0 - Int(row.frame.minY) }
      }
      #expect(!lineInk(paint).isEmpty)
      #expect(lineInk(bike) == lineInk(paint), "the menu's line \(lineInk(bike)), the words' \(lineInk(paint))")
      open.close()
    }
    asControl.close()
    asWords.close()
  }

  /// A word wider than its column breaks by letter (the system's), filling each line to the column's end: the column
  /// ends 8 points before `⋯`'s ink, at the largest size and at the default.
  @Test func a_word_broken_by_letter_keeps_its_distance_from_more() throws {
    let word = String(repeating: "pneumonoultramicroscopic", count: 3)
    let world = try TasksFixtures.workspace(changing: ["pack": ["title": .string(word)]])
    let shownLists = try TasksFixtures.lists(.today, in: world)
    for size in [UIContentSizeCategory.accessibilityExtraExtraExtraLarge, .large] {
      let shown = try ShownList(shownLists, size: size)
      let free = try Ink.ofEveryCellClippedOrNot(shown.list.collectionView)
      let packRow = try DrawnRow(try TasksFixtures.item("pack", in: shownLists), in: shown)
      #expect(packRow.frame.height > 18 + 1.5 * packRow.body.lineHeight, "\(size): the word did not break")
      packRow.expectNothingNearMore(in: free)
      shown.close()
    }
  }

  /// `Choose seats` at depth one at the largest size on a 402-point phone: `Choose` fits its line whole, and the
  /// words keep their distance from `⋯`.
  @Test func at_the_largest_size_a_sub_tasks_words_break_between_words() throws {
    let shownLists = try TasksFixtures.lists(.upcoming)
    let shown = try ShownList(shownLists, size: .accessibilityExtraExtraExtraLarge)
    let free = try Ink.ofEveryCellClippedOrNot(shown.list.collectionView)
    let seats = try DrawnRow(try TasksFixtures.item("seats", in: shownLists), in: shown)
    let seatsColumn = seats.column(besides: 0, padding: 20)
    let choose = ("Choose" as NSString).size(withAttributes: [.font: seats.body]).width
    #expect(choose <= seatsColumn, "`Choose` is \(choose) wide, its column \(seatsColumn)")
    // `Choose seats` broken between words is at most two lines, then its label `Do` under them; broken inside
    // `Choose`, three.
    let footnote = UIFont.preferredFont(
      forTextStyle: .footnote, compatibleWith: shown.list.collectionView.traitCollection)
    let twoLines = 18 + 2 * seats.body.lineHeight + 2 + footnote.lineHeight
    #expect(seats.frame.height <= twoLines + 2, "the row is \(seats.frame.height) tall, two lines and the label \(twoLines)")
    seats.expectNothingNearMore(in: free)
    shown.close()
  }

  /// §17.10: from the accessibility sizes the `Blocked by` line wraps, never cut; below them one line, cut at its end.
  /// Read from the ink under `bank`'s words (`Blocked by Fix the door`, then at those sizes the tag's line, `Due today`):
  /// the line's ink at AccessibilityExtraExtraExtraLarge is taller than one footnote line, and one line at Large.
  @Test(arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
  func the_blocked_by_line_wraps_at_the_accessibility_sizes(size: UIContentSizeCategory) throws {
    let world = try TasksFixtures.linkedWorkspace(changing: ["flights": ["title": .string("Fix the door")]])
    let shownLists = try TasksFixtures.lists(.today, in: world)
    let shown = try ShownList(shownLists, size: size)
    let bankItem = try TasksFixtures.item("bank", in: shownLists)
    guard case .one(let words, _, _) = try #require(shown.list.look(of: bankItem)).blockedControl else {
      Issue.record("bank's line is no button")
      return
    }
    #expect(words == "Blocked by Fix the door", "the element measured is bank's line")
    let ink = try Ink.ofEveryCellClippedOrNot(shown.list.collectionView)
    let bank = try DrawnRow(bankItem, in: shown)
    let footnote = UIFont.preferredFont(
      forTextStyle: .footnote, compatibleWith: shown.list.collectionView.traitCollection
    ).lineHeight
    // A few points under the words' line box, past the antialiasing of its last glyphs.
    let wordsBottom = bank.frame.minY + 9 + bank.wordsHeight("Call the bank", besides: 0) + 3
    let under = ink.inkRows(columns: bank.wordsColumns(besides: 0), rows: Int(wordsBottom)..<Int(bank.frame.maxY))
    var bands: [Range<Int>] = []
    for y in under {
      if let last = bands.last, last.upperBound == y {
        bands[bands.count - 1] = last.lowerBound..<(y + 1)
      } else {
        bands.append(y..<(y + 1))
      }
    }
    print("TasksListTests: \(size.rawValue) bank's row \(bank.frame), ink under the words \(bands), footnote \(footnote)")
    if size.isAccessibilityCategory {
      // The last band is the tag's line; every band before it is the `Blocked by` line's.
      try #require(bands.count >= 3, "\(size.rawValue): the line's lines and the tag's: \(bands)")
      let lineInk = bands[0].lowerBound..<bands[bands.count - 2].upperBound
      #expect(CGFloat(lineInk.count) > footnote, "\(size.rawValue): the line's ink \(lineInk), one line \(footnote)")
    } else {
      try #require(bands.count == 1, "\(size.rawValue): the line alone under the words: \(bands)")
      #expect(CGFloat(bands[0].count) <= footnote, "\(size.rawValue): the line's ink \(bands[0]), one line \(footnote)")
    }
    shown.close()

    // The menu's label (`bike`, `Blocked by 2`) takes the same words' modifiers; its ink is printed, not asserted:
    // its words are short.
    let openLists = try TasksFixtures.lists(.open, in: world)
    let open = try ShownList(openLists, size: size)
    let bikeItem = try TasksFixtures.item("bike", in: openLists)
    guard case .several = try #require(open.list.look(of: bikeItem)).blockedControl else {
      Issue.record("bike's line is no menu")
      return
    }
    let openInk = try Ink.ofEveryCellClippedOrNot(open.list.collectionView)
    // Brought on screen, its cell drawn: at the largest size `Open`'s rows stand below the window.
    let bikePath = try #require(open.list.dataSource.indexPath(for: .row(bikeItem)))
    open.list.collectionView.scrollToItem(at: bikePath, at: .top, animated: false)
    open.window.layoutIfNeeded()
    let bike = try DrawnRow(bikeItem, in: open)
    let bikeBottom = bike.frame.minY + 9 + bike.wordsHeight("Fix the bike", besides: 0) + 3
    let bikeUnder = openInk.inkRows(columns: bike.wordsColumns(besides: 0), rows: Int(bikeBottom)..<Int(bike.frame.maxY))
    print(
      "TasksListTests: \(size.rawValue) bike's row \(bike.frame), ink under the words from \(bikeUnder.first ?? -1)",
      "to \(bikeUnder.last ?? -1), \(bikeUnder.count) rows")
    open.close()
  }

  // MARK: The anchor where rows are inset (Task 7)

  /// Measured before any change (Task 7, Step 1): a cell's `directionalLayoutMargins` already hold the list's trailing
  /// safe area (16 plus the inset, its content view's 16 do not), and `sourceRect` subtracts the cell's, so the anchor
  /// already follows `⋯` where rows are inset. The rect is held to the drawn ink, not to a formula.
  @Test(arguments: [CGFloat(0), 44]) func the_anchor_stands_on_the_menu_button_with_a_trailing_inset(
    inset: CGFloat
  ) throws {
    let shownLists = try TasksFixtures.lists(.today)
    let shown = try ShownList(shownLists)
    shown.window.rootViewController?.additionalSafeAreaInsets.right = inset
    shown.window.layoutIfNeeded()
    let pack = try TasksFixtures.item("pack", in: shownLists)
    #expect(shown.list.collectionView.safeAreaInsets.right == inset, "the inset reached the list")
    let rect = try #require(shown.list.sourceRect(of: pack))
    let packRow = try DrawnRow(pack, in: shown)
    // Not `ofEveryCellClippedOrNot`: with an inset the clipped and the unclipped drawings differed in 14 to 16 of 20
    // runs (measured), inside the cell's own bounds in the circle and words' columns, still there after a turn of the
    // run loop, none at `⋯`: no business of the anchor. The unclipped drawing holds `⋯`.
    let free = try Ink(ListDrawing.image(of: shown.list.collectionView, clippingCells: false))

    // `⋯`'s ink: the first line's last three runs, its three dots.
    let runs = free.inkColumns(rows: packRow.firstLine)
    try #require(runs.count >= 3, "no `⋯` (the ellipsis symbol) on the first line: \(runs)")
    let dots = runs[runs.count - 3].lowerBound..<runs[runs.count - 1].upperBound
    let inkMiddle = CGFloat(dots.lowerBound + dots.upperBound) / 2
    #expect(abs(rect.midX - inkMiddle) <= 1, "the anchor \(rect) against the middle of `⋯`'s ink \(dots) at \(inkMiddle)")
    #expect(rect.height == 44)
    #expect(
      rect.midY >= CGFloat(packRow.firstLine.lowerBound) && rect.midY <= CGFloat(packRow.firstLine.upperBound),
      "the anchor's middle \(rect.midY) is on the words' first line \(packRow.firstLine)")
    shown.close()
  }
}

/// A drawn row's places, in the list's content coordinates, read from the list as laid out.
@MainActor
private struct DrawnRow {
  let frame: CGRect
  /// The cell inside its layout margins.
  let content: CGRect
  let step: CGFloat
  /// `⋯`'s target: the `ellipsis` symbol's width at the body style with 8 points each side, never under 44 points.
  let actionsTargetWidth: CGFloat
  let body: UIFont
  /// The `repeat` symbol's width at the footnote style: the mark's glyph.
  let repeatGlyph: CGFloat

  init(_ item: TaskLists.ItemID, in shown: ShownList) throws {
    let collection = shown.list.collectionView
    let path = try #require(shown.list.dataSource.indexPath(for: .row(item)))
    frame = try #require(collection.layoutAttributesForItem(at: path)).frame
    let margins = try shown.cell(.row(item)).directionalLayoutMargins
    content = CGRect(
      x: frame.minX + margins.leading, y: frame.minY, width: frame.width - margins.leading - margins.trailing,
      height: frame.height)
    step = try #require(shown.list.look(of: item)).step
    let traits = collection.traitCollection
    let symbol = UIImage.SymbolConfiguration(textStyle: .body).withTraitCollection(traits)
    let ellipsis = try #require(UIImage(systemName: "ellipsis", withConfiguration: symbol))
    actionsTargetWidth = TaskRowLook.moreWidth(glyph: ellipsis.size.width)
    body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
    let footnote = UIImage.SymbolConfiguration(textStyle: .footnote).withTraitCollection(traits)
    repeatGlyph = try #require(UIImage(systemName: "repeat", withConfiguration: footnote)).size.width
  }

  var rows: Range<Int> { Int(frame.minY)..<Int(frame.maxY) }
  var firstLine: Range<Int> { Int(frame.minY)..<Int(frame.minY + 9 + body.lineHeight) }

  /// The words' column of a row at depth zero, less `marks` points of marks beside them.
  func wordsColumns(besides marks: CGFloat) -> Range<Int> {
    Int(content.minX + step)..<Int(content.maxX - actionsTargetWidth - marks)
  }

  /// The words' column's width, padded `padding` points in, less `marks` points of marks beside them.
  func column(besides marks: CGFloat, padding: CGFloat = 0) -> CGFloat {
    content.width - padding - step - actionsTargetWidth - marks
  }

  /// No ink in the 8 points left of `⋯`'s ink (its three dots, the first line's last three runs) on any of the row's
  /// lines: the words and the tag keep their distance.
  func expectNothingNearMore(in ink: Ink, sourceLocation: SourceLocation = #_sourceLocation) {
    let runs = ink.inkColumns(rows: firstLine)
    guard runs.count >= 3 else {
      Issue.record("no `⋯` on the first line: \(runs)", sourceLocation: sourceLocation)
      return
    }
    let dots = runs[runs.count - 3].lowerBound
    let near = ink.inkRows(columns: (dots - 8)..<dots, rows: rows)
    #expect(near.isEmpty, "ink within 8 points of `⋯` (at \(dots)) on rows \(near.prefix(3))…", sourceLocation: sourceLocation)
  }

  /// The words' height at the body style in their column padded `padding` points in, less `marks` points of marks.
  func wordsHeight(_ words: String, besides marks: CGFloat, padding: CGFloat = 0) -> CGFloat {
    let width = column(besides: marks, padding: padding)
    return (words as NSString).boundingRect(
      with: CGSize(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
      attributes: [.font: body], context: nil
    ).height
  }
}
