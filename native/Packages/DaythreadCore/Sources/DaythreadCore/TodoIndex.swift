import Foundation

/// An id as the web compares it: by code units (`===`), not by canonical equivalence as a Swift `String` does.
struct CodeUnitKey: Hashable, Sendable {
  let units: [UInt8]
  init(_ text: String) { units = Array(text.utf8) }
}

/// Anything but exactly "plan" reads as a reference (`rowRole`).
public enum RowRole: Hashable, Sendable {
  case plan, reference

  public init(_ prop: JSONValue?) {
    self = prop?.stringValue?.hasSameCodeUnits(as: "plan") == true ? .plan : .reference
  }
}

/// A row of a to-do on a live page (not in Trash, not a template, not a day's draft), as `taskRows` gives it.
public struct TaskRow: Hashable, Sendable {
  public let pageId: String
  /// The page's date when it is a day page; nil otherwise.
  public let day: LocalDate?
  public let blockId: String
  public let role: RowRole
}

/// What the rows of a workspace say about its to-dos, read once per workspace value: a keystroke that draws
/// one row never reads every page again. Build one for each workspace a screen is given, and read every row from it.
///
/// Building it parses each live page's document once, each draft page once, and the workspace's repeats and links.
/// Nothing it answers reads a document again: the same walk notes where each line a stored draft says it came from
/// first sits (`decidedMatch`'s `sourceDay`). It is a value: a caller keeps it beside the workspace it was built from
/// (for a screen, in the model that holds the workspace) and builds a new one when that workspace changes.
public struct TodoIndex: Sendable {
  /// By id, the first to-do of the workspace's list that has it: what `Workspace.task(_:)` answers, found at once.
  private var tasksById: [CodeUnitKey: TodoTask] = [:]
  private var rowsByTask: [CodeUnitKey: [TaskRow]] = [:]
  private var plannedDays: [CodeUnitKey: LocalDate] = [:]
  /// The rule in force, from the rule alone (the mark and the menu's label), and beside it the same record read whole
  /// when it reads so (the editor); a record whose rule reads and whose days do not has the first and not the second.
  private var repeatRules: [CodeUnitKey: RepeatRule] = [:]
  private var repeatRecords: [CodeUnitKey: TodoRepeat] = [:]
  private var blockersByTask: [CodeUnitKey: [TodoTask]] = [:]
  /// Every link that reads, in link order, in force or not and whatever its ends are: the loops' walk counts a deleted
  /// to-do's links too (`loopThrough`).
  private(set) var links: [(blocked: String, blocker: String)] = []
  /// By blocked id, the blocker id of each of its links, in link order.
  private var linksByBlocked: [CodeUnitKey: [String]] = [:]
  /// By Due date, the ids of the first to-do of each id, in the workspace's order (`due(on:)`).
  private var dueByDay: [LocalDate: [String]] = [:]
  /// Every draft page not in Trash that reads, in the workspace's order (`takenOver`, `decidedElsewhere`,
  /// `skippedDays` walk them).
  /// `document` is the page's stored text the draft was read from, kept so the next index can tell it unchanged.
  private(set) var dayDrafts: [(pageId: String, parentId: String?, document: String, draft: DayDraft)] = []
  /// By draft page id: `draftOf`'s answer, the first draft page of an id that is not in Trash.
  private var draftsByPageId: [CodeUnitKey: DayDraft] = [:]
  /// The draft pages this index parsed rather than took from the index it reused (public so that the app's tests can
  /// see what an index built behind a screen reused).
  public private(set) var draftsParsed = 0
  /// Draft pages not in Trash whose document is no draft, kept so the next index does not parse them again.
  private var unreadableDrafts: [(pageId: String, document: String)] = []

  /// Every chip event, in the order each id was first met; see `events(on:)`.
  private(set) var eventsInFirstMetOrder: [DayEvent] = []
  /// Where each of those events' line is, in the same order, and each event's place in them by id.
  private(set) var eventPlaces: [EventLinePlace] = []
  private var eventPositions: [CodeUnitKey: Int] = [:]
  /// Where the lines the stored drafts' items say they came from (`from`) first sit on a live page.
  private var sources = BlockSources(sought: [])
  /// What `init(…, ancestry: true)` recorded in the same walk; nil for an index built without it.
  private var ancestryNotes: AncestryNotes?

  /// `previous`, an index of an earlier workspace, lends the drafts it read: a draft page whose document is the same
  /// text, code unit for code unit, as one `previous` read from a page of that id is not parsed again. Nothing else is
  /// taken from it, so any index gives the same answers as none; one of the same workspace's line spares the most.
  ///
  /// `ancestry`: also records, in the same walk, each page's first row of each to-do with the to-do rows above it, each
  /// page's plan rows in document order and each day's first `daily` page; and walks the pages of type `template` not in
  /// Trash for the ancestors only (never for `rows(of:)`, `plannedOn` or anything else). Without it nothing more is
  /// recorded or walked: the index is built as it always was.
  public init(_ workspace: Workspace, reusing previous: TodoIndex? = nil, ancestry: Bool = false) {
    // The drafts first, so the walk over the pages knows which lines' places to note.
    for task in workspace.tasks {
      let key = CodeUnitKey(task.id)
      if tasksById[key] == nil {
        tasksById[key] = task
        if let due = task.deadlineOn { dueByDay[due, default: []].append(task.id) }
      }
    }
    readDrafts(in: workspace, reusing: previous)
    sources = BlockSources(sought: Set(dayDrafts.lazy.flatMap { $0.draft.items.lazy.compactMap(\.from) }))
    var chips = EventCollector()
    var notes: AncestryNotes? = ancestry ? AncestryNotes() : nil
    var trail: [String] = []
    for (position, page) in workspace.pages.enumerated() {
      guard Self.isLive(page) else {
        // A template's rows are an outline's ancestors, never a to-do's place.
        if notes != nil, page.type == "template", !page.isInTrash {
          notes?.beginPage(page, at: position, day: nil, live: false)
          Self.noteAncestors(in: Document.blocks(page.document), notes: &notes, trail: &trail)
        }
        continue
      }
      // A document that does not parse reads as no blocks (`pageNodes`).
      let day = page.type == "daily" ? page.date : nil
      let blocks = Document.blocks(page.document)
      notes?.beginPage(page, at: position, day: day, live: true)
      for (taskId, row) in Self.rows(
        in: blocks, of: page, at: position, day: day, chips: &chips, sources: &sources, notes: &notes, trail: &trail)
      {
        let key = CodeUnitKey(taskId)
        rowsByTask[key, default: []].append(row)
        guard row.role == .plan, let day else { continue }
        if let held = plannedDays[key], !(held < day) { continue }
        plannedDays[key] = day
      }
    }
    // Titles need every page, so only a workspace that holds a chip pays for reading them.
    if !chips.isEmpty {
      let read = chips.events(pages: workspace.pages)
      eventsInFirstMetOrder = read.map(\.event)
      eventPlaces = read.map(\.place)
      for (position, entry) in read.enumerated() { eventPositions[CodeUnitKey(entry.event.id)] = position }
    }
    readRepeats(in: workspace)
    readBlockers(in: workspace)
    ancestryNotes = notes
  }

  /// A page that holds rows: not in Trash (an empty stamp is none, as `Boolean(p.trashedAt)`), not the day template,
  /// not a day's draft (`livePages`).
  static func isLive(_ page: Page) -> Bool {
    !page.isInTrash && page.type != "template" && !page.isDraft
  }

  /// Every to-do row of the blocks, a row before the rows nested under it (`flatNodes`, `isTaskRow`). The same
  /// walk hands each block's chips to `chips` and its id to `sources`, so no document is read twice.
  private static func rows(
    in blocks: [Block], of page: Page, at position: Int, day: LocalDate?, chips: inout EventCollector,
    sources: inout BlockSources, notes: inout AncestryNotes?, trail: inout [String], heading: Block? = nil,
    topLevel: Bool = true
  ) -> [(taskId: String, row: TaskRow)] {
    var found: [(taskId: String, row: TaskRow)] = []
    // One check a call: an index built without ancestry pays nothing more per block.
    let recording = notes != nil
    var heading = heading
    for block in blocks {
      // `sectionTitleOf`: the last top-level heading met, the block itself when it is one; a nested one is no section.
      if topLevel, block.type == "heading" { heading = block }
      var taskId: String?
      if block.type == "task", let id = block.props["taskId"]?.stringValue {
        taskId = id
        let role = RowRole(block.props["role"])
        found.append((id, TaskRow(pageId: page.id, day: day, blockId: block.id, role: role)))
        if recording { notes?.noteRow(id, role: role, above: trail) }
      }
      chips.read(block, on: page, pageDate: day, taskId: taskId, section: heading)
      sources.read(block, at: position)
      let above = recording ? taskId : nil
      if let above { trail.append(above) }
      found += rows(
        in: block.children, of: page, at: position, day: day, chips: &chips, sources: &sources, notes: &notes,
        trail: &trail, heading: heading, topLevel: false)
      if above != nil { trail.removeLast() }
    }
    return found
  }

  /// The ancestors a template page's rows give (`taskAncestry` walks every page not in Trash): nothing else is read.
  private static func noteAncestors(in blocks: [Block], notes: inout AncestryNotes?, trail: inout [String]) {
    for block in blocks {
      var taskId: String?
      if block.type == "task", let id = block.props["taskId"]?.stringValue {
        taskId = id
        notes?.noteRow(id, role: RowRole(block.props["role"]), above: trail)
        trail.append(id)
      }
      noteAncestors(in: block.children, notes: &notes, trail: &trail)
      if taskId != nil { trail.removeLast() }
    }
  }

  /// Each draft page is parsed here and nowhere else: a page of an id already met is not read (`draftOf` takes the
  /// first, and a first that does not parse is no draft, not a reason to take the second), but it is still one of
  /// `dayDrafts` when it reads, as `takenOver` walks every page.
  private mutating func readDrafts(in workspace: Workspace, reusing previous: TodoIndex?) {
    // What `previous` read, by page id: usually one document an id, more only for pages sharing an id.
    // A document that did not read is remembered too (as nil), so it is not parsed again either.
    var read: [CodeUnitKey: [(document: String, draft: DayDraft?)]] = [:]
    for stored in previous?.dayDrafts ?? [] {
      read[CodeUnitKey(stored.pageId), default: []].append((stored.document, stored.draft))
    }
    for stored in previous?.unreadableDrafts ?? [] {
      read[CodeUnitKey(stored.pageId), default: []].append((stored.document, nil))
    }
    var met = Set<CodeUnitKey>()
    for page in workspace.pages where page.isDraft && !page.isInTrash {
      let key = CodeUnitKey(page.id)
      let first = met.insert(key).inserted
      let kept = read[key]?.first(where: { Self.sameText($0.document, page.document) })
      if kept == nil { draftsParsed += 1 }
      guard let draft = kept.map(\.draft) ?? DayDraft(document: page.document) else {
        unreadableDrafts.append((page.id, page.document))
        continue
      }
      dayDrafts.append((page.id, page.parentId, page.document, draft))
      if first { draftsByPageId[key] = draft }
    }
  }

  /// The same text, code unit for code unit (not Swift's canonical equivalence). A string that shares its storage with
  /// the other, as an unchanged page's document does from one workspace value to the next, is known at once.
  private static func sameText(_ a: String, _ b: String) -> Bool {
    var a = a, b = b
    return a.withUTF8 { x in
      b.withUTF8 { y in
        guard x.count == y.count else { return false }
        guard let first = x.baseAddress, let second = y.baseAddress, first != second else { return true }
        return memcmp(first, second, x.count) == 0
      }
    }
  }

  /// `repeatsIn`: an open to-do that is some repeat's current one; of two repeats naming one to-do, the later wins,
  /// as in the web's `Map`. A repeat whose rule does not read is not in force; one whose rule reads is, whole or not.
  private mutating func readRepeats(in workspace: Workspace) {
    guard let records = workspace.rest["todoRepeats"]?.arrayValue, !records.isEmpty else { return }
    let open = Set(workspace.tasks.filter { $0.status == .open }.map { CodeUnitKey($0.id) })
    for record in records {
      guard let taskId = record.objectValue?["taskId"]?.stringValue, open.contains(CodeUnitKey(taskId)),
        let rule = RepeatRule(record)
      else { continue }
      let key = CodeUnitKey(taskId)
      repeatRules[key] = rule
      repeatRecords[key] = TodoRepeat(record, rule: rule)
    }
  }

  /// `blockedNow` over `liveTaskIds`: a link is in force while both ends have a row on a live page, the blocker is
  /// open (paused still holds) and the to-do itself is open. A link that does not read is not in force, nor kept.
  private mutating func readBlockers(in workspace: Workspace) {
    guard let stored = workspace.rest["links"]?.arrayValue, !stored.isEmpty else { return }
    var live: [CodeUnitKey: TodoTask] = [:]
    for task in workspace.tasks where rowsByTask[CodeUnitKey(task.id)] != nil { live[CodeUnitKey(task.id)] = task }
    links.reserveCapacity(stored.count)
    for link in stored {
      guard let blockedId = link.objectValue?["blockedId"]?.stringValue,
        let blockerId = link.objectValue?["blockerId"]?.stringValue
      else { continue }
      let blockedKey = CodeUnitKey(blockedId)
      links.append((blockedId, blockerId))
      linksByBlocked[blockedKey, default: []].append(blockerId)
      guard let blocked = live[blockedKey], let blocker = live[CodeUnitKey(blockerId)],
        blocked.status == .open, blocker.status == .open
      else { continue }
      blockersByTask[blockedKey, default: []].append(blocker)
    }
  }

  /// `draftOf`: the draft of a day page, from the draft pages the index parsed once (not in Trash; the first of an id).
  public func dayDraft(of dayPageId: String) -> DayDraft? {
    draftsByPageId[CodeUnitKey(Workspace.draftPageId(of: dayPageId))]
  }

  /// The place among the workspace's pages of the first live page holding a block of this id, for a line some stored
  /// draft's item says it came from: `.some(nil)` when no live page holds it, nil when the index did not look.
  func firstLivePage(holding blockId: String) -> Int?? { sources.firstLivePage(holding: blockId) }

  /// The standing draft rule of `use-day-draft.ts:91`: stored, and not stale.
  public func draftStands(for dayPageId: String) -> Bool {
    dayDraft(of: dayPageId).map { !$0.stale } ?? false
  }

  /// `plannedAfter`'s question for one to-do: a plan row on a day page dated after `day`.
  public func isPlanned(_ taskId: String, after day: LocalDate) -> Bool {
    rows(of: taskId).contains { $0.role == .plan && ($0.day.map { day < $0 } ?? false) }
  }

  /// `plannedOn`: the newest day page holding a plan row of it; nil when none does.
  public func plannedOn(_ taskId: String) -> LocalDate? { plannedDays[CodeUnitKey(taskId)] }

  /// `Workspace.task(_:)`: the first to-do of the workspace with this id (by code units), found without a search.
  public func task(_ id: String) -> TodoTask? { tasksById[CodeUnitKey(id)] }

  /// In page order, then document order.
  public func rows(of taskId: String) -> [TaskRow] { rowsByTask[CodeUnitKey(taskId)] ?? [] }

  /// The event of this id, by code units; nil when the index has none.
  public func event(_ id: String) -> DayEvent? {
    eventPositions[CodeUnitKey(id)].map { eventsInFirstMetOrder[$0] }
  }

  /// Of the event's chosen holder; nil for an id the index has no event of.
  public func linePlace(ofEvent id: String) -> EventLinePlace? {
    eventPositions[CodeUnitKey(id)].map { eventPlaces[$0] }
  }

  /// The event's line resolved as `resolveLine` would, from the index alone: it takes no workspace, so it reads and
  /// searches no page. A to-do's chip follows its to-do (`index.task`, `rows(of:)`, `plannedOn`); any other chip is on
  /// its holder's live page (`linePlace`'s date). Nil for an id the index has no event of.
  public func target(ofEvent id: String) -> LineTarget.Resolved? {
    guard let event = event(id), let place = linePlace(ofEvent: id) else { return nil }
    if let taskId = event.taskId, let followed = followedRow(of: taskId, from: event.pageId) { return followed }
    return LineTarget.Resolved(state: .live, pageId: event.pageId, blockId: event.lineId, day: place.pageDate)
  }

  /// Whether the index was built with `ancestry: true`.
  public var hasAncestry: Bool { ancestryNotes != nil }

  /// `taskAncestry`'s entry (`task-tree.ts:20-44`): the chosen page is the first holder (in the workspace's page order)
  /// of type `daily` dated `plannedOn(taskId)`, else the holder of type `daily` with the latest date, else the first
  /// holder. Of several day pages of the latest date the web takes the last in page order: its comparator never answers
  /// 0, so the engine's sort decides, and `tasks/tree.json`'s `two-day-pages-of-one-date` records that it puts the later
  /// one first (for two pages the second; for three or more the last).
  /// Nil without `ancestry`, for an id that is no to-do of the workspace, for a to-do with no row on a page not in
  /// Trash, or with no to-do row above its row there.
  public func ancestry(of taskId: String) -> TaskAncestry? {
    let key = CodeUnitKey(taskId)
    guard let holders = ancestryNotes?.holders[key], tasksById[key] != nil else { return nil }
    var chosen = plannedOn(taskId).flatMap { planned in holders.first { $0.day == planned } }
    if chosen == nil {
      for holder in holders {
        guard let day = holder.day else { continue }
        if let best = chosen?.day, day < best { continue }
        chosen = holder
      }
    }
    let page = chosen ?? holders[0]
    return page.parents.isEmpty ? nil : TaskAncestry(parents: page.parents, fromDay: page.day)
  }

  /// The web's `dayPage`: the first page of type `daily` dated `day` whose `trashedAt` is absent or empty. Nil without
  /// `ancestry`.
  public func dayPageId(on day: LocalDate) -> String? { ancestryNotes?.dayPages[day] }

  /// The place in the workspace's pages of `dayPageId(on:)`'s page; nil without `ancestry` or with no such page.
  public func dayPagePosition(on day: LocalDate) -> Int? { ancestryNotes?.dayPositions[day] }

  /// The ids of the to-dos whose Due date is `day`: the first to-do of each id, in the workspace's order, whatever
  /// their status (the caller reads it); recorded with or without `ancestry`.
  public func due(on day: LocalDate) -> [String] { dueByDay[day] ?? [] }

  /// The to-do ids of the page's plan rows (`role` exactly `plan`), in document order, every row; empty without
  /// `ancestry` or for a page that is not live. Of two pages sharing an id, the first.
  public func planRows(onPage pageId: String) -> [String] { ancestryNotes?.plans[CodeUnitKey(pageId)] ?? [] }

  /// The open to-do's current repeat, whole (`repeatsIn`: of two naming one to-do, the later whose rule reads wins).
  /// Nil when that record does not read whole (`TodoRepeat.init?`), though its rule is in force.
  public func todoRepeat(of taskId: String) -> TodoRepeat? { repeatRecords[CodeUnitKey(taskId)] }

  /// The rule of the repeat whose current to-do this is, when the to-do is open (`repeatsIn`).
  public func repeatRule(of taskId: String) -> RepeatRule? { repeatRules[CodeUnitKey(taskId)] }

  /// Its blockers in force, in the order the links were made (`blockedNow` over `liveTaskIds`); empty when none.
  public func blockers(of taskId: String) -> [TodoTask] { blockersByTask[CodeUnitKey(taskId)] ?? [] }

  /// `linkedBlockers` (`blockers-view.ts:21`): the blocker of each of its links that is a to-do of the workspace, in
  /// force or not, in link order; a link repeated counts twice. What the picker ticks and the menu counts.
  public func linkedBlockers(of taskId: String) -> [String] {
    (linksByBlocked[CodeUnitKey(taskId)] ?? []).filter { tasksById[CodeUnitKey($0)] != nil }
  }

  /// The blocker id of each link of this blocked id, in link order, whatever either end is (`loopThrough`'s map).
  func blockerIds(ofBlocked key: CodeUnitKey) -> [String] { linksByBlocked[key] ?? [] }

  /// `liveTaskIds`: a row of it is on a live page.
  public func isLive(_ taskId: String) -> Bool { rowsByTask[CodeUnitKey(taskId)] != nil }

  /// The day `task` has been carried since, when it is open on today's plan and that is at least a week ago
  /// (`carriedSince` in `src/domain/carried.ts`). It counts from the later of the day it was first saved and the last
  /// day chosen for it: a plan row on a day counts as chosen unless that day's draft applied the to-do.
  public func carriedSince(_ task: TodoTask, today: LocalDate) -> LocalDate? {
    guard task.status == .open, !task.paused, !Workspace.isBlankInJavaScript(task.title),
      plannedOn(task.id) == today
    else { return nil }
    let taskKey = CodeUnitKey(task.id)
    // A to-do without a readable `createdOn` has no start: any plan day is later than it.
    var since = task.raw["createdOn"]?.stringValue.flatMap(LocalDate.init)
    for row in rows(of: task.id) {
      guard row.role == .plan, let day = row.day, day <= today else { continue }
      if let since, day <= since { continue }
      if dayDraft(of: row.pageId)?.appliedTaskIds.contains(taskKey) == true { continue }
      since = day
    }
    guard let since, let weekAgo = today.adding(days: -7), since <= weekAgo else { return nil }
    return since
  }
}

/// The web's `Ancestry` (`task-tree.ts:11`): the to-do rows above a to-do's row on its chosen page, nearest first, never
/// itself; `fromDay` that page's date when it is a day page (the web's `from`, `''` otherwise).
public struct TaskAncestry: Hashable, Sendable {
  public let parents: [String]
  public let fromDay: LocalDate?
}

/// What one walk over the pages notes for `ancestry(of:)`, `dayPageId(on:)` and `planRows(onPage:)`.
private struct AncestryNotes: Sendable {
  struct Holder: Sendable {
    /// The page's date when it is a day page.
    let day: LocalDate?
    let parents: [String]
  }

  /// By to-do: the pages holding a row of it not in Trash, in the workspace's order, each with its first row's parents.
  private(set) var holders: [CodeUnitKey: [Holder]] = [:]
  private(set) var plans: [CodeUnitKey: [String]] = [:]
  private(set) var dayPages: [LocalDate: String] = [:]
  /// Beside `dayPages`: each of those pages' place in the workspace's pages.
  private(set) var dayPositions: [LocalDate: Int] = [:]

  private var day: LocalDate?
  private var metOnPage = Set<CodeUnitKey>()
  private var plansOn: CodeUnitKey?
  private var pagesMet = Set<CodeUnitKey>()

  mutating func beginPage(_ page: Page, at position: Int, day: LocalDate?, live: Bool) {
    self.day = day
    // A fresh set: keeping a huge page's capacity would charge every later page for it.
    metOnPage = []
    plansOn = nil
    if let day, dayPages[day] == nil {
      dayPages[day] = page.id
      dayPositions[day] = position
    }
    let key = CodeUnitKey(page.id)
    if live, pagesMet.insert(key).inserted { plansOn = key }
  }

  /// `above` is the to-do rows around the row, outermost first.
  mutating func noteRow(_ taskId: String, role: RowRole, above: [String]) {
    if role == .plan, let plansOn { plans[plansOn, default: []].append(taskId) }
    guard metOnPage.insert(CodeUnitKey(taskId)).inserted else { return }
    let parents = above.reversed().filter { !$0.hasSameCodeUnits(as: taskId) }
    holders[CodeUnitKey(taskId), default: []].append(Holder(day: day, parents: parents))
  }
}

/// Where each sought block id first sits on a live page, met as the index walks the pages in the workspace's order.
private struct BlockSources: Sendable {
  /// Compared as Swift strings, which may take two ids for one where the web would not: that only notes more blocks
  /// than were sought, each under its own code units, so every id's answer is still its own.
  let sought: Set<String>
  private var firstPage: [CodeUnitKey: Int] = [:]

  init(sought: Set<String>) { self.sought = sought }

  mutating func read(_ block: Block, at position: Int) {
    guard !sought.isEmpty, sought.contains(block.id) else { return }
    let key = CodeUnitKey(block.id)
    if firstPage[key] == nil { firstPage[key] = position }
  }

  func firstLivePage(holding blockId: String) -> Int?? {
    guard sought.contains(blockId) else { return nil }
    return .some(firstPage[CodeUnitKey(blockId)])
  }
}
