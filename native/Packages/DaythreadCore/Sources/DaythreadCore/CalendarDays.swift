/// The Calendar's days as the screen draws them (`calendarDays`, `src/components/calendar-days.ts`): strings, dates,
/// ids and rows only.
public struct CalendarDays: Hashable, Sendable {
  /// Days shown per screen (`DAYS_SHOWN`).
  public static let daysShown = 10
  public static let loading = "Loading calendar…"
  /// A past day's sentences (`historyWords`): without the history an empty past day would read as "nothing was planned".
  public static let historyWithPage = "Task history not shown yet."
  public static let historyWithoutPage = "No page for this day · task history not shown yet."

  /// `relativeWord`.
  public enum Relative: Hashable, Sendable {
    case today, tomorrow, yesterday

    public var word: String {
      switch self {
      case .today: "Today"
      case .tomorrow: "Tomorrow"
      case .yesterday: "Yesterday"
      }
    }

    init?(_ date: LocalDate, today: LocalDate) {
      switch today.days(to: date) {
      case 0: self = .today
      case 1: self = .tomorrow
      case -1: self = .yesterday
      default: return nil
      }
    }
  }

  public struct Card: Hashable, Sendable {
    /// `cardTitle`: the relative word, else the short weekday (`Sat`).
    public let title: String
    /// `cardPreview`: the page's first two written lines, cut at 160 code units.
    public let preview: String
  }

  public struct Day: Hashable, Sendable {
    public let date: LocalDate
    /// `Dec 5`.
    public let monthDay: String
    public let relative: Relative?
    /// `Saturday`.
    public let weekday: String
    /// A day after today without a live page.
    public let unopened: Bool
    /// The live page's, when its preview is not empty.
    public let card: Card?
    /// A day before today's sentence; nil for today and later.
    public let history: String?
    /// Today's and later days' to-dos (`getCalendarTasks`); none before today.
    public let rows: [CalendarTasks.Row]

    /// `Dec 5, Today, Saturday`; `Dec 6, Sunday` with no relative word.
    public var spokenHeader: String {
      [monthDay, relative?.word, weekday].compactMap { $0 }.joined(separator: ", ")
    }
  }

  public let from: LocalDate
  public let today: LocalDate
  /// `from`, then the next nine (fewer only where `LocalDate.adding` gives none).
  public let days: [Day]

  /// No day at all: what the Calendar list holds between two accounts' days (`of` on an empty workspace still gives ten
  /// days).
  public static let none = CalendarDays(from: epoch, today: epoch, days: [])

  // A literal every `LocalDate` accepts.
  private static let epoch = LocalDate("1970-01-01")!

  /// `index` is built from `workspace` with `ancestry`: its `dayPageId(on:)` is the web's `dayPage`, an empty trash
  /// stamp live, and the card's page is taken by its place, so no day searches the pages.
  public static func of(from: LocalDate, today: LocalDate, in workspace: Workspace, index: TodoIndex) -> CalendarDays {
    assert(index.hasAncestry, "the Calendar reads day pages and plan rows, which only an index with ancestry records")
    var days: [Day] = []
    var date: LocalDate? = from
    while let shown = date, days.count < daysShown {
      days.append(day(shown, today: today, in: workspace, index: index))
      date = shown.adding(days: 1)
    }
    return CalendarDays(from: from, today: today, days: days)
  }

  /// The index's day page, taken by its place. An index of another workspace is the caller's mistake: a place out of
  /// range, or one holding a page of another id, reads as no page rather than a crash or another page's card.
  private static func livePage(on date: LocalDate, in workspace: Workspace, index: TodoIndex) -> Page? {
    guard let position = index.dayPagePosition(on: date), let id = index.dayPageId(on: date),
      workspace.pages.indices.contains(position)
    else { return nil }
    let page = workspace.pages[position]
    return page.id.hasSameCodeUnits(as: id) ? page : nil
  }

  private static func day(_ date: LocalDate, today: LocalDate, in workspace: Workspace, index: TodoIndex) -> Day {
    let page = Self.livePage(on: date, in: workspace, index: index)
    let preview = page.map { PagePreview.of($0, lines: 2, max: 160) } ?? ""
    let relative = Relative(date, today: today)
    let past = date < today
    return Day(
      date: date, monthDay: DayWords.monthDay(date), relative: relative, weekday: DayWords.fullWeekday(date),
      unopened: today < date && page == nil,
      card: preview.isEmpty ? nil : Card(title: relative?.word ?? DayWords.weekday(date), preview: preview),
      history: past ? (page == nil ? historyWithoutPage : historyWithPage) : nil,
      rows: past ? [] : CalendarTasks.rows(on: date, index: index, today: today))
  }
}
