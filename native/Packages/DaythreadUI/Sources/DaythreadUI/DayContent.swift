import DaythreadCore

/// What the day screen shows for a date (`native-phase-1.md` §6).
enum DayContent: Equatable {
  /// The day's live page.
  case page(Page)
  /// Today, no page and none in Trash: the engine is asking the server for it.
  case askingForToday
  /// A past day with no page. Opening it does not make one.
  case noPage
  /// A future day with no live page, its page in Trash or not (the web's order).
  case notYet
  /// Today's or an earlier day's page that went to Trash last.
  case inTrash(Page)

  /// The Core's `DayState` (the web's `dayScreenState`), with `make` split: today is asked for, an earlier day is not
  /// made by opening it (§6). A page in Trash is his to restore or start again, today too: the engine does not ask for
  /// one then.
  static func content(for date: LocalDate, today: LocalDate, in workspace: Workspace) -> DayContent {
    switch DayState.of(date, today: today, in: workspace) {
    case .page(let page): .page(page)
    case .future: .notYet
    case .trash(let page): .inTrash(page)
    case .make: date == today ? .askingForToday : .noPage
    }
  }
}

/// Which ways to other days a date offers.
struct DayNavigation: Equatable {
  /// False from today on: as on the web, a future day is reached only from the calendar.
  let canGoNext: Bool
  /// False on today.
  let showsToday: Bool

  static func bar(for date: LocalDate, today: LocalDate) -> DayNavigation {
    DayNavigation(canGoNext: date < today, showsToday: date != today)
  }
}

/// The day screen's quiet controls, all trailing in the navigation bar (`native-phase-1.md` §6), as the web's phone app
/// places them. The day's title is the page's first row, and the tab bar is at the bottom.
struct DayControls: Equatable {
  enum Item: Equatable {
    case today, previousDay, nextDay, held, more
  }

  /// The navigation bar's trailing items, from the leading edge to the trailing edge.
  let navigationBar: [Item]
  /// Whether Next day is enabled.
  let canGoNext: Bool

  /// "Today" only at regular width (the web shows it from 600 px up); on the phone the Today tab does it. "More" only
  /// when its menu would hold something.
  static func controls(for date: LocalDate, today: LocalDate, regularWidth: Bool, hasHeld: Bool, hasMore: Bool)
    -> DayControls
  {
    let navigation = DayNavigation.bar(for: date, today: today)
    return DayControls(
      navigationBar: (regularWidth && navigation.showsToday ? [.today] : []) + [.previousDay, .nextDay]
        + (hasHeld ? [.held] : []) + (hasMore ? [.more] : []),
      canGoNext: navigation.canGoNext)
  }
}
