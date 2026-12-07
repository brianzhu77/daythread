/// The repeat editor's rules (`todo-repeat-view.ts`, `repeat-fields.tsx`, `repeat-words.ts`): what it shows for a
/// to-do, what each change sends, and its words. Strings, dates and numbers only.
public enum RepeatEditor {
  /// A rule as `ruleAfter` sends it; `json`'s keys in its order: every, interval, from, then weekdays, until when
  /// present.
  public struct Rule: Hashable, Sendable {
    public let every: RepeatRule.Every
    public let interval: Int
    public let from: RepeatRule.From
    public let weekdays: [Int]?
    public let until: LocalDate?

    public init(every: RepeatRule.Every, interval: Int, from: RepeatRule.From, weekdays: [Int]?, until: LocalDate?) {
      self.every = every
      self.interval = interval
      self.from = from
      self.weekdays = weekdays
      self.until = until
    }

    public var json: JSONValue {
      var object = JSONObject()
      object["every"] = .string(every.rawValue)
      object["interval"] = .number(String(interval))
      object["from"] = .string(from.rawValue)
      if let weekdays { object["weekdays"] = .array(weekdays.map { .number(String($0)) }) }
      if let until { object["until"] = .string(until.value) }
      return .object(object)
    }

    /// The rule without its end, as its words name it.
    var repeatRule: RepeatRule { RepeatRule(every: every, interval: interval, weekdays: weekdays, from: from) }
  }

  /// What a change sends: `null` (off) or a rule. `init?` reads a fixture's or a command's `repeat`.
  public enum Sent: Hashable, Sendable {
    case off
    case rule(Rule)

    /// Nil for anything `ruleAfter` never sends: not `null` or an object, a rule that does not read
    /// (`RepeatRule.init?`), an interval over 999, or an `until` that is present and not a date (`""` is no end, as
    /// for a record).
    public init?(_ json: JSONValue) {
      if json == .null {
        self = .off
        return
      }
      guard let object = json.objectValue, let read = RepeatRule(json), read.interval <= 999,
        case .read(let until) = TodoRepeat.end(object["until"])
      else { return nil }
      self = .rule(
        Rule(every: read.every, interval: read.interval, from: read.from, weekdays: read.weekdays, until: until))
    }

    public var json: JSONValue {
      switch self {
      case .off: .null
      case .rule(let rule): rule.json
      }
    }
  }

  public enum Ends: Hashable, Sendable { case never, onADate }

  /// One control's change (`RepeatEdit`): `every(nil)` is `Off`.
  public enum Edit: Hashable, Sendable {
    case every(RepeatRule.Every?), interval(Int), weekdays([Int]), from(RepeatRule.From), ends(Ends), until(LocalDate)
  }

  /// `repeatFields` (`todo-repeat-view.ts:57-63`), plus the days on (stored, else the slot's weekday; [] when none).
  public struct Fields: Hashable, Sendable {
    /// Nil: Off.
    public let every: RepeatRule.Every?
    public let interval: Int
    /// Weekly and from its day.
    public let showsWeekdays: Bool
    public let from: RepeatRule.From
    public let ends: Ends
    public let until: LocalDate?
    public let daysOn: [Int]

    private static let off = Fields(
      every: nil, interval: 1, showsWeekdays: false, from: .schedule, ends: .never, until: nil, daysOn: [])

    private init(
      every: RepeatRule.Every?, interval: Int, showsWeekdays: Bool, from: RepeatRule.From, ends: Ends,
      until: LocalDate?, daysOn: [Int]
    ) {
      self.every = every
      self.interval = interval
      self.showsWeekdays = showsWeekdays
      self.from = from
      self.ends = ends
      self.until = until
      self.daysOn = daysOn
    }

    private init(_ rule: Rule, slot: LocalDate?) {
      // `RepeatWeekdays`' `on`: the stored days, else the slot's own weekday.
      let daysOn = rule.weekdays.flatMap { $0.isEmpty ? nil : $0 } ?? slot.map { [$0.weekday] } ?? []
      self.init(
        every: rule.every, interval: rule.interval, showsWeekdays: rule.every == .week && rule.from == .schedule,
        from: rule.from, ends: rule.until == nil ? .never : .onADate, until: rule.until, daysOn: daysOn)
    }

    public static func of(_ stored: TodoRepeat?) -> Fields {
      guard let stored else { return off }
      return Fields(RepeatEditor.rule(of: stored), slot: stored.slot)
    }

    /// What the form draws while `sent` is out: its fields as stored, the days on from its weekdays, else `slot`'s.
    public static func of(_ sent: Sent, slot: LocalDate?) -> Fields {
      switch sent {
      case .off: off
      case .rule(let rule): Fields(rule, slot: slot)
      }
    }
  }

  public struct WeekdayToggle: Hashable, Sendable {
    /// 0 is Sunday.
    public let day: Int
    /// `S`, `M`, …
    public let letter: String
    /// `Sunday`, …
    public let name: String
    public let isOn: Bool
    /// False for the last one on: a weekly repeat always has a day.
    public let isEnabled: Bool

    /// The editor draws a change out with the days it sends on (`RepeatEditorModel.shownWeekdays`).
    public init(day: Int, letter: String, name: String, isOn: Bool, isEnabled: Bool) {
      self.day = day
      self.letter = letter
      self.name = name
      self.isOn = isOn
      self.isEnabled = isEnabled
    }
  }

  /// What the editor shows for a to-do (§17.8).
  public struct Value: Hashable, Sendable {
    public let taskId: String
    /// As stored.
    public let words: String
    /// `words`, or `Untitled` when blank after JavaScript's trim().
    public let title: String
    public let `repeat`: TodoRepeat?
    public let fields: Fields
    /// In week order.
    public let weekdays: [WeekdayToggle]
    /// The later of `slot` and today; nil with no repeat.
    public let untilFrom: LocalDate?
    /// Nil with no repeat.
    public let nextLine: String?

    /// Nil when `index` has no to-do of that id or it is not open. Two lookups (`task`, `todoRepeat(of:)`) and one
    /// walk.
    public static func of(taskId: String, index: TodoIndex, today: LocalDate, weekStartsOnMonday: Bool) -> Value? {
      guard let task = index.task(taskId), task.status == .open else { return nil }
      let found = index.todoRepeat(of: taskId)
      let fields = Fields.of(found)
      let toggles = weekOrder(weekStartsOnMonday: weekStartsOnMonday).map { day in
        let isOn = fields.daysOn.contains(day)
        return WeekdayToggle(
          day: day, letter: String(weekdayNames[day].prefix(1)), name: weekdayNames[day], isOn: isOn,
          isEnabled: !(isOn && fields.daysOn.count == 1))
      }
      return Value(
        taskId: taskId, words: task.title, title: Workspace.isBlankInJavaScript(task.title) ? untitled : task.title,
        repeat: found, fields: fields, weekdays: toggles, untilFrom: found.map { max($0.slot, today) },
        nextLine: found.map { RepeatEditor.nextLine($0, today: today, weekStartsOnMonday: weekStartsOnMonday) })
    }

    /// The days on after a tap on `day`: without it when on, else appended (`RepeatWeekdays`' `set`).
    public func weekdays(toggling day: Int) -> [Int] {
      fields.daysOn.contains(day) ? fields.daysOn.filter { $0 != day } : fields.daysOn + [day]
    }
  }

  /// The stored rule as `ruleAfter`'s `current` reads it.
  private static func rule(of stored: TodoRepeat) -> Rule {
    Rule(
      every: stored.every, interval: stored.interval, from: stored.from, weekdays: stored.weekdays,
      until: stored.until)
  }

  /// `ruleAfter` (`todo-repeat-view.ts:75-105`), case for case; nil sends nothing.
  public static func ruleAfter(_ stored: TodoRepeat?, _ edit: Edit, today: LocalDate) -> Sent? {
    guard let stored else {
      guard case .every(let every?) = edit else { return nil }
      return .rule(Rule(every: every, interval: 1, from: .schedule, weekdays: nil, until: nil))
    }
    let current = rule(of: stored)
    var every = current.every, interval = current.interval, from = current.from
    var weekdays = current.weekdays, until = current.until
    // The later of its own day and today: an end before it would end nothing that is left.
    let earliest = max(stored.slot, today)
    switch edit {
    case .every(nil): return .off
    case .every(let chosen?):
      every = chosen
      weekdays = nil
    case .interval(let number):
      guard (1...999).contains(number) else { return nil }
      interval = number
    case .weekdays(let days):
      guard every == .week, from == .schedule, !days.isEmpty else { return nil }
      let sorted = Set(days).sorted()
      // Its own day alone is what no weekdays says.
      weekdays = sorted.count == 1 && sorted[0] == stored.slot.weekday ? nil : sorted
    case .from(let chosen):
      from = chosen
      if chosen == .done { weekdays = nil }
    case .ends(.never):
      until = nil
    case .ends(.onADate):
      guard let end = stored.until ?? earliest.adding(days: 28) else { return nil }
      until = end
    case .until(let day):
      guard !(day < earliest) else { return nil }
      until = day
    }
    let next = Rule(every: every, interval: interval, from: from, weekdays: weekdays, until: until)
    return next == current ? nil : .rule(next)
  }

  /// `nextLine`: `Next <nextDayLabel>`, ` if done today` from when it's done; `Ends after this one` with no next day.
  public static func nextLine(_ stored: TodoRepeat, today: LocalDate, weekStartsOnMonday: Bool) -> String {
    guard let on = stored.nextDay(finishedOn: today, weekStartsOnMonday: weekStartsOnMonday) else {
      return "Ends after this one"
    }
    return "Next \(DayWords.nextDayLabel(on, today: today))\(stored.from == .done ? " if done today" : "")"
  }

  /// `repeatMenuLabel` behind the row's rule (`tasks-screen.tsx:125-126`): `Repeat · Every week…` when `rule`; else
  /// `Repeat…` unless `title` is blank after JavaScript's trim(), then nil.
  public static func menuLabel(rule: RepeatRule?, title: String) -> String? {
    if let rule {
      let words = rule.words
      return "Repeat \u{00B7} \(words.prefix(1).uppercased())\(words.dropFirst())\u{2026}"
    }
    return Workspace.isBlankInJavaScript(title) ? nil : "Repeat\u{2026}"
  }

  /// The notice for an answer with no receipt: `Repeat off`, or `Repeats ` and the rule's words.
  public static func notice(_ sent: Sent) -> String {
    switch sent {
    case .off: "Repeat off"
    case .rule(let rule): rule.repeatRule.markName
    }
  }

  /// A whole number from `Every`'s text (Questions 9): JavaScript's white space trimmed, then one or more Unicode
  /// decimal digits of any script and nothing else; nil for anything else. Range is not checked here.
  public static func interval(from text: String) -> Int? {
    let digits = JavaScriptSpace.trimmed(text).unicodeScalars
    guard !digits.isEmpty else { return nil }
    var number = 0
    for scalar in digits {
      guard scalar.properties.numericType == .decimal, let digit = scalar.properties.numericValue else { return nil }
      let (shifted, overflow) = number.multipliedReportingOverflow(by: 10)
      let (sum, carry) = shifted.addingReportingOverflow(Int(digit))
      guard !overflow, !carry else { return nil }
      number = sum
    }
    return number
  }

  /// `unitOf`: `week`, or `weeks` for any interval but 1.
  public static func unit(_ every: RepeatRule.Every, interval: Int) -> String {
    interval == 1 ? every.rawValue : "\(every.rawValue)s"
  }

  /// `inWeekOrder([0…6], weekStart)`.
  public static func weekOrder(weekStartsOnMonday: Bool) -> [Int] {
    weekStartsOnMonday ? [1, 2, 3, 4, 5, 6, 0] : [0, 1, 2, 3, 4, 5, 6]
  }

  /// `everyNames`, and `Off`.
  public static func everyName(_ every: RepeatRule.Every?) -> String {
    switch every {
    case nil: "Off"
    case .day?: "Daily"
    case .week?: "Weekly"
    case .month?: "Monthly"
    case .year?: "Yearly"
    }
  }

  public static func fromName(_ from: RepeatRule.From) -> String {
    switch from {
    case .schedule: "Its day"
    case .done: "When it's done"
    }
  }

  public static func endsName(_ ends: Ends) -> String {
    switch ends {
    case .never: "Never"
    case .onADate: "On a date"
    }
  }

  private static let weekdayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

  public static let title = "Repeat", untitled = "Untitled", done = "Done", everyLabel = "Every", fromLabel = "From",
    endsLabel = "Ends", endsOn = "Ends on", onTheseDays = "On these days", everyHowMany = "Every how many"
}
