/// A repeat record (`TodoRepeat`, `todo-repeats.ts:8-23`) read whole. Nil when `taskId` is not a string, `slot` or
/// `start` does not read as a date, `RepeatRule(record)` is nil, or `until` is present, not null, not `""` and not a
/// date; `id` absent reads as "". An `until` of `""` is no end, as the web's falsy test reads it.
public struct TodoRepeat: Hashable, Sendable {
  public let id: String
  /// The current to-do, and the schedule day it was made for.
  public let taskId: String
  public let slot: LocalDate
  /// Where the schedule starts: fixed, so monthly from the 31st stays the 31st after a February.
  public let start: LocalDate
  public let rule: RepeatRule
  public let until: LocalDate?

  public var every: RepeatRule.Every { rule.every }
  public var interval: Int { rule.interval }
  public var weekdays: [Int]? { rule.weekdays }
  public var from: RepeatRule.From { rule.from }

  public init?(_ record: JSONValue) {
    guard let rule = RepeatRule(record) else { return nil }
    self.init(record, rule: rule)
  }

  /// `rule` is `RepeatRule(record)`, already read (the index reads it once for the mark).
  init?(_ record: JSONValue, rule: RepeatRule) {
    guard let object = record.objectValue, let taskId = object["taskId"]?.stringValue,
      let slot = object["slot"]?.stringValue.flatMap(LocalDate.init),
      let start = object["start"]?.stringValue.flatMap(LocalDate.init),
      case .read(let until) = Self.end(object["until"])
    else { return nil }
    self.until = until
    id = object["id"]?.stringValue ?? ""
    self.taskId = taskId
    self.slot = slot
    self.start = start
    self.rule = rule
  }

  /// `nextDay` (`todo-repeats.ts:49-54`): from its day, the first occurrence after the later of `slot` and
  /// `finishedOn`; from when it's done, `finishedOn` plus one step of the interval, or `slot` plus one step when that
  /// is not after `slot` (finished early); nil past `until` or when the walk ends.
  public func nextDay(finishedOn: LocalDate, weekStartsOnMonday: Bool) -> LocalDate? {
    var walked = 0
    let next: LocalDate?
    switch from {
    case .done:
      // `step` walks a plain schedule from the day itself: no weekdays, the week's first day irrelevant.
      let step = { (day: LocalDate) in
        RepeatSchedule.firstOccurrence(
          every: every, interval: interval, start: day, weekdays: nil, after: day, weekStartsOnMonday: false,
          walked: &walked)
      }
      let afterFinish = step(finishedOn)
      next = afterFinish.map { $0 <= slot } == true ? step(slot) : afterFinish
    case .schedule:
      next = RepeatSchedule.firstOccurrence(
        every: every, interval: interval, start: start, weekdays: weekdays, after: max(slot, finishedOn),
        weekStartsOnMonday: weekStartsOnMonday, walked: &walked)
    }
    guard let next, until.map({ next <= $0 }) ?? true else { return nil }
    return next
  }

  /// How a record's or a rule's `until` reads.
  enum End: Equatable {
    case read(LocalDate?)
    case unreadable
  }

  /// Absent, null or `""` (falsy on the web) is no end; a date is that end; anything else does not read.
  static func end(_ given: JSONValue?) -> End {
    switch given {
    case nil, .null?: return .read(nil)
    case let given?:
      guard let text = given.stringValue else { return .unreadable }
      if text.isEmpty { return .read(nil) }
      return LocalDate(text).map { .read($0) } ?? .unreadable
    }
  }
}

/// The schedule (`repeats.ts:9-43`): `occurrence(n)` (a month keeps its day where it can, from the 31st February's
/// last; a year the same from Feb 29), weekdays by calendar week from the week holding `start` (its first day by
/// `weekStartsOnMonday`), at most 40,000 steps of n.
public enum RepeatSchedule {
  static let maxWalk = 40_000

  /// `firstOccurrenceAfter`: the first schedule day strictly after `after`; nil when the walk ends or a date leaves
  /// `LocalDate`'s range. `walked` (out) counts the occurrences looked at (tests bound it).
  public static func firstOccurrence(
    every: RepeatRule.Every, interval: Int, start: LocalDate, weekdays: [Int]?, after: LocalDate,
    weekStartsOnMonday: Bool, walked: inout Int
  ) -> LocalDate? {
    guard every == .week, let weekdays, !weekdays.isEmpty else {
      for n in 0..<maxWalk {
        walked += 1
        guard let date = occurrence(n, every: every, interval: interval, start: start) else { return nil }
        if after < date { return date }
      }
      return nil
    }
    let weekStart = weekStartsOnMonday ? 1 : 0
    guard let first = day(start, plus: -((start.weekday - weekStart + 7) % 7)) else { return nil }
    let offsets = weekdays.map { ($0 - weekStart + 7) % 7 }.sorted()
    for n in 0..<maxWalk {
      guard let weeks = steps(n, interval) else { return nil }
      for offset in offsets {
        guard let days = steps(weeks, 7).flatMap({ sum($0, offset) }), let date = day(first, plus: days) else {
          return nil
        }
        guard !(date < start) else { continue }
        walked += 1
        if after < date { return date }
      }
    }
    return nil
  }

  /// `n * interval`; nil when it does not fit an `Int` (an interval no server stores).
  private static func steps(_ n: Int, _ interval: Int) -> Int? {
    let (product, overflow) = n.multipliedReportingOverflow(by: interval)
    return overflow ? nil : product
  }

  private static func sum(_ a: Int, _ b: Int) -> Int? {
    let (total, overflow) = a.addingReportingOverflow(b)
    return overflow ? nil : total
  }

  /// More days than lie between the years 0 and 9999, which is all `LocalDate` holds.
  private static let widestSpan = 3_700_000

  /// `base.adding(days:)` for a span it can hold: a wider one would leave `LocalDate`'s range anyway, and `adding`'s
  /// own arithmetic is not checked past its first sum.
  private static func day(_ base: LocalDate, plus days: Int) -> LocalDate? {
    days.magnitude <= widestSpan ? base.adding(days: days) : nil
  }

  /// The nth occurrence (`occurrence`).
  private static func occurrence(_ n: Int, every: RepeatRule.Every, interval: Int, start: LocalDate) -> LocalDate? {
    guard let step = steps(n, interval) else { return nil }
    switch every {
    case .day: return day(start, plus: step)
    case .week: return steps(step, 7).flatMap { day(start, plus: $0) }
    case .month, .year:
      guard let shift = every == .month ? step : steps(step, 12) else { return nil }
      let (months, overflow) = (start.year * 12 + start.month - 1).addingReportingOverflow(shift)
      guard !overflow, months >= 0 else { return nil }
      let year = months / 12, month = months % 12 + 1
      guard (1...9999).contains(year) else { return nil }
      return LocalDate(year: year, month: month, day: min(start.day, LocalDate.daysIn(month: month, year: year)))
    }
  }
}
