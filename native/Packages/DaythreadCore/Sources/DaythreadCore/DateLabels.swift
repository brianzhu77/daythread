/// The web's words of a date chip (`src/components/date-labels.ts`): `en-US`, the Gregorian calendar, no device locale.
public enum DateLabels {
  /// `chipLabel`: `Today`, `Tomorrow`, else `Thu, Nov 20` with `, 2027` when the year is not `pageDate`'s (with no
  /// page date, not `today`'s); then ` · 3 PM` / ` · 9:30 AM` when `time` (`HH:mm`) is given. Nil or empty: no time.
  public static func chipLabel(date: LocalDate, time: String?, today: LocalDate, pageDate: LocalDate?) -> String {
    let day = dayWords(date, today: today, pageDate: pageDate)
    guard let time, DateMention.validTime(time), let (clock, isMorning) = DateMention.twelveHour(time) else { return day }
    return "\(day) · \(clock) \(isMorning ? "AM" : "PM")"
  }

  /// `pickerLabel`: `Thu, Nov 20`, with `, 2027` when the year is not `yearOf`'s.
  public static func pickerLabel(_ date: LocalDate, yearOf: LocalDate) -> String {
    withYear(date, unlessIn: yearOf.year)
  }

  /// `relativeDay`: `Today`, `Tomorrow`, `Yesterday`, `in 3 days`, `2 days ago`.
  public static func relativeDay(_ date: LocalDate, today: LocalDate) -> String {
    let days = today.days(to: date)
    if days == 0 { return "Today" }
    if days == 1 { return "Tomorrow" }
    if days == -1 { return "Yesterday" }
    return days > 0 ? "in \(days) days" : "\(-days) days ago"
  }

  private static func dayWords(_ date: LocalDate, today: LocalDate, pageDate: LocalDate?) -> String {
    let offset = today.days(to: date)
    if offset == 0 { return "Today" }
    if offset == 1 { return "Tomorrow" }
    return withYear(date, unlessIn: (pageDate ?? today).year)
  }

  private static func withYear(_ date: LocalDate, unlessIn year: Int) -> String {
    let words = DayWords.longLabel(date)
    return date.year == year ? words : "\(words), \(date.year)"
  }
}
