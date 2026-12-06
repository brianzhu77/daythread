/// What the day screen shows for a date (`dayScreenState`, `src/components/day-state.ts`), in the web's order.
public enum DayState: Hashable, Sendable {
  /// The date's live page.
  case page(Page)
  /// No live page, a day after today: never made by looking at it.
  case future
  /// No live page, today or earlier, a page of the date in Trash (the one Restore brings back).
  case trash(Page)
  /// No page at all, today or earlier: the page is to be made.
  case make

  /// The live page (`workspace.dayPage`); else a day after today; else the page in Trash (`trashedDayPage`); else make.
  public static func of(_ date: LocalDate, today: LocalDate, in workspace: Workspace) -> DayState {
    if let page = workspace.dayPage(date) { return .page(page) }
    if today < date { return .future }
    if let page = workspace.trashedDayPage(date) { return .trash(page) }
    return .make
  }
}
