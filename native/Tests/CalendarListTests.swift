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
    #expect(cardCell.accessibilityLabel == "Today, Wrote the plan \u{00B7} Called Lu")
    #expect(cardCell.accessibilityTraits.contains(.button))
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
    }
    shown.list.apply(try CalendarFixtures.days(from: date("2026-11-16"), today: thursday))
    let history = CalendarList.Item.history(date("2026-11-25"))
    #expect(!shown.list.selects(history))
    #expect(!shown.list.collectionView(shown.list.collectionView, shouldHighlightItemAt: try shown.path(history)))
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
    let leading = bankFrame.minX + margins.leading + CalendarTaskRowLook.squareTarget(glyph: glyph)
    let trailing = bankFrame.maxX - margins.trailing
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
    // Ink starts at each glyph's own side bearing (`D` in the footnote, `w` in the body): the edges where the two are
    // laid out are compared.
    let footnote = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traits)
    let tagEdge = CGFloat(tagStart) - Self.leftBearing(of: "D", in: footnote)
    let wordsEdge = CGFloat(wordsStart) - Self.leftBearing(of: "w", in: body)
    #expect(abs(tagEdge - wordsEdge) <= 1, "the tag starts at \(tagStart), the words at \(wordsStart) (ink)")

    // The first line: the square's ink, at least 6 points of nothing, then the words' first letter.
    let firstLine = Int(bankFrame.minY)..<Int(bankFrame.minY + 9 + body.lineHeight)
    let runs = free.inkColumns(rows: firstLine)
    try #require(runs.count >= 2, "runs: \(runs)")
    #expect(runs[1].lowerBound - runs[0].upperBound >= 6, "runs: \(runs)")

    // The controls: three bands of ink one under another, `Today`'s blank while it is not drawn.
    shown.list.controls.showsToday = true
    let withToday = try Self.bands(of: .controls, in: shown)
    #expect(withToday.count == 3, "bands: \(withToday)")
    for (upper, lower) in zip(withToday, withToday.dropFirst()) {
      #expect(upper.upperBound <= lower.lowerBound, "bands overlap: \(withToday)")
    }
    shown.list.controls.showsToday = false
    let withoutToday = try Self.bands(of: .controls, in: shown)
    #expect(withoutToday == Array(withToday.prefix(2)), "bands: \(withoutToday) against \(withToday)")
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

/// An image's pixels, one per point, as RGBA bytes, read for ink: anything clearly darker than the light page.
/// (`TasksListTests`' reading, which is private to that file.)
private struct Ink {
  let bytes: [UInt8]
  let width: Int
  let height: Int

  init(_ image: UIImage) throws {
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
  }

  /// The list drawn with every cell clipped to its bounds and not, which must be the same pixels (nothing of a cell
  /// lies outside it); the unclipped drawing.
  @MainActor
  static func ofEveryCellClippedOrNot(
    _ list: UICollectionView, sourceLocation: SourceLocation = #_sourceLocation
  ) throws -> Ink {
    let clipped = try Ink(ListDrawing.image(of: list, clippingCells: true))
    let free = try Ink(ListDrawing.image(of: list, clippingCells: false))
    #expect(clipped.bytes == free.bytes, "a cell draws outside itself", sourceLocation: sourceLocation)
    return free
  }

  private func inked(_ x: Int, _ y: Int) -> Bool {
    let i = (y * width + x) * 4
    let luminance = 0.2126 * Double(bytes[i]) + 0.7152 * Double(bytes[i + 1]) + 0.0722 * Double(bytes[i + 2])
    return luminance / 255 < 0.75
  }

  /// The rows among `rows` that hold ink in `columns`.
  func inkRows(columns: Range<Int>, rows: Range<Int>) -> [Int] {
    let xs = max(0, columns.lowerBound)..<min(width, max(columns.lowerBound, columns.upperBound))
    let ys = max(0, rows.lowerBound)..<min(height, max(rows.lowerBound, rows.upperBound))
    return ys.filter { y in xs.contains { inked($0, y) } }
  }

  /// The runs of inked columns across `rows`, left to right.
  func inkColumns(rows: Range<Int>) -> [Range<Int>] {
    let ys = max(0, rows.lowerBound)..<min(height, max(rows.lowerBound, rows.upperBound))
    var runs: [Range<Int>] = []
    var start: Int?
    for x in 0..<width {
      let ink = ys.contains { inked(x, $0) }
      if ink, start == nil { start = x }
      if !ink, let first = start {
        runs.append(first..<x)
        start = nil
      }
    }
    if let first = start { runs.append(first..<width) }
    return runs
  }
}
