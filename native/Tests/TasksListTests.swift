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
    #expect(configuration.text == "Nothing set aside.")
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
      let swipe = try #require(shown.list.swipe(of: try TasksFixtures.item(taskId, in: shownLists)))
      #expect(swipe.actions.map(\.title) == [first, "More"], "\(taskId)")
      #expect(!swipe.performsFirstActionWithFullSwipe)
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
    #expect(context.children.count == 2)
    let first = try #require(context.children.first as? UIMenu)
    #expect(first.options.contains(.displayInline))
    #expect(titles(first) == ["Plan today"])
    let another = try #require(context.children.last as? UIMenu)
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

  @Test func a_choice_reports_the_item_and_the_lists_today() throws {
    let shownLists = try TasksFixtures.lists(.open)
    let shown = try ShownList(shownLists)
    let reports = Reports(shown.list)
    let read = try TasksFixtures.item("read", in: shownLists)
    let swipe = try #require(shown.list.swipe(of: read))
    swipe.actions[0].handler(swipe.actions[0], UIView()) { _ in }
    #expect(reports.choices.count == 1)
    #expect(reports.choices.first?.0 == read)
    #expect(reports.choices.first?.1.action == .bringToToday)
    #expect(reports.choices.first?.1.title == "Plan today")
    #expect(reports.choices.first?.2 == TasksFixtures.today)
    swipe.actions[1].handler(swipe.actions[1], UIView()) { _ in }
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

    let another = try #require(try #require(shown.list.contextMenu(of: read)).children.last as? UIMenu)
    let nextWeek = try #require(another.children.compactMap { $0 as? UIAction }.first { $0.title.hasPrefix("Next week") })
    nextWeek.performWithSender(nil, target: nil)
    #expect(reports.choices.count == 2)
    #expect(reports.choices.last?.1.action == .move(LocalDate("2026-11-30")!))
    #expect(reports.choices.last?.2 == TasksFixtures.today)

    shown.list.state.held = ["read": .done]
    shown.list.perform(tomorrow, on: read)
    shown.list.state = TasksList.State(actionsEnabled: false)
    shown.list.perform(tomorrow, on: read)
    shown.list.state = TasksList.State()
    let notInTheMenu = try #require(
      shownLists.menus[try TasksFixtures.listed("pack", in: shownLists).menuKey]?.groups.first?.items.first)
    // `pack` is planned today: its first item is `Not today`, which `read`'s menu does not hold.
    #expect(notInTheMenu.title == "Not today")
    shown.list.perform(notInTheMenu, on: read)
    // The same action under another title is another item.
    let bringBack = try #require(try TasksFixtures.lists(.notToday).menus.values.first?.groups.first?.items.first)
    shown.list.perform(bringBack, on: read)
    #expect(reports.choices.count == 2)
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

    let largest = try ShownList(shownLists, size: .accessibilityExtraExtraExtraLarge, height: 3_400)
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
  }

  // MARK: What VoiceOver is handed

  @Test func voiceover_meets_the_circle_the_words_with_the_menus_items_in_order_and_more() throws {
    let shownLists = try TasksFixtures.lists(.today)
    let shown = try ShownList(shownLists)
    let pack = try TasksFixtures.item("pack", in: shownLists)
    let found = accessibilityElements(in: try shown.cell(.row(pack)))
    #expect(found.map(\.accessibilityLabel) == ["Mark Pack the bag done", "Pack the bag", "Actions for Pack the bag"])
    #expect(found.first?.accessibilityValue == "not done")
    #expect(
      found.dropFirst().first?.accessibilityCustomActions?.map(\.name) == [
        "Not today", "Tomorrow · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…",
      ])
    shown.close()
  }

  // MARK: What is drawn at the largest size

  @Test func at_the_largest_size_nothing_is_cut_and_the_words_keep_a_gap_after_the_circle() throws {
    let long = (1...60).map { "word\($0)" }.joined(separator: " ")
    let world = try TasksFixtures.workspace(changing: ["pack": ["title": .string(long)]])
    let shownLists = try TasksFixtures.lists(.today, in: world)
    let pack = try TasksFixtures.item("pack", in: shownLists)
    let shown = try ShownList(shownLists, size: .accessibilityExtraExtraExtraLarge, height: 3_400)
    let packCell = try shown.cell(.row(pack))
    let frame = packCell.frame

    // Clipped to each cell or not, the list draws the same pixels: nothing of a row lies outside its cell.
    let clipped = try Pixels(of: shown.list.collectionView, clippingCells: true)
    let free = try Pixels(of: shown.list.collectionView, clippingCells: false)
    #expect(clipped.bytes == free.bytes, "a row draws outside its cell at AX5")

    // The words are drawn down to their last line: the text's own height at the size, in the column it has.
    let traits = shown.list.collectionView.traitCollection
    let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
    let step = try #require(shown.list.look(of: pack)).step
    let content = frame.inset(by: packCell.layoutMargins)
    let column = content.width - step - 44
    let needed = (long as NSString).boundingRect(
      with: CGSize(width: column, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
      attributes: [.font: body], context: nil
    ).height
    #expect(frame.height >= needed + 18, "the row is \(frame.height) tall, its words need \(needed)")
    let wordsInk = try #require(free.inkRows(x: Int(content.minX + step)..<Int(content.maxX - 44), in: frame).last)
    #expect(CGFloat(wordsInk) >= frame.minY + 9 + needed - body.lineHeight, "the last line is not drawn")

    // On the first line: the circle's ink, a gap, then the words' first letter; `⋯`'s ink inside the content.
    let firstLine = Int(frame.minY)..<Int(frame.minY + 9 + body.lineHeight)
    let runs = free.inkColumns(rows: firstLine, in: frame)
    try #require(runs.count >= 3, "runs: \(runs)")
    #expect(runs[1].lowerBound - runs[0].upperBound >= 6, "the words start \(runs[1].lowerBound - runs[0].upperBound) after the circle")
    #expect(CGFloat(try #require(runs.last).upperBound) <= content.maxX + 1, "⋯ is drawn past the content: \(runs)")
    shown.close()
  }
}

/// The accessibility elements under `object`, in the order VoiceOver walks them: an element stops the walk; a
/// container's listed elements, its counted ones, or a view's subviews, in that order.
@MainActor
private func accessibilityElements(in object: NSObject) -> [NSObject] {
  if let view = object as? UIView, view.isHidden { return [] }
  if object.accessibilityElementsHidden { return [] }
  if object.isAccessibilityElement { return [object] }
  var children: [NSObject] = []
  if let listed = object.accessibilityElements as? [NSObject] {
    children = listed
  } else {
    let count = object.accessibilityElementCount()
    if count != NSNotFound, count > 0 {
      children = (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }
    } else if let view = object as? UIView {
      children = view.subviews
    }
  }
  return children.flatMap { accessibilityElements(in: $0) }
}

/// A view's pixels, one per point, as RGBA bytes, drawn with its visible cells clipped to their bounds or not.
@MainActor
private struct Pixels {
  let bytes: [UInt8]
  let width: Int
  let height: Int

  init(of list: UICollectionView, clippingCells clip: Bool) throws {
    for cell in list.visibleCells {
      cell.clipsToBounds = clip
      cell.contentView.clipsToBounds = clip
    }
    list.layoutIfNeeded()
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let image = UIGraphicsImageRenderer(bounds: list.bounds, format: format).image { _ in
      _ = list.drawHierarchy(in: list.bounds, afterScreenUpdates: true)
    }
    let cg = try #require(image.cgImage)
    width = cg.width
    height = cg.height
    var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
    try bytes.withUnsafeMutableBytes { buffer in
      let context = try #require(
        CGContext(
          data: buffer.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
          bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
    }
    self.bytes = bytes
    // The list's own offset: its frame's rows are its content's, less what is scrolled.
    offset = list.contentOffset.y
  }

  private let offset: CGFloat

  /// Anything clearly darker than the light page.
  private func inked(_ x: Int, _ y: Int) -> Bool {
    let i = (y * width + x) * 4
    let luminance = 0.2126 * Double(bytes[i]) + 0.7152 * Double(bytes[i + 1]) + 0.0722 * Double(bytes[i + 2])
    return luminance / 255 < 0.75
  }

  /// The rows (in the list's content coordinates) of `frame` that hold ink in the columns `x`.
  func inkRows(x: Range<Int>, in frame: CGRect) -> [Int] {
    let top = max(0, Int(frame.minY - offset))
    let bottom = min(height, Int(frame.maxY - offset))
    let columns = max(0, x.lowerBound)..<min(width, x.upperBound)
    return (top..<max(top, bottom)).filter { y in columns.contains { inked($0, y) } }.map { $0 + Int(offset) }
  }

  /// The runs of inked columns across the rows `rows` (content coordinates) of `frame`, left to right.
  func inkColumns(rows: Range<Int>, in frame: CGRect) -> [Range<Int>] {
    let ys = max(0, rows.lowerBound - Int(offset))..<min(height, rows.upperBound - Int(offset))
    var runs: [Range<Int>] = []
    var start: Int?
    for x in max(0, Int(frame.minX))..<min(width, Int(frame.maxX)) {
      let ink = ys.contains { inked(x, $0) }
      if ink, start == nil { start = x }
      if !ink, let first = start {
        runs.append(first..<x)
        start = nil
      }
    }
    if let first = start { runs.append(first..<min(width, Int(frame.maxX))) }
    return runs
  }
}
