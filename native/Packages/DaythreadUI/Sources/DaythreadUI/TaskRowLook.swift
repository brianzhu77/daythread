import DaythreadCore
import Foundation

/// How a Tasks row is drawn now (§15.3), from its row and the screen's state: no UIKit.
struct TaskRowLook: Equatable, Sendable {
  enum Ink: Equatable, Sendable { case label, secondary, tertiary }

  let row: TaskLists.Row
  /// Ticked and held: the circle filled, the words struck in the tertiary colour, no repeat mark.
  let drawnDone: Bool
  /// Its to-do's action (or Undo) is out on this screen: the words in the tertiary colour.
  let acting: Bool
  /// `⋯`, the swipe, the context menu and the custom actions are offered (not held, no action out anywhere).
  let actionsEnabled: Bool
  /// Its `Blocked by` line went and is kept, drawn empty, until he scrolls (D23): the words it had, nil when none is.
  let keptBlockedLine: String?
  let accessibilitySize: Bool
  /// One outline step in points (`step(circleWidth:)`).
  let step: CGFloat

  /// Drawn done > acting > set aside > the label.
  var wordsInk: Ink {
    if drawnDone || acting { return .tertiary }
    return row.setAside ? .secondary : .label
  }

  var struck: Bool { drawnDone }

  /// `circle`, or `checkmark.circle.fill` when drawn done (the symbol replace transition between them is seen only).
  var circleSymbol: String { drawnDone ? "checkmark.circle.fill" : "circle" }

  var showsRepeat: Bool { row.repeatName != nil && !drawnDone }

  /// The tag's words (`row.tag`), nil when none; the system's red when `tagIsRed`, else the secondary colour.
  var tag: String? { row.tag }

  var tagIsRed: Bool { row.tag != nil && row.tagPassed }

  /// ` · Not today` after the tag: an Upcoming row set aside only (`tasks-screen.tsx:119`), never a `Not today` row's.
  var showsNotTodayMark: Bool { row.id.view == .upcoming && row.setAside }

  /// `↳ <parent>` (U+21B3 and a space), nil when none.
  var parentLine: String? { row.parentWords.map { "\u{21B3} \($0)" } }

  /// What the `Blocked by` line is (§17.4, Questions 10): one blocker whose line is on a live day page, a button; several,
  /// a menu of their titles in link order, one that cannot open disabled; one that cannot open, words; a kept line, an
  /// empty line and no control.
  var blockedControl: BlockedControl {
    guard let words = row.blockedBy else { return keptBlockedLine.map(BlockedControl.kept) ?? .noLine }
    if row.blockers.count > 1 {
      return .several(
        words,
        items: row.blockers.map { blocker in
          BlockedControl.Item(
            title: blocker.words, opens: blocker.opens.map { BlockedControl.Opens(day: $0.day, blockId: $0.blockId) })
        })
    }
    guard let opens = row.blockers.first?.opens else { return .words(words) }
    return .one(words, day: opens.day, blockId: opens.blockId)
  }

  /// The tag (and ` · Not today`) under the words, at the words' leading edge (D6), the repeat mark after it on
  /// that line.
  var tagUnderWords: Bool { accessibilitySize }

  /// One outline level from the accessibility sizes: the day page editor's own indentation
  /// (`DocumentViewController.indentationWidth`, internal to DaythreadEditor). There the circle's width (about 78 points
  /// at the largest size) would leave a sub-task's words a few letters a line.
  static let accessibilityLevel: CGFloat = 20

  /// One step a level below the accessibility sizes, so a sub-task's circle stands under its parent's words; 20 points
  /// a level from them. Depth is not capped (the web's).
  var leadingPadding: CGFloat { CGFloat(row.depth) * (accessibilitySize ? Self.accessibilityLevel : step) }

  var circleValue: String { drawnDone ? "done" : "not done" }

  /// The words' VoiceOver label; the repeat's name is the mark's own (`row.repeatName`).
  var spoken: String { row.spoken }

  /// The menu's items flattened, in its order: VoiceOver's custom actions. Empty when not `actionsEnabled`.
  func customActions(of menu: RowMenu) -> [RowMenu.Item] {
    actionsEnabled ? menu.groups.flatMap(\.items) : []
  }

  /// The menu's `Repeat…` item (the last group's, action `.editRepeat`), which the mark's tap chooses; nil when none.
  func repeatItem(of menu: RowMenu) -> RowMenu.Item? {
    menu.groups.last?.items.first { $0.action == .editRepeat }
  }

  /// The mark's button is enabled when the row's actions are (held, or an action out: the system's dimmed look).
  var markEnabled: Bool { actionsEnabled }

  /// The mark's target width: the `repeat` glyph at the footnote's size and `moreInset` each side (D46); its height is
  /// at least 44 points, as `⋯`'s.
  static func repeatMarkWidth(glyph: CGFloat) -> CGFloat { glyph + 2 * moreInset }

  /// `max(44, circleWidth)`: `TodoBlockCell`'s target rule, the circle's width at the body style for the text size.
  static func step(circleWidth: CGFloat) -> CGFloat { max(44, circleWidth) }

  /// The room `⋯`'s target keeps each side of its glyph: at the largest sizes the glyph alone is wider than 44 points,
  /// and the words ran into its ink.
  static let moreInset: CGFloat = 8

  /// `⋯`'s target width for the `ellipsis` glyph's width at the body style: the glyph and `moreInset` each side, never
  /// under 44. The view draws it; `TasksList.sourceRect` anchors on it.
  static func moreWidth(glyph: CGFloat) -> CGFloat { max(44, glyph + 2 * moreInset) }
}

/// A Tasks row's `Blocked by` line as drawn (`TaskRowLook.blockedControl`). Its `==` is written by hand so block ids
/// compare by code units (JavaScript's `===`), never by `String`'s canonical equality.
enum BlockedControl: Equatable, Sendable {
  /// Where a tap opens a blocker: its line on that day's page.
  struct Opens: Equatable, Sendable {
    let day: LocalDate
    let blockId: String

    static func == (lhs: Opens, rhs: Opens) -> Bool {
      lhs.day == rhs.day && lhs.blockId.utf16.elementsEqual(rhs.blockId.utf16)
    }
  }

  /// A menu item: the blocker's title as stored; nil `opens` draws it disabled.
  struct Item: Equatable, Sendable {
    let title: String
    let opens: Opens?
  }

  /// No line.
  case noLine
  /// A line kept empty until he scrolls (D23): its height, no control. The words it had are laid out hidden, so the
  /// height holds where they wrapped.
  case kept(String)
  /// One blocker whose line cannot open: static text.
  case words(String)
  case one(String, day: LocalDate, blockId: String)
  case several(String, items: [Item])

  static func == (lhs: BlockedControl, rhs: BlockedControl) -> Bool {
    switch (lhs, rhs) {
    case (.noLine, .noLine): true
    case (.kept(let a), .kept(let b)): a == b
    case (.words(let a), .words(let b)): a == b
    case (.one(let a, let aDay, let aBlock), .one(let b, let bDay, let bBlock)):
      a == b && Opens(day: aDay, blockId: aBlock) == Opens(day: bDay, blockId: bBlock)
    case (.several(let a, let aItems), .several(let b, let bItems)): a == b && aItems == bItems
    default: false
    }
  }
}
