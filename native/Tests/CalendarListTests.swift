import CoreText
import DaythreadCore
import Testing
import UIKit

@testable import DaythreadUI

private let thursday = LocalDate("2026-11-26")!

private func date(_ value: String) -> LocalDate { LocalDate(value)! }

/// A `CalendarList` in a phone-wide window of the test host's scene, applied with `days`, at the text size `size`.
@MainActor
private struct ShownCalendar {
  let window: UIWindow
  let list: CalendarList

  init(_ days: CalendarDays, size: UIContentSizeCategory = .large, height: CGFloat = 874) throws {
    window = try testWindow(width: 402, height: height)
    window.traitOverrides.preferredContentSizeCategory = size
    // The drawn-pixel test reads ink as darker than a light page.
    window.overrideUserInterfaceStyle = .light
    let root = UIViewController()
    root.view.backgroundColor = .systemBackground
    window.rootViewController = root
    window.makeKeyAndVisible()
    list = CalendarList()
    list.collectionView.frame = root.view.bounds
    list.collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    root.view.addSubview(list.collectionView)
    list.apply(days)
    window.layoutIfNeeded()
  }

  var sections: [CalendarList.Section] { list.dataSource.snapshot().sectionIdentifiers }

  func items(_ section: CalendarList.Section) -> [CalendarList.Item] {
    list.dataSource.snapshot().itemIdentifiers(inSection: section)
  }

  func path(_ item: CalendarList.Item) throws -> IndexPath {
    try #require(list.dataSource.indexPath(for: item), "no index path for \(item)")
  }

  /// The item's cell, scrolled on screen first.
  func cell(_ item: CalendarList.Item) throws -> UICollectionViewCell {
    let itemPath = try path(item)
    list.collectionView.scrollToItem(at: itemPath, at: .top, animated: false)
    window.layoutIfNeeded()
    return try #require(list.collectionView.cellForItem(at: itemPath), "no cell for \(item)")
  }

  func frame(_ item: CalendarList.Item) throws -> CGRect {
    try #require(list.collectionView.layoutAttributesForItem(at: try path(item))).frame
  }

  func close() { window.isHidden = true }
}

private func rowID(_ value: String, _ taskId: String) -> CalendarList.Item {
  .row(CalendarList.RowID(date: date(value), taskId: taskId))
}

/// The Calendar list (§16.3, §16.9): its sections and items, its header and card, what selects, the in-place apply, and
/// what is drawn at the largest text size.
@MainActor
@Suite struct CalendarListTests {
  private func fromThursday(titles: [String: String] = [:]) throws -> CalendarDays {
    try CalendarFixtures.days(from: thursday, today: thursday, titles: titles)
  }

  @Test func the_controls_are_the_first_section_alone() throws {
    let shown = try ShownCalendar(try fromThursday())
    let tenDays = (0..<10).map { CalendarList.Section.day(thursday.adding(days: $0)!) }
    #expect(shown.sections == [.controls] + tenDays)
    #expect(shown.sections.count == 11)
    #expect(shown.items(.controls) == [.controls])
    shown.close()
  }

  @Test func each_day_holds_its_header_card_history_and_rows_in_order() throws {
    let shown = try ShownCalendar(try fromThursday())
    let today = date("2026-11-26")
    let tomorrow = date("2026-11-27")
    let saturday = date("2026-11-28")
    #expect(
      shown.items(.day(today)) == [
        .header(today), .card(today), rowID("2026-11-26", "pack"), rowID("2026-11-26", "bank"),
      ])
    #expect(
      shown.items(.day(tomorrow)) == [
        .header(tomorrow), .card(tomorrow), rowID("2026-11-27", "flights"), rowID("2026-11-27", "passport"),
        rowID("2026-11-27", "rent"),
      ])
    #expect(shown.items(.day(saturday)) == [.header(saturday)])
    shown.list.apply(try CalendarFixtures.days(from: date("2026-11-16"), today: thursday))
    let tuesday = date("2026-11-24")
    let wednesday = date("2026-11-25")
    #expect(shown.items(.day(tuesday)) == [.header(tuesday), .history(tuesday)])
    #expect(shown.items(.day(wednesday)) == [.header(wednesday), .card(wednesday), .history(wednesday)])
    shown.close()
  }

  @Test func a_header_is_the_systems_header_with_its_words() throws {
    let shown = try ShownCalendar(try fromThursday())
    let headerCell = try shown.cell(.header(thursday))
    let content = try #require(headerCell.contentConfiguration as? UIListContentConfiguration)
    let text = try #require(content.attributedText)
    #expect(text.string == "Nov 26 \u{00B7} Today \u{00B7} Thursday")
    let todayRange = (text.string as NSString).range(of: " \u{00B7} Today")
    var effective = NSRange()
    let ink = text.attribute(.foregroundColor, at: todayRange.location, effectiveRange: &effective) as? UIColor
    #expect(ink == .tintColor)
    #expect(NSIntersectionRange(effective, todayRange) == todayRange, "the tint covers \(effective)")
    #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == .label)
    // The weekday at the body's regular weight, as the web's `.weekday`; the date at the header's own (semibold).
    let traits = shown.list.collectionView.traitCollection
    let regular = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
    let weekdayAt = (text.string as NSString).range(of: " \u{00B7} Thursday").location
    let weekdayFont = try #require(text.attribute(.font, at: weekdayAt, effectiveRange: nil) as? UIFont)
    let dateFont = try #require(text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
    #expect(weekdayFont.fontName == regular.fontName, "the weekday is \(weekdayFont.fontName)")
    #expect(weekdayFont.pointSize == regular.pointSize)
    #expect(dateFont.fontName != regular.fontName, "the date is \(dateFont.fontName)")
    #expect(headerCell.accessibilityLabel == "Nov 26, Today, Thursday")
    #expect(headerCell.accessibilityTraits.contains(.header))
    #expect(headerCell.accessibilityTraits.contains(.button))
    shown.close()
  }

  @Test func a_card_is_a_subtitle_cell_on_a_grey_rounded_background() throws {
    let shown = try ShownCalendar(try fromThursday())
    let cardCell = try shown.cell(.card(thursday))
    let content = try #require(cardCell.contentConfiguration as? UIListContentConfiguration)
    #expect(content.text == "Today")
    #expect(content.secondaryText == "Wrote the plan \u{00B7} Called Lu")
    let background = try #require(cardCell.backgroundConfiguration)
    #expect(background.backgroundColor == .secondarySystemBackground)
    #expect(background.cornerRadius == 12)
    let margins = cardCell.directionalLayoutMargins
    #expect(margins.leading > 0)
    #expect(background.backgroundInsets.leading == margins.leading)
    #expect(background.backgroundInsets.trailing == margins.trailing)
    #expect(cardCell.accessibilityLabel == "Today, Wrote the plan \u{00B7} Called Lu")
    #expect(cardCell.accessibilityTraits.contains(.button))
    shown.close()
  }

  /// The web's `.day-empty`: 15 pixels, the secondary ink.
  @Test func a_past_days_history_is_the_subheadline_in_the_secondary_colour() throws {
    let shown = try ShownCalendar(try CalendarFixtures.days(from: date("2026-11-16"), today: thursday))
    let historyCell = try shown.cell(.history(date("2026-11-24")))
    let content = try #require(historyCell.contentConfiguration as? UIListContentConfiguration)
    #expect(content.text == "No page for this day \u{00B7} task history not shown yet.")
    let subheadline = UIFont.preferredFont(
      forTextStyle: .subheadline, compatibleWith: shown.list.collectionView.traitCollection)
    #expect(content.textProperties.font.pointSize == subheadline.pointSize)
    #expect(content.textProperties.font.fontName == subheadline.fontName)
    #expect(content.textProperties.color == .secondaryLabel)
    shown.close()
  }

  /// One to-do planned today and due on a later shown day is a row on each, told apart by the day.
  @Test func a_to_do_listed_on_two_days_has_a_row_on_each() throws {
    let tuesday = date("2026-12-01")
    let twice = try CalendarFixtures.days(from: thursday, today: thursday, due: ["pack": tuesday])
    let shown = try ShownCalendar(twice)
    let packToday = rowID("2026-11-26", "pack")
    let packTuesday = rowID("2026-12-01", "pack")
    #expect(shown.items(.day(thursday)).contains(packToday))
    #expect(shown.items(.day(tuesday)) == [.header(tuesday), packTuesday])
    #expect(packToday != packTuesday)
    #expect(shown.list.look(of: CalendarList.RowID(date: thursday, taskId: "pack"))?.quiet == false)
    #expect(shown.list.look(of: CalendarList.RowID(date: tuesday, taskId: "pack"))?.quiet == true)
    _ = try shown.cell(packTuesday)
    shown.list.apply(try CalendarFixtures.days(from: thursday, today: thursday, titles: ["pack": "Pack the bags"], due: ["pack": tuesday]))
    #expect(shown.list.reconfigured == [packToday, packTuesday])
    shown.close()
  }

  /// A text size change redraws every item, recorded apart from what `apply` redrew.
  @Test func a_text_size_change_redraws_every_item() throws {
    let shown = try ShownCalendar(try fromThursday())
    #expect(shown.list.reconfigured.isEmpty, "joining the window is no apply: \(shown.list.reconfigured.count)")
    shown.window.traitOverrides.preferredContentSizeCategory = .extraExtraLarge
    shown.window.layoutIfNeeded()
    #expect(shown.list.reconfiguredForTraits == shown.list.dataSource.snapshot().itemIdentifiers)
    #expect(shown.list.reconfigured.isEmpty)
    shown.close()
  }

  @Test func only_headers_and_cards_highlight() throws {
    let shown = try ShownCalendar(try fromThursday())
    let kinds: [(CalendarList.Item, Bool)] = [
      (.header(thursday), true), (.card(thursday), true), (.controls, false), (rowID("2026-11-26", "pack"), false),
    ]
    for (each, selects) in kinds {
      #expect(shown.list.selects(each) == selects, "\(each)")
      let highlights = shown.list.collectionView(shown.list.collectionView, shouldHighlightItemAt: try shown.path(each))
      #expect(highlights == selects, "\(each)")
      let selectable = shown.list.collectionView(shown.list.collectionView, shouldSelectItemAt: try shown.path(each))
      #expect(selectable == selects, "\(each)")
    }
    shown.list.apply(try CalendarFixtures.days(from: date("2026-11-16"), today: thursday))
    let history = CalendarList.Item.history(date("2026-11-25"))
    #expect(!shown.list.selects(history))
    #expect(!shown.list.collectionView(shown.list.collectionView, shouldHighlightItemAt: try shown.path(history)))
    #expect(!shown.list.collectionView(shown.list.collectionView, shouldSelectItemAt: try shown.path(history)))
    shown.close()
  }

  @Test func a_tap_on_a_card_reports_it_and_leaves_nothing_selected() async throws {
    let shown = try ShownCalendar(try fromThursday())
    var reported: [CalendarList.Item] = []
    shown.list.onSelect = { reported.append($0) }
    let cardPath = try shown.path(.card(thursday))
    let collection = shown.list.collectionView
    collection.selectItem(at: cardPath, animated: false, scrollPosition: [])
    shown.list.collectionView(collection, didSelectItemAt: cardPath)
    #expect(reported == [.card(thursday)])
    try await soon { collection.indexPathsForSelectedItems?.isEmpty ?? true }
    shown.close()
  }

  @Test func a_tap_on_a_header_reports_it_and_leaves_nothing_selected() async throws {
    let shown = try ShownCalendar(try fromThursday())
    var reported: [CalendarList.Item] = []
    shown.list.onSelect = { reported.append($0) }
    let friday = date("2026-11-27")
    let headerPath = try shown.path(.header(friday))
    let collection = shown.list.collectionView
    collection.selectItem(at: headerPath, animated: false, scrollPosition: [])
    #expect(collection.indexPathsForSelectedItems == [headerPath])
    shown.list.collectionView(collection, didSelectItemAt: headerPath)
    #expect(reported == [.header(friday)])
    try await soon { collection.indexPathsForSelectedItems?.isEmpty ?? true }
    shown.close()
  }

  @Test func an_unopened_days_rows_are_quiet() throws {
    let shown = try ShownCalendar(try fromThursday())
    let ferns = CalendarList.RowID(date: date("2026-11-29"), taskId: "ferns")
    #expect(shown.list.look(of: ferns)?.quiet == true)
    for taskId in ["pack", "bank"] {
      #expect(shown.list.look(of: CalendarList.RowID(date: thursday, taskId: taskId))?.quiet == false, "\(taskId)")
    }
    shown.close()
  }

  @Test func the_same_days_apply_in_place() throws {
    let shown = try ShownCalendar(try fromThursday())
    let applied = shown.list.snapshotsApplied
    shown.list.apply(try fromThursday())
    #expect(shown.list.snapshotsApplied == applied)
    #expect(shown.list.reconfigured.isEmpty)
    shown.list.apply(try fromThursday(titles: ["pack": "Pack the bags"]))
    #expect(shown.list.reconfigured == [rowID("2026-11-26", "pack")])
    #expect(shown.list.snapshotsApplied == applied)
    shown.close()
  }

  @Test func another_today_redraws_every_header() throws {
    let first = date("2026-12-06")
    let before = try CalendarFixtures.days(from: first, today: thursday)
    let after = try CalendarFixtures.days(from: first, today: date("2026-11-27"))
    #expect(before.days == after.days, "every day unopened on both, so equal")
    let shown = try ShownCalendar(before)
    let applied = shown.list.snapshotsApplied
    shown.list.apply(after)
    #expect(shown.list.snapshotsApplied == applied)
    #expect(shown.list.reconfigured == after.days.map { .header($0.date) })
    shown.close()
  }

  /// Friday holding `count` to-dos due that day (`t0` … `t<count-1>`), `t0` titled `firstTitle`; from Thursday.
  private static func crowdedFriday(count: Int, firstTitle: String = "Task 0", leaving: Bool = false) throws
    -> CalendarDays
  {
    let friday = date("2026-11-27")
    let todos = (0..<count).compactMap { index -> JSONValue? in
      if leaving, index == count / 2 { return nil }
      return task("t\(index)", index == 0 ? firstTitle : "Task \(index)", due: friday)
    }
    let world = try copy(pages: [page(thursday, [line("l1", "Wrote the plan")])], tasks: todos)
    return CalendarDays.of(from: thursday, today: thursday, in: world, index: TodoIndex(world, ancestry: true))
  }

  /// What a new reading costs is linear in the rows: a row changed in place is found by its place, and a row leaving
  /// by one lookup a row, never by a search of its day from the first (Task 5 measured 2.4 seconds on a day of 2,910).
  @Test func the_work_of_an_apply_is_linear_in_the_rows() throws {
    let count = 400
    let shown = try ShownCalendar(try Self.crowdedFriday(count: count))
    let applied = shown.list.snapshotsApplied

    let beforeInPlace = shown.list.rowsCompared
    shown.list.apply(try Self.crowdedFriday(count: count, firstTitle: "Task zero"))
    #expect(shown.list.snapshotsApplied == applied, "in place")
    #expect(shown.list.reconfigured == [rowID("2026-11-27", "t0")])
    let inPlace = shown.list.rowsCompared - beforeInPlace
    #expect(inPlace <= 3 * count, "a row changed in place took \(inPlace) comparisons for \(count) rows")

    let beforeLeaving = shown.list.rowsCompared
    shown.list.apply(try Self.crowdedFriday(count: count, firstTitle: "Task zero", leaving: true))
    #expect(shown.list.snapshotsApplied == applied + 1, "a row left")
    #expect(shown.list.reconfigured.isEmpty)
    let leaving = shown.list.rowsCompared - beforeLeaving
    #expect(leaving <= 3 * count, "a row leaving took \(leaving) comparisons for \(count) rows")
    shown.close()
  }

  /// A cell's row is found in one lookup, never by a search of its day from the first: configuring every cell of a
  /// day of 2,910 rows would otherwise search the day once a cell. The look follows every apply, the account reset's
  /// empty days included.
  @Test func a_rows_look_is_found_in_one_lookup() throws {
    let count = 400
    let friday = "2026-11-27"
    let shown = try ShownCalendar(try Self.crowdedFriday(count: count))
    let asked = ["t\(count - 1)", "t0", "t\(count / 2)", "t\(count - 2)", "absent"].map {
      CalendarList.RowID(date: date(friday), taskId: $0)
    }

    let before = shown.list.rowsExaminedForLooks
    let looks = asked.map { shown.list.look(of: $0) }
    let examined = shown.list.rowsExaminedForLooks - before
    #expect(examined <= asked.count, "\(asked.count) looks examined \(examined) rows of \(count)")
    #expect(looks.map { $0?.row.words } == ["Task \(count - 1)", "Task 0", "Task \(count / 2)", "Task \(count - 2)", nil])

    shown.list.apply(try Self.crowdedFriday(count: count, firstTitle: "Task zero"))
    #expect(shown.list.look(of: asked[1])?.row.words == "Task zero")
    shown.list.apply(CalendarDays.none)
    #expect(shown.list.look(of: asked[0]) == nil)
    shown.close()
  }

  @Test func a_new_first_day_applies_one_snapshot() throws {
    let shown = try ShownCalendar(try fromThursday())
    let applied = shown.list.snapshotsApplied
    shown.list.apply(try CalendarFixtures.days(from: date("2026-11-16"), today: thursday))
    #expect(shown.list.snapshotsApplied == applied + 1)
    shown.close()
  }

  @Test func the_row_is_at_least_44_points_and_grows_at_the_largest_size() throws {
    let longDays = try fromThursday(titles: ["bank": CalendarFixtures.sixtyWords])
    let bank = rowID("2026-11-26", "bank")
    let normal = try ShownCalendar(longDays, size: .large)
    _ = ListDrawing.image(of: normal.list.collectionView, clippingCells: true)
    let normalHeight = try normal.frame(bank).height
    #expect(normalHeight >= 44)
    for each in normal.list.dataSource.snapshot().itemIdentifiers {
      guard case .row = each else { continue }
      #expect(try normal.frame(each).height >= 44, "\(each)")
    }
    normal.close()

    let largest = try ShownCalendar(longDays, size: .accessibilityExtraExtraExtraLarge)
    _ = ListDrawing.image(of: largest.list.collectionView, clippingCells: true)
    #expect(try largest.frame(bank).height > normalHeight)
    largest.close()
  }

  @Test func the_controls_change_alone() throws {
    let shown = try ShownCalendar(try fromThursday())
    shown.list.controls.showsToday = true
    #expect(shown.list.reconfigured == [.controls])
    shown.close()
  }

  // MARK: What is drawn

  /// At the default size the three fit the phone's width: one band of ink, `Earlier`, `Later` and `Today` side by side.
  @Test func at_the_default_size_the_controls_are_a_row() throws {
    let shown = try ShownCalendar(try fromThursday())
    shown.list.controls.showsToday = true
    let drawnBands = try Self.bands(of: .controls, in: shown)
    #expect(drawnBands.count == 1, "bands: \(drawnBands)")
    shown.close()
  }

  @Test func at_the_largest_size_what_is_drawn_is_whole() throws {
    let shown = try ShownCalendar(
      try fromThursday(titles: ["bank": CalendarFixtures.sixtyWords]), size: .accessibilityExtraExtraExtraLarge)
    let collection = shown.list.collectionView
    let traits = collection.traitCollection
    let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
    let symbol = UIImage.SymbolConfiguration(textStyle: .body, scale: .medium).withTraitCollection(traits)
    let glyph = try #require(UIImage(systemName: "square", withConfiguration: symbol)).size.width
    let free = try Ink.ofEveryCellClippedOrNot(collection)

    // `bank`'s row: the words in the column the square leaves, down to their last line; the tag under them.
    let bank = rowID("2026-11-26", "bank")
    let bankFrame = try shown.frame(bank)
    let margins = try shown.cell(bank).directionalLayoutMargins
    let leading = bankFrame.minX + margins.leading + glyph + CalendarTaskRowLook.squareGap
    let trailing = bankFrame.maxX - margins.trailing
    // An estimate: the words' height as Foundation lays them out in the column the frames give. It assumes SwiftUI
    // breaks the lines where Foundation does (by word, the same font and width); were SwiftUI to use more lines, the
    // last-line and tag windows below would read a line too high.
    let needed = (CalendarFixtures.sixtyWords as NSString).boundingRect(
      with: CGSize(width: trailing - leading, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
      attributes: [.font: body], context: nil
    ).height
    let wordsEnd = bankFrame.minY + 9 + needed
    #expect(bankFrame.height >= needed + 18, "the row is \(bankFrame.height) tall, its words need \(needed)")
    let wordsColumns = Int(leading)..<Int(trailing)
    let lastLine = Int(wordsEnd - body.lineHeight)..<Int(wordsEnd)
    #expect(!free.inkRows(columns: wordsColumns, rows: lastLine).isEmpty, "the words' last line is not drawn")

    // Empty, not a trap, when the row is shorter than its words.
    let tagRows = Int(wordsEnd)..<max(Int(wordsEnd), Int(bankFrame.maxY))
    let tagInk = free.inkColumns(rows: tagRows)
    let tagStart = try #require(tagInk.first, "no tag drawn under the words").lowerBound
    let wordsStart = try #require(
      free.inkColumns(rows: Int(bankFrame.minY)..<Int(wordsEnd)).first { CGFloat($0.lowerBound) >= leading - 2 }
    ).lowerBound
    // Ink starts at each glyph's own side bearing (the tag's first letter in the footnote, the words' first in the
    // body, read from the strings drawn): the edges where the two are laid out are compared.
    let bankLook = try #require(shown.list.look(of: CalendarList.RowID(date: thursday, taskId: "bank")))
    let tagWords = try #require(bankLook.tag)
    let footnote = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traits)
    let tagEdge = CGFloat(tagStart) - Self.leftBearing(of: String(tagWords.prefix(1)), in: footnote)
    let wordsEdge = CGFloat(wordsStart) - Self.leftBearing(of: String(bankLook.row.words.prefix(1)), in: body)
    #expect(abs(tagEdge - wordsEdge) <= 1, "the tag starts at \(tagStart), the words at \(wordsStart) (ink)")

    // The first line: the square's ink, at least 6 points of nothing, then the words' first letter.
    let firstLine = Int(bankFrame.minY)..<Int(bankFrame.minY + 9 + body.lineHeight)
    let runs = free.inkColumns(rows: firstLine)
    try #require(runs.count >= 2, "runs: \(runs)")
    #expect(runs[1].lowerBound - runs[0].upperBound >= 6, "runs: \(runs)")

    // The controls: three bands of ink one under another; with `Today` hidden, the first two alone, and the column
    // takes no room for it.
    shown.list.controls.showsToday = true
    let withToday = try Self.bands(of: .controls, in: shown)
    let heightWithToday = try shown.frame(.controls).height
    #expect(withToday.count == 3, "bands: \(withToday)")
    for (upper, lower) in zip(withToday, withToday.dropFirst()) {
      #expect(upper.upperBound <= lower.lowerBound, "bands overlap: \(withToday)")
    }
    shown.list.controls.showsToday = false
    let withoutToday = try Self.bands(of: .controls, in: shown)
    let heightWithoutToday = try shown.frame(.controls).height
    #expect(withoutToday == Array(withToday.prefix(2)), "bands: \(withoutToday) against \(withToday)")
    #expect(
      heightWithoutToday < heightWithToday,
      "the controls are \(heightWithoutToday) tall with `Today` hidden, \(heightWithToday) with it")
    shown.close()
  }

  /// How far right of where it is laid out a character's ink starts.
  private static func leftBearing(of character: String, in font: UIFont) -> CGFloat {
    var units = Array(character.utf16)
    var glyphs = [CGGlyph](repeating: 0, count: units.count)
    CTFontGetGlyphsForCharacters(font as CTFont, &units, &glyphs, units.count)
    return CTFontGetBoundingRectsForGlyphs(font as CTFont, .horizontal, &glyphs, nil, 1).minX
  }

  /// The runs of inked rows across the item's cell, top to bottom, in the list's content coordinates.
  private static func bands(of item: CalendarList.Item, in shown: ShownCalendar) throws -> [Range<Int>] {
    let drawing = try Ink.ofEveryCellClippedOrNot(shown.list.collectionView)
    let cellFrame = try shown.frame(item)
    let inked = drawing.inkRows(
      columns: Int(cellFrame.minX)..<Int(cellFrame.maxX), rows: Int(cellFrame.minY)..<Int(cellFrame.maxY))
    var runs: [Range<Int>] = []
    for y in inked {
      if let last = runs.last, last.upperBound == y {
        runs[runs.count - 1] = last.lowerBound..<(y + 1)
      } else {
        runs.append(y..<(y + 1))
      }
    }
    return runs
  }
}
