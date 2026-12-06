import Testing

@testable import DaythreadCore

/// The repeat editor's rules in the Core (named apart from the app's hosted `RepeatEditorTests`).
@Suite struct RepeatEditorRulesTests {
  private static func day(_ text: String) throws -> LocalDate { try #require(LocalDate(text), "day: \(text)") }

  /// A case's `edit` as the app's control would send it; nil when the web's value is one no control of the app makes
  /// (a number that is not whole, a day that is not a date), which the case answers with nothing sent.
  private static func edit(_ json: JSONValue?, _ name: String) throws -> RepeatEditor.Edit? {
    let object = try #require(json?.objectValue, "edit: \(name)")
    let field = try #require(object["field"]?.stringValue, "field: \(name)")
    let given = object["value"]
    switch field {
    case "every":
      let word = try #require(given?.stringValue, "every: \(name)")
      if word == "off" { return .every(nil) }
      let every: RepeatRule.Every = try #require(RepeatRule.Every(rawValue: word), "every: \(name)")
      return .every(every)
    case "interval":
      guard case .number(let token)? = given else { throw Fixtures.Missing(path: "interval: \(name)") }
      guard let whole = given?.intValue else {
        #expect(RepeatEditor.interval(from: token) == nil, "interval token: \(name)")
        return nil
      }
      return .interval(whole)
    case "weekdays":
      let days = try #require(given?.arrayValue, "weekdays: \(name)")
      return .weekdays(try days.map { try #require($0.intValue, "weekday: \(name)") })
    case "from":
      return .from(try #require(given?.stringValue.flatMap(RepeatRule.From.init(rawValue:)), "from: \(name)"))
    case "ends":
      switch given?.stringValue {
      case "never": return .ends(.never)
      case "date": return .ends(.onADate)
      default: throw Fixtures.Missing(path: "ends: \(name)")
      }
    case "until":
      guard let date = given?.stringValue.flatMap(LocalDate.init) else { return nil }
      return .until(date)
    default:
      throw Fixtures.Missing(path: "field: \(name)")
    }
  }

  private static func stored(_ json: JSONValue?, _ name: String) throws -> TodoRepeat? {
    let given = try #require(json, "repeat: \(name)")
    if given == .null { return nil }
    let record: TodoRepeat = try #require(TodoRepeat(given), "repeat reads: \(name)")
    return record
  }

  @Test func the_rule_after_each_edit_is_the_webs() throws {
    let cases = try Fixtures.cases("repeats/editor.json")
    #expect(cases.count == 24)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let record = try Self.stored(entry["repeat"], name)
      let today = try #require(entry["today"]?.stringValue.flatMap(LocalDate.init), "today: \(name)")
      // Absent is "nothing sent"; `null` is "off": the two are kept apart.
      let expected = entry["rule"].map(JSON.write)
      guard let change = try Self.edit(entry["edit"], name) else {
        #expect(expected == nil, "nothing sent: \(name)")
        continue
      }
      let sent = RepeatEditor.ruleAfter(record, change, today: today)
      #expect(sent.map { JSON.write($0.json) } == expected, "rule: \(name)")
    }
  }

  /// Read from the web's `ruleAfter` literal (`todo-repeat-view.ts:113`), not from a shared case: no case sends both.
  @Test func a_rule_with_weekdays_and_an_end_writes_them_last_in_that_order() throws {
    let written = TestWorkspace.repeatRecord(
      taskId: "t", interval: .number("2"), weekdays: .array([.number("1"), .number("4")]))
    let record = try #require(TodoRepeat(written))
    let sent = try #require(RepeatEditor.ruleAfter(record, .ends(.onADate), today: try Self.day(Self.thursday)))
    #expect(
      JSON.write(sent.json)
        == #"{"every":"week","interval":2,"from":"schedule","weekdays":[1,4],"until":"2026-12-24"}"#)
  }

  @Test func fields_and_week_order_are_the_webs() throws {
    let cases = try Fixtures.cases("repeats/fields.json")
    #expect(cases.count == 8)
    for (position, entry) in cases.enumerated() {
      let name = "case \(position)"
      let record = try Self.stored(entry["repeat"], name)
      let expected = try #require(entry["fields"]?.objectValue, "fields: \(name)")
      let drawn = RepeatEditor.Fields.of(record)
      #expect((drawn.every?.rawValue ?? "off") == expected["every"]?.stringValue, "every: \(name)")
      #expect(drawn.interval == expected["interval"]?.intValue, "interval: \(name)")
      #expect(drawn.showsWeekdays == expected["showWeekdays"]?.boolValue, "showWeekdays: \(name)")
      #expect(drawn.from.rawValue == expected["from"]?.stringValue, "from: \(name)")
      #expect((drawn.ends == .never ? "never" : "date") == expected["ends"]?.stringValue, "ends: \(name)")
      let until = expected["until"]?.stringValue
      #expect(drawn.until?.value == (until == "" ? nil : until), "until: \(name)")
      let weekStart = try #require(entry["weekStart"]?.intValue, "weekStart: \(name)")
      let order = try #require(entry["weekOrder"]?.arrayValue, "weekOrder: \(name)").compactMap(\.intValue)
      #expect(RepeatEditor.weekOrder(weekStartsOnMonday: weekStart == 1) == order, "weekOrder: \(name)")
    }
  }

  @Test func the_menu_label_is_the_webs() throws {
    let cases = try Fixtures.cases("repeats/words.json")
    #expect(cases.count == 8)
    for (position, entry) in cases.enumerated() {
      let given = try #require(entry["rule"].flatMap(RepeatRule.init), "rule: case \(position)")
      #expect(
        RepeatEditor.menuLabel(rule: given, title: "x") == entry["menuLabel"]?.stringValue,
        "menuLabel: case \(position)")
    }
    #expect(RepeatEditor.menuLabel(rule: nil, title: "Pack") == "Repeat\u{2026}")
    #expect(RepeatEditor.menuLabel(rule: nil, title: " \t") == nil)
    #expect(RepeatEditor.menuLabel(rule: nil, title: "\u{3000}") == nil)
    let weekly = try #require(RepeatRule(TestWorkspace.repeatRecord(taskId: "t")))
    #expect(RepeatEditor.menuLabel(rule: weekly, title: " ") == "Repeat \u{00B7} Every week\u{2026}")
  }

  @Test func every_reads_only_a_whole_number_of_decimal_digits() {
    let read: [(String, Int)] = [("12", 12), (" 3 ", 3), ("007", 7), ("\u{0663}", 3), ("0", 0), ("1000", 1000)]
    for (text, number) in read {
      #expect(RepeatEditor.interval(from: text) == number, "\(text)")
    }
    let refused = ["", "2.5", "-1", "+1", "1,000", "1e3", "abc", "\u{00BD}", "\u{216B}"]
    for text in refused {
      #expect(RepeatEditor.interval(from: text) == nil, "\(text)")
    }
  }

  private static let thursday = "2026-11-26"

  private static func world(
    title: String = "Take out the bins", status: String = "open", weekdays: JSONValue? = nil
  ) throws -> TodoIndex {
    let workspace = try TestWorkspace.make(
      tasks: [TestWorkspace.task("bins", title: title, status: status)],
      rest: [("todoRepeats", .array([TestWorkspace.repeatRecord(taskId: "bins", weekdays: weekdays)]))])
    return TodoIndex(workspace)
  }

  @Test func the_value_reads_the_to_do_and_its_repeat() throws {
    let today = try Self.day(Self.thursday)
    let shown = try #require(
      RepeatEditor.Value.of(taskId: "bins", index: try Self.world(), today: today, weekStartsOnMonday: false))
    #expect(shown.taskId == "bins")
    #expect(shown.words == "Take out the bins")
    #expect(shown.title == "Take out the bins")
    #expect(shown.repeat?.every == .week)
    #expect(shown.fields.every == .week)
    #expect(shown.weekdays.map(\.letter) == ["S", "M", "T", "W", "T", "F", "S"])
    #expect(
      shown.weekdays.map(\.name) == ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"])
    #expect(shown.weekdays.filter(\.isOn).map(\.day) == [4])
    #expect(shown.weekdays.filter { !$0.isEnabled }.map(\.day) == [4])
    #expect(shown.untilFrom == today)
    #expect(shown.nextLine == "Next Thu, Dec 3")

    let monday = try #require(
      RepeatEditor.Value.of(taskId: "bins", index: try Self.world(), today: today, weekStartsOnMonday: true))
    #expect(monday.weekdays.map(\.letter) == ["M", "T", "W", "T", "F", "S", "S"])
    #expect(monday.weekdays.map(\.day) == [1, 2, 3, 4, 5, 6, 0])

    let blank = try #require(
      RepeatEditor.Value.of(
        taskId: "bins", index: try Self.world(title: " \u{3000}"), today: today, weekStartsOnMonday: false))
    #expect(blank.words == " \u{3000}")
    #expect(blank.title == "Untitled")

    #expect(
      RepeatEditor.Value.of(
        taskId: "bins", index: try Self.world(status: "done"), today: today, weekStartsOnMonday: false) == nil)
    #expect(
      RepeatEditor.Value.of(taskId: "gone", index: try Self.world(), today: today, weekStartsOnMonday: false) == nil)

    #expect(shown.weekdays(toggling: 1) == [4, 1])
    let twoDays = try #require(
      RepeatEditor.Value.of(
        taskId: "bins", index: try Self.world(weekdays: .array([.number("1"), .number("4")])), today: today,
        weekStartsOnMonday: false))
    #expect(twoDays.weekdays.filter(\.isOn).map(\.day) == [1, 4])
    #expect(twoDays.weekdays.allSatisfy { $0.isEnabled })
    #expect(twoDays.weekdays(toggling: 4) == [1])
  }

  @Test func a_to_do_with_no_repeat_shows_the_form_off() throws {
    let workspace = try TestWorkspace.make(tasks: [TestWorkspace.task("plain", title: "Pack")])
    let shown = try #require(
      RepeatEditor.Value.of(
        taskId: "plain", index: TodoIndex(workspace), today: try Self.day(Self.thursday), weekStartsOnMonday: false))
    #expect(shown.repeat == nil)
    #expect(shown.fields.every == nil)
    #expect(shown.fields.daysOn.isEmpty)
    #expect(shown.untilFrom == nil)
    #expect(shown.nextLine == nil)
  }

  @Test func the_notice_for_no_receipt_is_the_servers_words() {
    #expect(RepeatEditor.notice(.off) == "Repeat off")
    let weekly = RepeatEditor.Rule(every: .week, interval: 2, from: .schedule, weekdays: [1, 4], until: nil)
    #expect(RepeatEditor.notice(.rule(weekly)) == "Repeats every 2 weeks on Mon, Thu")
    let done = RepeatEditor.Rule(every: .day, interval: 5, from: .done, weekdays: nil, until: nil)
    #expect(RepeatEditor.notice(.rule(done)) == "Repeats every 5 days, from when it's done")
  }

  @Test func fields_while_a_change_is_out() throws {
    let thursday = try Self.day(Self.thursday)
    #expect(RepeatEditor.Fields.of(.off, slot: thursday).every == nil)
    let weekly = RepeatEditor.Rule(every: .week, interval: 1, from: .schedule, weekdays: nil, until: nil)
    let drawn = RepeatEditor.Fields.of(.rule(weekly), slot: thursday)
    #expect(drawn.every == .week)
    #expect(drawn.daysOn == [4])
    #expect(drawn.showsWeekdays)
  }

  @Test func the_words_of_the_controls() {
    #expect(RepeatEditor.unit(.week, interval: 1) == "week")
    #expect(RepeatEditor.unit(.day, interval: 3) == "days")
    #expect(RepeatEditor.everyName(nil) == "Off")
    let everyNames = [RepeatRule.Every.day, .week, .month, .year].map { RepeatEditor.everyName($0) }
    #expect(everyNames == ["Daily", "Weekly", "Monthly", "Yearly"])
    #expect(RepeatEditor.fromName(.schedule) == "Its day")
    #expect(RepeatEditor.fromName(.done) == "When it's done")
    #expect(RepeatEditor.endsName(.never) == "Never")
    #expect(RepeatEditor.endsName(.onADate) == "On a date")
  }
}
