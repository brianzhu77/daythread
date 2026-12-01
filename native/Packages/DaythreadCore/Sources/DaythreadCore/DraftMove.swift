/// Moving a skipped to-do from the draft (`draft-words.ts`'s move words, §14.4 to §14.6).
public enum DraftMove {
  /// `moveDays`: `RowMenu.anotherDayOptions(today:)`'s days less tomorrow, each after `on` (the draft's day).
  public static func days(today: LocalDate, on: LocalDate) -> [LocalDate] {
    let tomorrow = today.adding(days: 1)
    return RowMenu.anotherDayOptions(today: today).map(\.date).filter { $0 != tomorrow && $0 > on }
  }

  /// `pickerFirstDay`: the day after the later of `today` and `on`. The calendar's last day has none, so it stays.
  public static func pickerFirstDay(today: LocalDate, on: LocalDate) -> LocalDate {
    let later = today > on ? today : on
    return later.adding(days: 1) ?? later
  }

  /// `moveLabel` (`todos` ≥ 1 of `items`).
  public static func label(todos: Int, of items: Int) -> String {
    todos == items ? moveTo : todos == 1 ? "Move the to-do to" : "Move \(todos) to-dos to"
  }

  /// `movedNotice`: `Moved to Mon, Nov 30` (`DayWords.longLabel`), `Moved 2 to …`, then ` · N changed elsewhere`.
  public static func movedNotice(moved: Int, date: LocalDate, left: Int) -> String {
    let head = moved > 1 ? "Moved \(moved) to" : "Moved to"
    return "\(head) \(DayWords.longLabel(date))" + (left > 0 ? " · \(left) changed elsewhere" : "")
  }

  /// How many of the ticket's to-dos the answer did not move (`day-draft.tsx`'s `left`): `seen` holds one per to-do,
  /// not per item, so a ticket with a line does not count it.
  public static func left(ticket: DraftTicket, moved: Int) -> Int { ticket.seen.count - moved }

  /// `moveDayLabel`, `moveAnotherDayLabel`.
  public static func dayName(label: String, date: LocalDate) -> String { "\(label) \(DayWords.longLabel(date))" }
  public static func anotherDayName(label: String) -> String { "\(label) another day" }

  public static let moveTo = "Move to"
  public static let anotherDay = "Another day"
  public static let pickDate = "Pick date…"
  public static let notMovedLater = "Not moved · pick a later day"
  public static let notMovedElsewhere = "Not moved · changed elsewhere"

  /// The words of the server's refusal of `snooze-draft` or `move-draft`: `Pick a later day` → `notMovedLater`;
  /// `Nothing to move`, `Changed elsewhere`, `No draft for this day`, `Not a day page` → `notMovedElsewhere`; any other
  /// reason nil (the caller says `Not done · your text is kept`). Matched by `contains`, as `decide` matches its.
  public static func refusal(_ reason: String) -> String? {
    if reason.contains("Pick a later day") { return notMovedLater }
    let elsewhere = ["Nothing to move", "Changed elsewhere", "No draft for this day", "Not a day page"]
    return elsewhere.contains { reason.contains($0) } ? notMovedElsewhere : nil
  }

  /// `movedNow`: how many of `ticket.itemIds` the answer's `draft` shows with `until == date` and `by == operationId`
  /// (code units). Nil draft: 0.
  public static func moved(_ ticket: DraftTicket, to date: LocalDate, by operationId: String, in draft: DayDraft?) -> Int {
    (draft?.items ?? []).filter { item in
      item.until == date && item.by?.hasSameCodeUnits(as: operationId) == true
        && ticket.itemIds.contains { $0.hasSameCodeUnits(as: item.id) }
    }.count
  }
}
