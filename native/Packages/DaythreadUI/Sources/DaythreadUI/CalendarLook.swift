import DaythreadCore
import Foundation

/// How a Calendar row is drawn (§16.4): no UIKit.
struct CalendarTaskRowLook: Equatable, Sendable {
  enum Ink: Equatable, Sendable { case label, secondary, tertiary, quaternary }

  let row: CalendarTasks.Row
  /// The rows of an unopened day on the Calendar; false everywhere else (the day screen's later-day rows included).
  let quiet: Bool
  let accessibilitySize: Bool

  /// The web's `.calendar-day.is-future .calendar-task` greys an unopened day's words (`styles.css:1206`).
  var wordsInk: Ink { quiet ? .secondary : .label }

  /// The web's `--check` border, `--separator` on an unopened day (`styles.css:847, 1207`).
  var squareInk: Ink { quiet ? .quaternary : .tertiary }

  /// The tag's words, nil when none.
  var tag: String? { row.tag }

  /// The system's red when the to-do's Due date has passed, else the secondary colour.
  var tagIsRed: Bool { row.tag != nil && row.tagPassed }

  /// From the accessibility sizes the tag goes under the words, at their leading edge (D6).
  var tagUnderWords: Bool { accessibilitySize }

  /// `Buy paint, Due Fri`: the words, then the tag; the square is not read.
  var spoken: String { row.spoken }

  /// The web's gap between the square and the words (`.calendar-task`'s `gap: 10px`, `styles.css:846`). The square
  /// stands at the row's leading edge, where the day's header starts, as the web's.
  static let squareGap: CGFloat = 10
}

/// How a day's header and card are drawn (§16.3): no UIKit.
enum CalendarDayLook {
  enum Ink: Equatable, Sendable { case label, tint, secondary }

  /// The system header's own weight (semibold, measured), semibold whatever the header's, or the body's regular weight,
  /// lighter than the header: the web's `.day-header`, `.relative` and `.weekday` (`styles.css:831, 840, 842`).
  enum Weight: Equatable, Sendable { case header, semibold, regular }

  struct Part: Equatable, Sendable {
    let text: String
    let ink: Ink
    let weight: Weight
  }

  /// `Dec 5` (label, the header's own weight), then ` · Today` (tint, semibold) or ` · Tomorrow` / ` · Yesterday`
  /// (secondary, semibold), then ` · Saturday` (secondary, regular). Unopened: every part secondary.
  static func header(of day: CalendarDays.Day) -> [Part] {
    let quiet = day.unopened
    var parts = [Part(text: day.monthDay, ink: quiet ? .secondary : .label, weight: .header)]
    if let relative = day.relative {
      let ink: Ink = quiet ? .secondary : (relative == .today ? .tint : .secondary)
      parts.append(Part(text: " \u{00B7} \(relative.word)", ink: ink, weight: .semibold))
    }
    parts.append(Part(text: " \u{00B7} \(day.weekday)", ink: .secondary, weight: .regular))
    return parts
  }

  /// "Today, Wrote the plan · Called Lu": the card's title, then its preview.
  static func spokenCard(_ card: CalendarDays.Card) -> String { "\(card.title), \(card.preview)" }
}
