/// The `@` list's rows (the web's `dateItems`, `src/components/date-items.ts`).
public enum DateList {
  public enum Item: Hashable, Sendable {
    case date(title: String, badge: String, reading: DateReading)
    /// `Keep typing a date`: not a choice.
    case hint
  }

  public static let hintTitle = "Keep typing a date"
  public static let hintSubtext = "Nov 20 · Fri · 3pm"
  /// The words a date row is measured as (Ruling 7), and its badge when one is shown.
  public static let sizingTitle = "Wed, Sep 30, 2026"
  public static let sizingBadge = "365 days ago"

  /// The rows for `query`, or nil when the list closes. Anchored on `pageDate ?? today`; the titles carry the year
  /// that is not the anchor's, the badges are worded from `today`.
  public static func items(query: String, today: LocalDate, pageDate: LocalDate?, composing: Bool) -> [Item]? {
    let anchor = pageDate ?? today
    // Mid-composition the query is pinyin on its way to a date word: the list stays open until it is committed.
    if composing { return [.hint] }
    // Nothing he could still be typing toward a date (`@brian`): the list closes and the words stay.
    if !DateReading.mayRead(query, anchor: anchor) { return nil }
    func row(_ reading: DateReading, badge: String) -> Item {
      .date(title: DateLabels.pickerLabel(reading.date, yearOf: anchor), badge: badge, reading: reading)
    }
    if query.isEmpty {
      return (0..<4).compactMap { anchor.adding(days: $0) }.map { date in
        row(DateReading(date: date, time: nil, used: 0), badge: DateLabels.relativeDay(date, today: today))
      }
    }
    if let reading = DateReading.read(query, anchor: anchor) {
      return [row(reading, badge: EventWords.rowTime(reading.time))]
    }
    // On its way to a date (`Nov`, `11/`): a quiet row rather than a list that closes for a few keys.
    return [.hint]
  }
}
