import Foundation

/// The Tasks screen's four lists (`task-lists.ts`, `getDayView`, `getUpcomingByDate`), as strings, dates and ids.
public struct TaskLists: Hashable, Sendable {
  public enum View: CaseIterable, Hashable, Sendable { case today, upcoming, open, notToday }
  public enum UpcomingKind: Hashable, Sendable { case `do`, start, due }

  /// A row's item: the view, the date in `Upcoming`, the task id; never parsed from a string. Swift's `String` equality
  /// is canonical equivalence, which would make two ids one item twice in a diffable snapshot, so `==` and `hash` read
  /// the task id's code units.
  public struct ItemID: Hashable, Sendable {
    public let view: View
    public let date: LocalDate?
    public let taskId: String

    public static func == (lhs: ItemID, rhs: ItemID) -> Bool {
      lhs.view == rhs.view && lhs.date == rhs.date && lhs.taskId.hasSameCodeUnits(as: rhs.taskId)
    }

    public func hash(into hasher: inout Hasher) {
      hasher.combine(view)
      hasher.combine(date)
      hasher.combine(CodeUnitKey(taskId))
    }
  }

  /// Which of the four menus a row has: the list's set aside (§15.5), and whether the to-do is planned today.
  public struct MenuKey: Hashable, Sendable {
    public let setAside: Bool
    public let plannedToday: Bool
  }

  /// One of a row's blockers in force (`TaskListBlocker`): its title as stored and the line opening it goes to. Its
  /// ids compare by code units, as `ItemID`'s do: `Row`'s equality decides whether a cell is reconfigured, and a
  /// blocker's id changed only in its normalisation would leave the cell holding the old one. The words compare as
  /// `String`s.
  public struct Blocker: Hashable, Sendable {
    /// A row of the blocker on a live page; `day` is the page's date when it is a day page.
    public struct Line: Hashable, Sendable {
      public let pageId: String
      public let blockId: String
      public let day: LocalDate?

      public static func == (lhs: Line, rhs: Line) -> Bool {
        lhs.pageId.hasSameCodeUnits(as: rhs.pageId) && lhs.blockId.hasSameCodeUnits(as: rhs.blockId)
          && lhs.day == rhs.day
      }

      public func hash(into hasher: inout Hasher) {
        hasher.combine(CodeUnitKey(pageId))
        hasher.combine(CodeUnitKey(blockId))
        hasher.combine(day)
      }
    }

    public let taskId: String
    public let words: String
    /// `todoLine`: its row on its own page (`sourcePageId`), else its first; nil when no row is on a live page.
    public let line: Line?

    public static func == (lhs: Blocker, rhs: Blocker) -> Bool {
      lhs.taskId.hasSameCodeUnits(as: rhs.taskId) && lhs.words == rhs.words && lhs.line == rhs.line
    }

    public func hash(into hasher: inout Hasher) {
      hasher.combine(CodeUnitKey(taskId))
      hasher.combine(words)
      hasher.combine(line)
    }

    /// Where a tap opens it: its line on a live day page; nil for a line on any other page, or none.
    public var opens: (day: LocalDate, blockId: String)? {
      guard let line, let day = line.day else { return nil }
      return (day, line.blockId)
    }
  }

  public struct Row: Hashable, Sendable {
    public let id: ItemID
    public let taskId: String
    /// The title as stored.
    public let words: String
    public let depth: Int
    /// The outside parent's title, nil when none or blank after JavaScript's `trim()`.
    public let parentWords: String?
    /// The date tag (`DateTag.text`, `pageDate` today), or in `Upcoming` the label; nil when the web draws none.
    public let tag: String?
    public let tagPassed: Bool
    /// The list's, not the to-do's: false in `Today` and `Open`, `paused` in `Upcoming`, true in `Not today`.
    public let setAside: Bool
    /// `RepeatRule.markName`; nil when the to-do is no repeat's current one or is not open.
    public let repeatName: String?
    /// `Repeat…` or `Repeat · Every week…` (`RepeatEditor.menuLabel(rule: index.repeatRule(of:), title:)`); nil when it
    /// does not repeat and its title is blank (unreachable in a list: a list holds no to-do with no words).
    public let repeatLabel: String?
    public let blockedBy: String?
    /// `Blocked by…` or `Blocked by 2…` (`BlockerPicker.label`): it counts every link to a to-do, in force or not.
    public let blockedByLabel: String
    /// Its blockers in force, in link order (`index.blockers(of:)`): what `blockedBy` words.
    public let blockers: [Blocker]
    public let menuKey: MenuKey

    /// What VoiceOver reads for the words: `under <parent>, ` when it has one, then the words, the tag, `Not today` (an
    /// Upcoming row set aside), comma-joined. Never the repeat's name nor `Blocked by …`: the repeat mark and the line
    /// are elements of their own (§17.10).
    public var spoken: String {
      var parts: [String] = []
      if let parentWords { parts.append("under \(parentWords)") }
      parts.append(words)
      if let tag { parts.append(tag) }
      if id.view == .upcoming, setAside { parts.append("Not today") }
      return parts.joined(separator: ", ")
    }

    public var circleLabel: String { "Mark \(words) done" }
    public var menuLabel: String { "Actions for \(words)" }
  }

  public struct Section: Hashable, Sendable {
    /// `Upcoming`'s date and its title (`DayWords.longLabel`); nil in the other views.
    public let date: LocalDate?
    public let title: String?
    public let rows: [Row]
  }

  public let view: View
  /// The today the lists, their tags and their menus were made for.
  public let today: LocalDate
  /// Empty when the list is: the screen shows `empty`.
  public let sections: [Section]
  public let empty: String
  /// At most four, one per key a row has.
  public let menus: [MenuKey: RowMenu]

  private let itemsByTask: [CodeUnitKey: [ItemID]]
  private let rowsByItem: [ItemID: Row]

  private init(view: View, today: LocalDate, sections: [Section]) {
    self.view = view
    self.today = today
    self.sections = sections
    empty = Self.emptySentence(view)
    var menus: [MenuKey: RowMenu] = [:]
    var itemsByTask: [CodeUnitKey: [ItemID]] = [:]
    var rowsByItem: [ItemID: Row] = [:]
    for row in sections.lazy.flatMap(\.rows) {
      if menus[row.menuKey] == nil {
        menus[row.menuKey] = RowMenu.tasks(
          setAside: row.menuKey.setAside, plannedToday: row.menuKey.plannedToday, today: today)
      }
      itemsByTask[CodeUnitKey(row.taskId), default: []].append(row.id)
      rowsByItem[row.id] = row
    }
    self.menus = menus
    self.itemsByTask = itemsByTask
    self.rowsByItem = rowsByItem
  }

  // MARK: The rules

  /// Open for the lists: open, or done and held (the web's `heldWorkspace` draws a held tick as open).
  private static func isOpen(_ task: TodoTask, held: Set<CodeUnitKey>) -> Bool {
    task.status == .open || (task.status == .done && held.contains(CodeUnitKey(task.id)))
  }

  private static func isListed(_ task: TodoTask, held: Set<CodeUnitKey>) -> Bool {
    isOpen(task, held: held) && !Workspace.isBlankInJavaScript(task.title)
  }

  /// The web's `dayPage` for `day`: the index's `dayPageId(on:)` when it walked for ancestry, else the first page of type
  /// `daily` dated that day whose trash stamp is absent or empty (the rule `dayPageId(on:)` applies), found with one
  /// scan of the pages.
  private static func dayPageId(on day: LocalDate, workspace: Workspace, index: TodoIndex) -> String? {
    if index.hasAncestry { return index.dayPageId(on: day) }
    return workspace.pages.first { $0.type == "daily" && $0.date == day && ($0.trashedAt?.isEmpty ?? true) }?.id
  }

  /// `todoLine` (`todos-source.ts`): the first to-do of the id's row on its `sourcePageId` page, else its first row;
  /// `rows(of:)` is in the workspace's page order, then each page's document order, as `taskRows` walks.
  private static func todoLine(of taskId: String, index: TodoIndex) -> Blocker.Line? {
    guard let task = index.task(taskId) else { return nil }
    let rows = index.rows(of: taskId)
    let ownPage = task.sourcePageId.flatMap { source in rows.first { $0.pageId.hasSameCodeUnits(as: source) } }
    guard let found = ownPage ?? rows.first else { return nil }
    return Blocker.Line(pageId: found.pageId, blockId: found.blockId, day: found.day)
  }

  /// `getUpcomingByDate`'s facts of a to-do: its planned day, its Start and its Due, each from `tomorrow` on, in the
  /// order the web meets them (`do`, `start`, `due`).
  private static func upcomingFacts(of task: TodoTask, index: TodoIndex, from tomorrow: LocalDate)
    -> [(kind: UpcomingKind, date: LocalDate)]
  {
    let facts: [(UpcomingKind, LocalDate?)] = [
      (.do, index.plannedOn(task.id)), (.start, task.attentionOn), (.due, task.deadlineOn),
    ]
    return facts.compactMap { kind, date in
      guard let date, tomorrow <= date else { return nil }
      return (kind, date)
    }
  }

  /// Whether `of` would list `taskId` in `view` (in `Upcoming`, under any date), read for that to-do alone; any index
  /// of `workspace`. For one to-do at a tap: without ancestry, `Today` scans the workspace's pages once, so never call it
  /// per row per state; `of` is the reading for a screen.
  public static func holds(
    _ taskId: String, in view: View, workspace: Workspace, index: TodoIndex, today: LocalDate,
    holding held: Set<String>
  ) -> Bool {
    let heldKeys = Set(held.map(CodeUnitKey.init))
    guard let task = index.task(taskId), isListed(task, held: heldKeys) else { return false }
    switch view {
    case .today:
      guard !task.id.isEmpty, let page = dayPageId(on: today, workspace: workspace, index: index) else { return false }
      return index.rows(of: task.id).contains { $0.role == .plan && $0.pageId.hasSameCodeUnits(as: page) }
    case .open:
      return !task.paused && (index.plannedOn(task.id).map { $0 <= today } ?? true)
    case .notToday:
      return task.paused
    case .upcoming:
      guard let tomorrow = today.adding(days: 1) else { return false }
      return !upcomingFacts(of: task, index: index, from: tomorrow).isEmpty
    }
  }

  /// The list `view` of `workspace` (§15.5): `index` is of `workspace`, built with `ancestry`; `held` the to-dos whose
  /// tick is held, each counting as open for which list it is in. Every row's facts are read from the index; nothing
  /// searches the workspace per row. Each to-do once, its first by code units.
  public static func of(
    _ view: View, in workspace: Workspace, index: TodoIndex, today: LocalDate, holding held: Set<String>
  ) -> TaskLists {
    precondition(index.hasAncestry, "TaskLists.of reads the outline: build the index with ancestry")
    let heldKeys = Set(held.map(CodeUnitKey.init))

    /// The first to-do of each id, in the workspace's order, that the list's rule takes.
    func firstOfEach(where takes: (TodoTask) -> Bool) -> [TodoTask] {
      var met = Set<CodeUnitKey>()
      return workspace.tasks.filter { met.insert(CodeUnitKey($0.id)).inserted && isListed($0, held: heldKeys) && takes($0) }
    }

    func row(_ id: String, depth: Int, outsideParent: String?, setAside: Bool, date: LocalDate? = nil, label: String? = nil)
      -> Row?
    {
      guard let task = index.task(id) else { return nil }
      let parentTitle = outsideParent.flatMap { index.task($0)?.title }
      let tag = label ?? DateTag.text(for: task, today: today, pageDate: today, planned: index.plannedOn(id))
      let blockersInForce = index.blockers(of: id)
      return Row(
        id: ItemID(view: view, date: date, taskId: task.id), taskId: task.id, words: task.title, depth: depth,
        parentWords: parentTitle.flatMap { Workspace.isBlankInJavaScript($0) ? nil : $0 },
        tag: tag.isEmpty ? nil : tag, tagPassed: task.deadlinePassed(today: today), setAside: setAside,
        // A repeat is only ever of an open to-do, so a held done to-do (whose repeat moved on) draws none.
        repeatName: index.repeatRule(of: id)?.markName,
        repeatLabel: RepeatEditor.menuLabel(rule: index.repeatRule(of: id), title: task.title),
        blockedBy: Blockers.words(blockersInForce),
        blockedByLabel: BlockerPicker.label(linkedCount: index.linkedBlockers(of: id).count),
        blockers: blockersInForce.map {
          Blocker(taskId: $0.id, words: $0.title, line: todoLine(of: $0.id, index: index))
        },
        menuKey: MenuKey(setAside: setAside, plannedToday: index.plannedOn(id) == today))
    }

    func list(_ ids: [String], setAside: Bool) -> [Section] {
      let rows = TaskTree.rows(of: ids, index: index).compactMap {
        row($0.id, depth: $0.depth, outsideParent: $0.outsideParent, setAside: setAside)
      }
      return rows.isEmpty ? [] : [Section(date: nil, title: nil, rows: rows)]
    }

    switch view {
    case .today:
      guard let page = index.dayPageId(on: today) else { break }
      var met = Set<CodeUnitKey>()
      let ids = index.planRows(onPage: page).filter { id in
        guard !id.isEmpty, met.insert(CodeUnitKey(id)).inserted, let task = index.task(id) else { return false }
        return isListed(task, held: heldKeys)
      }
      return TaskLists(view: view, today: today, sections: list(ids, setAside: false))
    case .open:
      let tasks = firstOfEach { !$0.paused && (index.plannedOn($0.id).map { $0 <= today } ?? true) }
      return TaskLists(view: view, today: today, sections: list(tasks.map(\.id), setAside: false))
    case .notToday:
      return TaskLists(view: view, today: today, sections: list(firstOfEach { $0.paused }.map(\.id), setAside: true))
    case .upcoming:
      guard let tomorrow = today.adding(days: 1) else { break }
      var byDate: [LocalDate: [(task: TodoTask, kinds: [UpcomingKind])]] = [:]
      var placeInDate: [LocalDate: [CodeUnitKey: Int]] = [:]
      for task in firstOfEach(where: { _ in true }) {
        for (kind, date) in upcomingFacts(of: task, index: index, from: tomorrow) {
          let key = CodeUnitKey(task.id)
          if let place = placeInDate[date]?[key] {
            if !byDate[date]![place].kinds.contains(kind) { byDate[date]![place].kinds.append(kind) }
          } else {
            placeInDate[date, default: [:]][key] = byDate[date, default: []].count
            byDate[date, default: []].append((task, [kind]))
          }
        }
      }
      let sections = byDate.keys.sorted().map { date -> Section in
        // Each row's keys are worked out once, not inside the comparator; the place met breaks a tie, so the order
        // is total and needs no stable sort. The places are sorted and the entries gathered once, and a pair of rows is
        // compared by one `memcmp` of their keys' bytes: a date of 2,910 rows took 131 ms of a 194 ms reading
        // otherwise (Debug).
        let entries = byDate[date]!
        let keys = entries.map { JavaScriptCollation.bytes(of: [Self.createdOn($0.task), $0.task.id]) }
        let ordered = entries.indices.sorted { a, b in
          let compared = JavaScriptCollation.order(keys[a], keys[b])
          return compared != 0 ? compared < 0 : a < b
        }.map { entries[$0] }
        let kinds = Dictionary(ordered.map { (CodeUnitKey($0.task.id), $0.kinds) }, uniquingKeysWith: { first, _ in first })
        let rows = TaskTree.rows(of: ordered.map(\.task.id), index: index).compactMap { placed -> Row? in
          guard let task = index.task(placed.id) else { return nil }
          let label = upcomingLabel(kinds: kinds[CodeUnitKey(placed.id)] ?? [], due: task.deadlineOn, today: today)
          return row(
            placed.id, depth: placed.depth, outsideParent: placed.outsideParent, setAside: task.paused, date: date,
            label: label)
        }
        return Section(date: date, title: DayWords.longLabel(date), rows: rows)
      }
      return TaskLists(view: view, today: today, sections: sections)
    }
    return TaskLists(view: view, today: today, sections: [])
  }

  /// The stored `createdOn` as the web compares it (`""` when absent), not read as a date.
  private static func createdOn(_ task: TodoTask) -> String { task.raw["createdOn"]?.stringValue ?? "" }

  // MARK: Reading

  /// The row's menu: its key's menu, then the third group, untitled: `Blocked by…` always, then `Repeat…` when the row
  /// has a label (`listRowMenu`); `more` gains the same items after `Pick date…`, `swipe` is unchanged. `Repeat…` stays
  /// the last group's (the mark chooses it there). Built when asked, never stored per row.
  public func menu(of row: Row) -> RowMenu {
    let keyed =
      menus[row.menuKey]
      ?? RowMenu.tasks(setAside: row.menuKey.setAside, plannedToday: row.menuKey.plannedToday, today: today)
    let third =
      [RowMenu.Item(title: row.blockedByLabel, action: .pickBlockers, destructive: false)]
      + (row.repeatLabel.map { [RowMenu.Item(title: $0, action: .editRepeat, destructive: false)] } ?? [])
    return RowMenu(
      groups: keyed.groups + [RowMenu.Group(title: nil, items: third)], swipe: keyed.swipe, more: keyed.more + third)
  }

  /// Every item of a to-do, in the lists' order.
  public func rows(of taskId: String) -> [ItemID] { itemsByTask[CodeUnitKey(taskId)] ?? [] }

  public func lists(_ taskId: String) -> Bool { itemsByTask[CodeUnitKey(taskId)] != nil }

  public func row(_ id: ItemID) -> Row? { rowsByItem[id] }

  // MARK: Words

  public static func label(_ view: View) -> String {
    switch view {
    case .today: "Today"
    case .upcoming: "Upcoming"
    case .open: "Open"
    case .notToday: "Not today"
    }
  }

  public static func emptySentence(_ view: View) -> String {
    switch view {
    case .today: "Nothing planned for today."
    case .upcoming: "Nothing planned, starting or due after today."
    case .open: "No open tasks."
    case .notToday: "Nothing set aside."
    }
  }

  public static let loading = "Loading tasks…"

  /// `upcomingLabel`: the kinds named `Do`, `Start`, `Due`, in the order `Do, Start, Due`, or `Do, Due, Start` when `due`
  /// is two days or less after `today` (past included), joined by ` · `.
  public static func upcomingLabel(kinds: [UpcomingKind], due: LocalDate?, today: LocalDate) -> String {
    let dueFirst = due.map { today.days(to: $0) <= 2 } ?? false
    let order: [UpcomingKind] = dueFirst ? [.do, .due, .start] : [.do, .start, .due]
    return order.filter(kinds.contains).map { kind in
      switch kind {
      case .do: "Do"
      case .start: "Start"
      case .due: "Due"
      }
    }.joined(separator: " · ")
  }
}
