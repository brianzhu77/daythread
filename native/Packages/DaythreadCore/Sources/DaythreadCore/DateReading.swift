/// What a `@` query reads as (the web's `readDate` and `mayRead`, `src/domain/date-reading.ts`), anchored on the page's
/// date (today on a page with none). Every length and offset is UTF-16 units, as the web's.
///
/// A port by hand, branch for branch and in the web's order. Each regular expression of the web is read as JavaScript
/// reads it: `\s` is `JavaScriptSpace`, `\d` ASCII `0` to `9`, `/i` folds ASCII letters only, `\b` is an ASCII word
/// boundary. Where a pattern could backtrack into another match, the alternatives are tried in the order the engine
/// tries them.
public struct DateReading: Hashable, Sendable {
  public let date: LocalDate
  /// `HH:mm`, or nil.
  public let time: String?
  /// UTF-16 units of the query the reading used; the rest stays as words after the chip.
  public let used: Int

  /// `readDate(query, anchor)`.
  public static func read(_ query: String, anchor: LocalDate) -> DateReading? {
    read(Array(query.utf16), anchor: anchor)
  }

  /// `mayRead(query, anchor)`.
  public static func mayRead(_ query: String, anchor: LocalDate) -> Bool {
    let units = Array(query.utf16)
    if units.isEmpty { return true }
    if isSpace(units[units.count - 1]),
      read(Array(JavaScriptSpace.trimmedEnd(query).utf16), anchor: anchor) == nil
    {
      return isMonthWordWaitingForItsDay(units) && monthWord(units) != nil
    }
    if let reading = read(units, anchor: anchor) {
      let rest = Array(units[reading.used...])
      return rest.isEmpty || isTheStartOfATime(rest)
    }
    // The web's `toLowerCase()`: the words compared are ASCII and Chinese.
    let q = Array(query.lowercased().utf16)
    if words.contains(where: { $0.starts(with: q) }) { return true }
    if monthWord(q) != nil { return isMonthWordAndDigits(q) }
    return isDigitsOnTheirWayToADate(q) || isDigitsOnTheirWayToATime(q)
  }
}

// MARK: - readDate

extension DateReading {
  private typealias Units = [UInt16]

  private static func read(_ query: Units, anchor: LocalDate) -> DateReading? {
    // `@ ` is a word, not a date.
    if let first = query.first, isSpace(first) { return nil }
    if let day = readDay(query, anchor: anchor) {
      let gap = gapBeforeATime(query, at: day.used)
      if gap > 0, let time = readTime(Array(query[(day.used + gap)...])) {
        return DateReading(date: day.date, time: time.time, used: day.used + gap + time.used)
      }
      return DateReading(date: day.date, time: nil, used: day.used)
    }
    guard let time = readTime(query) else { return nil }
    return DateReading(date: anchor, time: time.time, used: time.used)
  }

  /// `/^,?\s+/` on the query after the day: its length, 0 when it does not match.
  private static func gapBeforeATime(_ q: Units, at start: Int) -> Int {
    var at = start
    if unit(q, at) == comma, spaces(q, at + 1) > 0 { at += 1 }
    let run = spaces(q, at)
    return run > 0 ? at + run - start : 0
  }

  /// The date at the start of `q`, and how much of it it used.
  private static func readDay(_ q: Units, anchor: LocalDate) -> (date: LocalDate, used: Int)? {
    // /^(today|tod)/i
    if let used = firstFolded(q, at: 0, of: today), ends(q, at: used) { return (anchor, used) }
    // /^(tomorrow|tmrw|tmr)/i
    if let used = firstFolded(q, at: 0, of: tomorrow), ends(q, at: used) {
      return anchor.adding(days: 1).map { ($0, used) }
    }
    if starts(q, with: jintian) { return (anchor, 2) }
    if starts(q, with: mingtian) { return anchor.adding(days: 1).map { ($0, 2) } }
    // /^周([一二三四五六日天])/
    if unit(q, 0) == zhou, let wd = unit(q, 1).flatMap({ zhWeekday[$0] }) {
      return comingWeekday(anchor, wd).map { ($0, 2) }
    }
    for (forms, wd) in weekdays {
      if let used = firstFolded(q, at: 0, of: forms), ends(q, at: used) {
        return comingWeekday(anchor, wd).map { ($0, used) }
      }
    }
    // 2026-11-20: /^(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)/
    if digits(q, 0) == 4, unit(q, 4) == hyphen, (1...2).contains(digits(q, 5)) {
      let monthEnd = 5 + digits(q, 5)
      let dayRun = digits(q, monthEnd + 1)
      if unit(q, monthEnd) == hyphen, (1...2).contains(dayRun) {
        let used = monthEnd + 1 + dayRun
        return real(number(q, 0..<4), number(q, 5..<monthEnd), number(q, (monthEnd + 1)..<used)).map { ($0, used) }
      }
    }
    // 11月20日 / 11月20号: /^(\d{1,2})月(\d{1,2})[日号]?/
    let lead = digits(q, 0)
    if (1...2).contains(lead), unit(q, lead) == yue, digits(q, lead + 1) > 0 {
      let dayEnd = lead + 1 + min(digits(q, lead + 1), 2)
      let used = unit(q, dayEnd) == ri || unit(q, dayEnd) == hao ? dayEnd + 1 : dayEnd
      let date = nextMonthDay(anchor, number(q, 0..<lead), number(q, (lead + 1)..<dayEnd))
      return date.map { ($0, used) }
    }
    // 11/20, 11/20/2027 (month first, as in his examples): /^(\d{1,2})\/(\d{1,2})(?:\/(\d{4}))?(?![\d/])/
    if let slashed = monthSlashDay(q) {
      let (mo, d) = (number(q, slashed.month), number(q, slashed.day))
      if let year = slashed.year {
        return real(number(q, year), mo, d).map { ($0, slashed.used) }
      }
      return nextMonthDay(anchor, mo, d).map { ($0, slashed.used) }
    }
    // Nov 20, November 20, Nov 20, 2027
    if let word = monthWord(q) {
      guard let day = dayAfterAMonthWord(q, at: word.used) else { return nil }
      let used = word.used + day.used
      let d = number(q, day.day)
      if let year = day.year { return real(number(q, year), word.month, d).map { ($0, used) } }
      return nextMonthDay(anchor, word.month, d).map { ($0, used) }
    }
    // 20 Nov: /^(\d{1,2})\s+([a-z]+)/i, its letters a month word, then an end
    if (1...2).contains(lead), spaces(q, lead) > 0 {
      let lettersStart = lead + spaces(q, lead)
      let lettersEnd = lettersStart + letters(q, lettersStart)
      if lettersEnd > lettersStart, let word = monthWord(Array(q[lettersStart..<lettersEnd])), ends(q, at: lettersEnd) {
        return nextMonthDay(anchor, word.month, number(q, 0..<lead)).map { ($0, lettersEnd) }
      }
    }
    return nil
  }

  /// `/^(\d{1,2})\/(\d{1,2})(?:\/(\d{4}))?(?![\d/])/`, tried as the engine tries it.
  private static func monthSlashDay(_ q: Units) -> (month: Range<Int>, day: Range<Int>, year: Range<Int>?, used: Int)? {
    let monthRun = digits(q, 0)
    for monthEnd in stride(from: min(monthRun, 2), through: 1, by: -1) where unit(q, monthEnd) == slash {
      let dayStart = monthEnd + 1
      for dayEnd in stride(from: dayStart + min(digits(q, dayStart), 2), through: dayStart + 1, by: -1) {
        if unit(q, dayEnd) == slash, digits(q, dayEnd + 1) >= 4, !isDigitOrSlash(unit(q, dayEnd + 5)) {
          return (0..<monthEnd, dayStart..<dayEnd, (dayEnd + 1)..<(dayEnd + 5), dayEnd + 5)
        }
        if !isDigitOrSlash(unit(q, dayEnd)) { return (0..<monthEnd, dayStart..<dayEnd, nil, dayEnd) }
      }
    }
    return nil
  }

  /// `/^\s*(\d{1,2})(?:st|nd|rd|th)?(?:,?\s*(\d{4}))?(?!\d)/` (no `/i`) on the query after a month word, tried as the
  /// engine tries it. `used` counts from `start`.
  private static func dayAfterAMonthWord(
    _ q: Units, at start: Int
  ) -> (day: Range<Int>, year: Range<Int>?, used: Int)? {
    let dayStart = start + spaces(q, start)
    let run = digits(q, dayStart)
    for dayEnd in stride(from: dayStart + min(run, 2), through: dayStart + 1, by: -1) {
      var suffixEnds = [dayEnd]
      if ordinals.contains(where: { starts(q, at: dayEnd, with: $0) }) { suffixEnds.insert(dayEnd + 2, at: 0) }
      for suffixEnd in suffixEnds {
        let commaEnds = unit(q, suffixEnd) == comma ? [suffixEnd + 1, suffixEnd] : [suffixEnd]
        for commaEnd in commaEnds {
          let yearStart = commaEnd + spaces(q, commaEnd)
          if digits(q, yearStart) >= 4, !isDigit(unit(q, yearStart + 4)) {
            return (dayStart..<dayEnd, yearStart..<(yearStart + 4), yearStart + 4 - start)
          }
        }
        if !isDigit(unit(q, suffixEnd)) { return (dayStart..<dayEnd, nil, suffixEnd - start) }
      }
    }
    return nil
  }

  /// A time at the start of `q`: 3pm, 3:30pm, 3 pm, 15:00.
  private static func readTime(_ q: Units) -> (time: String, used: Int)? {
    // /^(\d{1,2})(?::([0-5]\d))?\s*(am|pm|a\.m\.|p\.m\.)/i, then an end
    if let twelve = twelveHourTime(q), ends(q, at: twelve.used) {
      let h = number(q, twelve.hour)
      let min = twelve.minute.map { number(q, $0) } ?? 0
      if h < 1 || h > 12 { return nil }
      let pm = q[twelve.marker.lowerBound] | 0x20 == p
      return ("\(pad(h % 12 + (pm ? 12 : 0))):\(pad(min))", twelve.used)
    }
    // /^([01]?\d|2[0-3]):([0-5]\d)(?!\d)/
    var hours: [Int] = []
    if let first = unit(q, 0), first == zero || first == one, isDigit(unit(q, 1)) { hours.append(2) }
    if isDigit(unit(q, 0)) { hours.append(1) }
    if unit(q, 0) == two, let second = unit(q, 1), (zero...three).contains(second) { hours.append(2) }
    for hourEnd in hours
    where unit(q, hourEnd) == colon && isMinuteTens(unit(q, hourEnd + 1)) && isDigit(unit(q, hourEnd + 2))
      && !isDigit(unit(q, hourEnd + 3))
    {
      let minutes = String(decoding: q[(hourEnd + 1)..<(hourEnd + 3)], as: UTF16.self)
      return ("\(pad(number(q, 0..<hourEnd))):\(minutes)", hourEnd + 3)
    }
    return nil
  }

  private static func twelveHourTime(
    _ q: Units
  ) -> (hour: Range<Int>, minute: Range<Int>?, marker: Range<Int>, used: Int)? {
    for hourEnd in stride(from: min(digits(q, 0), 2), through: 1, by: -1) {
      var minuteEnds: [(Range<Int>?, Int)] = [(nil, hourEnd)]
      if unit(q, hourEnd) == colon, isMinuteTens(unit(q, hourEnd + 1)), isDigit(unit(q, hourEnd + 2)) {
        minuteEnds.insert(((hourEnd + 1)..<(hourEnd + 3), hourEnd + 3), at: 0)
      }
      for (minute, minuteEnd) in minuteEnds {
        let markerStart = minuteEnd + spaces(q, minuteEnd)
        if let used = firstFolded(q, at: markerStart, of: meridiems) {
          return (0..<hourEnd, minute, markerStart..<used, used)
        }
      }
    }
    return nil
  }

  /// The next month-day on or after the anchor: `Jan 5` written in October is next January (Bumblebee).
  private static func nextMonthDay(_ anchor: LocalDate, _ month: Int, _ day: Int) -> LocalDate? {
    let year = anchor.year
    for candidate in year...(year + 4) {
      if let date = real(candidate, month, day), date >= anchor { return date }
    }
    return nil
  }

  /// The coming weekday; on that weekday itself, the anchor.
  private static func comingWeekday(_ anchor: LocalDate, _ weekday: Int) -> LocalDate? {
    anchor.adding(days: (weekday - anchor.weekday + 7) % 7)
  }

  /// The web's `real` and `iso` together: a day `Date.UTC` builds as written (it reads the years 0 to 99 as 19xx, so
  /// those are never real) and that `iso` writes as `yyyy-MM-dd` (four digits, so 1000 to 9999).
  private static func real(_ year: Int, _ month: Int, _ day: Int) -> LocalDate? {
    guard (1000...9999).contains(year) else { return nil }
    return LocalDate(year: year, month: month, day: day)
  }
}

// MARK: - mayRead's patterns

extension DateReading {
  /// `/^[a-z]+\s+\d{0,2}\s*$/i`.
  private static func isMonthWordWaitingForItsDay(_ q: Units) -> Bool {
    let lettersEnd = letters(q, 0)
    guard lettersEnd > 0, spaces(q, lettersEnd) > 0 else { return false }
    let digitsStart = lettersEnd + spaces(q, lettersEnd)
    let run = digits(q, digitsStart)
    guard run <= 2 else { return false }
    let end = digitsStart + run
    return end + spaces(q, end) == q.count
  }

  /// `/^,?\s*(\d{1,2}(:\d{0,2})?\s*(a|p|am|pm|a\.|p\.|a\.m|p\.m)?)?$/i`, on what follows a reading.
  private static func isTheStartOfATime(_ q: Units) -> Bool {
    var at = unit(q, 0) == comma ? 1 : 0
    at += spaces(q, at)
    if at == q.count { return true }
    let hourRun = digits(q, at)
    guard (1...2).contains(hourRun) else { return false }
    at += hourRun
    if unit(q, at) == colon {
      let minuteRun = digits(q, at + 1)
      guard minuteRun <= 2 else { return false }
      at += 1 + minuteRun
    }
    at += spaces(q, at)
    let marker = q[at...].map { $0 | (isLetter($0) ? 0x20 : 0) }
    return meridiemStarts.contains { $0.elementsEqual(marker) }
  }

  /// `/^[a-z]+\s*\d{0,2}$/i`.
  private static func isMonthWordAndDigits(_ q: Units) -> Bool {
    let lettersEnd = letters(q, 0)
    guard lettersEnd > 0 else { return false }
    let digitsStart = lettersEnd + spaces(q, lettersEnd)
    let run = digits(q, digitsStart)
    return run <= 2 && digitsStart + run == q.count
  }

  /// `/^\d{1,4}([/\-月]\d{0,2}([/\-]\d{0,4})?)?$/`.
  private static func isDigitsOnTheirWayToADate(_ q: Units) -> Bool {
    var at = digits(q, 0)
    guard (1...4).contains(at) else { return false }
    if at == q.count { return true }
    guard let first = unit(q, at), first == slash || first == hyphen || first == yue else { return false }
    at += 1
    let dayRun = digits(q, at)
    guard dayRun <= 2 else { return false }
    at += dayRun
    if at == q.count { return true }
    guard let second = unit(q, at), second == slash || second == hyphen else { return false }
    at += 1
    let yearRun = digits(q, at)
    return yearRun <= 4 && at + yearRun == q.count
  }

  /// `/^\d{1,2}(:\d{0,2})?\s*(a|p)?$/i`.
  private static func isDigitsOnTheirWayToATime(_ q: Units) -> Bool {
    var at = digits(q, 0)
    guard (1...2).contains(at) else { return false }
    if unit(q, at) == colon {
      let minuteRun = digits(q, at + 1)
      guard minuteRun <= 2 else { return false }
      at += 1 + minuteRun
    }
    at += spaces(q, at)
    if at == q.count { return true }
    guard let last = unit(q, at), last | 0x20 == a || last | 0x20 == p else { return false }
    return at + 1 == q.count
  }
}

// MARK: - The units

extension DateReading {
  private static func units(_ text: String) -> Units { Array(text.utf16) }
  private static func ascii(_ scalar: Unicode.Scalar) -> UInt16 { UInt16(scalar.value) }

  private static let today = ["today", "tod"].map(units)
  private static let tomorrow = ["tomorrow", "tmrw", "tmr"].map(units)
  private static let jintian = units("今天")
  private static let mingtian = units("明天")
  private static let zhou = units("周")[0]
  private static let zhWeekday: [UInt16: Int] = [
    units("日")[0]: 0, units("天")[0]: 0, units("一")[0]: 1, units("二")[0]: 2, units("三")[0]: 3,
    units("四")[0]: 4, units("五")[0]: 5, units("六")[0]: 6,
  ]
  /// The web's weekday patterns, each as the forms its regular expression tries, longest first where it is greedy.
  private static let weekdays: [(forms: [Units], weekday: Int)] = [
    (["sunday", "sun"].map(units), 0), (["monday", "mon"].map(units), 1),
    (["tuesday", "tues", "tue"].map(units), 2), (["weds", "wednesday", "wed"].map(units), 3),
    (["thursday", "thurs", "thur", "thu"].map(units), 4), (["friday", "fri"].map(units), 5),
    (["saturday", "sat"].map(units), 6),
  ]
  /// The web's `monthWord`, month by month, each with the forms its alternative tries in order.
  private static let months: [[Units]] = [
    ["january", "jan"], ["february", "feb"], ["march", "mar"], ["april", "apr"], ["may"], ["june", "jun"],
    ["july", "jul"], ["august", "aug"], ["september", "sept", "sep"], ["october", "oct"], ["november", "nov"],
    ["december", "dec"],
  ].map { $0.map(units) }
  private static let ordinals = ["st", "nd", "rd", "th"].map(units)
  private static let meridiems = ["am", "pm", "a.m.", "p.m."].map(units)
  private static let meridiemStarts = ["", "a", "p", "am", "pm", "a.", "p.", "a.m", "p.m"].map(units)
  /// Words a query may still be on its way to (so the picker stays open while he types `No…`).
  private static let words = [
    "today", "tomorrow", "tmr", "tmrw", "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday",
    "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november",
    "december", "今天", "明天", "周",
  ].map(units)

  private static let comma = ascii(","), hyphen = ascii("-"), slash = ascii("/")
  private static let colon = ascii(":"), zero = ascii("0"), one = ascii("1")
  private static let two = ascii("2"), three = ascii("3"), five = ascii("5")
  private static let a = ascii("a"), p = ascii("p"), underscore = ascii("_")
  private static let yue = units("月")[0], ri = units("日")[0], hao = units("号")[0]

  /// `monthWord.exec(q)`: the month and the length of its word, which a non-word character or the end must follow.
  private static func monthWord(_ q: Units) -> (month: Int, used: Int)? {
    for (index, forms) in months.enumerated() {
      for form in forms where startsFolded(q, at: 0, with: form) && !isWordUnit(unit(q, form.count)) {
        return (index + 1, form.count)
      }
    }
    return nil
  }

  /// The end of the first of `forms` found at `at`, ASCII case folded.
  private static func firstFolded(_ q: Units, at start: Int, of forms: [Units]) -> Int? {
    forms.first { startsFolded(q, at: start, with: $0) }.map { start + $0.count }
  }

  /// `!/^[a-z0-9]/i` on the rest: the end, a space or punctuation; never more letters ("mayor", "sunny").
  private static func ends(_ q: Units, at index: Int) -> Bool {
    guard let next = unit(q, index) else { return true }
    return !isLetter(next) && !isDigit(next)
  }

  private static func unit(_ q: Units, _ index: Int) -> UInt16? { q.indices.contains(index) ? q[index] : nil }

  private static func starts(_ q: Units, at start: Int = 0, with word: Units) -> Bool {
    start + word.count <= q.count && q[start..<(start + word.count)].elementsEqual(word)
  }

  /// `word` is lower-case ASCII; only ASCII letters of `q` fold to meet it.
  private static func startsFolded(_ q: Units, at start: Int, with word: Units) -> Bool {
    start + word.count <= q.count
      && zip(q[start..<(start + word.count)], word).allSatisfy { ($0 | (isLetter($0) ? 0x20 : 0)) == $1 }
  }

  private static func run(_ q: Units, _ start: Int, _ test: (UInt16) -> Bool) -> Int {
    var end = start
    while end < q.count, test(q[end]) { end += 1 }
    return end - start
  }

  private static func digits(_ q: Units, _ start: Int) -> Int { run(q, start, isDigit) }
  private static func letters(_ q: Units, _ start: Int) -> Int { run(q, start, isLetter) }
  private static func spaces(_ q: Units, _ start: Int) -> Int { run(q, start, isSpace) }

  /// The ASCII digits of `range` as a number (the web's unary `+`).
  private static func number(_ q: Units, _ range: Range<Int>) -> Int {
    q[range].reduce(0) { $0 * 10 + Int($1 - zero) }
  }

  private static func isDigit(_ u: UInt16) -> Bool { u >= zero && u <= zero + 9 }
  private static func isDigit(_ u: UInt16?) -> Bool { u.map(isDigit) ?? false }
  private static func isDigitOrSlash(_ u: UInt16?) -> Bool { isDigit(u) || u == slash }
  private static func isMinuteTens(_ u: UInt16?) -> Bool { u.map { $0 >= zero && $0 <= five } ?? false }
  private static func isLetter(_ u: UInt16) -> Bool { (u | 0x20) >= a && (u | 0x20) <= a + 25 }
  private static func isWordUnit(_ u: UInt16?) -> Bool {
    u.map { isLetter($0) || isDigit($0) || $0 == underscore } ?? false
  }
  /// A surrogate is never a space: every space JavaScript knows is one unit.
  private static func isSpace(_ u: UInt16) -> Bool { Unicode.Scalar(u).map(JavaScriptSpace.contains) ?? false }

  private static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
}
