import DaythreadCore
import DaythreadEditor

/// The composer of the page's guest rows: their ids, where they go on a page's words, every `GuestRow` the page shows,
/// and what a guest's reported action means. Handed what the screen reads (the draft's view, the line's state, the
/// page's words, the hold's answer, the workspace drawn); the screen keeps handing to the list and every action.
struct DayGuests {
  /// The fold's guest id; its rows' are `more-open:<taskId>`.
  static let moreOpenID = "more-open"
  private static let moreOpenRowPrefix = "more-open:"

  static func moreOpenRowID(_ taskId: String) -> String { moreOpenRowPrefix + taskId }

  /// The label row before the events rows on a page with no `Events` heading; the rows' ids are `event:<eventId>`.
  static let eventsLabelID = "events-label"
  private static let eventRowPrefix = "event:"

  static func eventRowID(_ eventId: String) -> String { eventRowPrefix + eventId }

  /// The ids of the actions and taps the guests report (`GuestRow.Action.id`, `GuestRow.Tap.id`), made here and read
  /// back by `meaning(of:_:in:)`.
  enum ActionID {
    /// A suggestion's `checkmark` and `xmark`.
    static let apply = "apply"
    static let skip = "skip"
    /// The fold's tap.
    static let toggle = "toggle"
    /// A row under the fold: its `plus`.
    static let add = "add"
    /// An events row's tap.
    static let open = "open"

    /// A menu of days' items (`DayMenu`): `day:2026-11-28@2026-11-26`, or `day:2026-11-28` with no `madeFor`; `pick@2026-11-26`
    /// or `pick`. The `@` day is the app's today when the menu was made (§14.4).
    static func day(_ date: LocalDate, madeFor: LocalDate? = nil) -> String {
      "day:\(date.value)" + (madeFor.map { "@\($0.value)" } ?? "")
    }

    static func pickDay(madeFor: LocalDate? = nil) -> String { "pick" + (madeFor.map { "@\($0.value)" } ?? "") }

    /// Reads either back; nil for any other id.
    static func choice(of id: String) -> (choice: DayMenu.Choice, madeFor: LocalDate?)? {
      let parts = id.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
      var madeFor: LocalDate?
      if parts.count == 2 {
        guard let made = LocalDate(String(parts[1])) else { return nil }
        madeFor = made
      }
      let head = String(parts[0])
      if head == "pick" { return (.pick, madeFor) }
      guard head.hasPrefix("day:"), let date = LocalDate(String(head.dropFirst(4))) else { return nil }
      return (.day(date), madeFor)
    }
  }

  /// The time column's width samples handed to the editor: with tabular figures every time of one half of the day is
  /// as wide as `12:00` of it, and `AM` is wider than `PM`.
  static let timeColumn = ["12:00 AM", "12:00 PM", "All day"]

  /// What the events rows are read from: the workspace drawn, its index, and the page and day shown.
  struct EventSource: Equatable {
    let workspace: Workspace
    /// Compared through `workspace` only: the index is of it.
    let index: TodoIndex
    /// Nil: a later day with no page (the web's `page={null}`), so no event is on this page.
    let pageId: String?
    let day: LocalDate

    static func == (a: EventSource, b: EventSource) -> Bool {
      a.day == b.day && samePage(a.pageId, b.pageId) && a.workspace == b.workspace
    }

    /// Two nils are the same; a nil and an id are not.
    private static func samePage(_ a: String?, _ b: String?) -> Bool {
      switch (a, b) {
      case (nil, nil): true
      case (let a?, let b?): a.utf8.elementsEqual(b.utf8)
      default: false
      }
    }
  }

  /// The guests handed, and of them the suggestions' item ids in order: what the line counts and what `Apply all` and
  /// `Dismiss` name, so the line and the rows cannot disagree. `N more open`'s fold and rows are guests, never
  /// suggestions.
  struct Handed: Equatable {
    var guests: [GuestRow]
    var suggestionIDs: [String]

    static let none = Handed(guests: [], suggestionIDs: [])

    /// Today's suggestions as guest rows.
    static func suggestions(_ guests: [GuestRow]) -> Handed {
      Handed(guests: guests, suggestionIDs: guests.map(\.id))
    }

    /// These, then `others` (`N more open`), which the line does not count: after the suggestions on the same line.
    func adding(_ others: [GuestRow]) -> Handed {
      Handed(guests: guests + others, suggestionIDs: suggestionIDs)
    }
  }

  /// The suggestions, where `N more open` goes and the events rows, placed on one page's words.
  struct Placed: Equatable {
    let suggestions: [GuestRow]
    /// Nil: not drawn, the line it follows gone with his typing until the next state.
    let moreOpenAt: GuestRow.Place?
    /// The label, when labelled, then the rows; none when the words do not hold their anchor.
    let events: [GuestRow]
    var placesSuggestions: Bool { !suggestions.isEmpty }

    static let nothing = Placed(suggestions: [], moreOpenAt: nil, events: [])
  }

  enum Meaning: Equatable {
    case apply(itemId: String), skip(itemId: String), toggleFold, add(taskId: String), openEvent(eventId: String)
    /// A day of a suggestion's `Another day`, or its `Pick date…`; `madeFor` is the today the menu was made for.
    case moveTo(itemId: String, date: LocalDate, madeFor: LocalDate?)
    case pickDay(itemId: String, madeFor: LocalDate?)
    case nothing
  }

  /// The fold of `N more open`: folded at first, forgotten when its list empties or the visit ends.
  private(set) var moreOpenIsOpen = false
  /// How many times `place` parsed a page's words (tests read it, as `draftReads`).
  private(set) var placings = 0
  /// How many times `place` read the events rows (`EventRows.of`; tests read it).
  private(set) var eventRowsReads = 0
  /// What was placed last, and what it was placed from: its key (the words, the view, the events' source, the today
  /// the suggestions' menus were made for) and value.
  private var placedOn: (document: String, view: DraftView?, events: EventSource?, today: LocalDate, placed: Placed)?
  /// The to-dos the fold was last worked out with, and where: its tap hands the guests again from these, with no read
  /// of the draft.
  private var drawnMoreOpen: (tasks: [DraftView.OpenTask], place: GuestRow.Place)?

  /// The suggestions, `N more open`'s place and the events rows on `document`'s words. The words are parsed once
  /// (`Document.blocks`), and those blocks are handed to `EventRows.of`; kept while the words (code units), `view` and
  /// `events` are all the same, so a state with the same words and a new chip places again. `view` nil and `events`
  /// nil place nothing of theirs, and `events` of a day with no event (none in its index) counts as nil: a page with
  /// no draft and no event of its day is not parsed. The key stays the source, so a chip added to the day in a later
  /// state places again. A suggestion or the rows whose anchor his typing removed are not among them until the next
  /// state, nor is `N more open` when the line it follows is gone. `today` joins the key: the suggestions' menus
  /// (`anotherDay`) are made for it, so a new today places again.
  mutating func place(on document: String, view: DraftView?, events: EventSource?, today: LocalDate) -> Placed {
    let drafted = view.map { !$0.suggestions.isEmpty || !$0.moreOpen.isEmpty } ?? false
    let events = events.flatMap { $0.index.events(on: $0.day).isEmpty ? nil : $0 }
    guard drafted || events != nil else { return .nothing }
    if let drawn = placedOn, drawn.document.utf8.elementsEqual(document.utf8), drawn.view == view,
      drawn.events == events, drawn.today == today
    {
      return drawn.placed
    }
    placings += 1
    let blocks = Document.blocks(document)
    let placed = Placed(
      suggestions: view?.suggestions.compactMap { $0.guest(on: blocks, menu: Self.anotherDay(for: $0, today: today)) }
        ?? [],
      moreOpenAt: view.flatMap { $0.moreOpen.isEmpty ? nil : $0.moreOpenPlace(on: blocks) },
      events: events.map { eventGuests(of: $0, on: blocks) } ?? [])
    placedOn = (document, view, events, today, placed)
    return placed
  }

  /// §14.6: a skipped carried suggestion's `Another day` (a to-do he skipped on earlier days, the web's `skips`), its
  /// menu `Move to` with the days of `DayMenu.draftMove` made for `today`, on today's draft; nil for any other.
  static func anotherDay(for suggestion: DraftView.Suggestion, today: LocalDate) -> GuestRow.Menu? {
    guard suggestion.taskId?.isEmpty == false, !suggestion.skipped.isEmpty else { return nil }
    let menu = DayMenu.draftMove(label: DraftMove.moveTo, today: today, on: today)
    return GuestRow.Menu(
      title: DraftMove.anotherDay, label: DraftMove.anotherDay, menuTitle: menu.title,
      items: menu.items.map { GuestRow.Menu.Item(id: $0.id, title: $0.title, spokenName: $0.spokenName) })
  }

  /// A new draft view was read, or the screen let its view go: what was placed is forgotten. The key holds the view, so
  /// no placing would be kept wrongly without this; it lets a page's words and rows go with the view they were placed
  /// for, and makes the next `place` parse afresh (the screen reads a view only for a new workspace or page).
  mutating func viewChanged() {
    placedOn = nil
  }

  /// From the hold's answer: what is handed (the suggestions, then `N more open`'s fold and, open, its rows; `N more
  /// open` only while not `preparing`; then the events rows, in every answer) and what is withheld (what the line counts
  /// while held). `N more open` alone is never held: it is kept back with the suggestions unless the hold began with it
  /// on screen. The events are never held or withheld; at one position they come after the draft's rows, as the web
  /// draws them.
  mutating func compose(_ placed: Placed, view: DraftView?, preparing: Bool, answer: SuggestionHold.Answer)
    -> (handed: Handed, withheld: Handed)
  {
    let wouldDraw = Handed.suggestions(placed.suggestions)
    let moreOpen = moreOpenGuests(at: placed.moreOpenAt, tasks: view?.moreOpen ?? [], preparing: preparing)
    let (drafted, withheld): (Handed, Handed) =
      switch answer {
      case .everything: (wouldDraw.adding(moreOpen), .none)
      case .held(keepingMoreOpen: true): (Handed.none.adding(moreOpen), wouldDraw)
      case .held(keepingMoreOpen: false): (.none, wouldDraw)
      }
    return (drafted.adding(placed.events), withheld)
  }

  /// The fold's tap: `handed` again with the fold flipped, from what it was last drawn with; nil when it is not handed.
  mutating func toggleFold(in handed: Handed) -> Handed? {
    guard let drawn = drawnMoreOpen, handed.guests.contains(where: { $0.id.utf8.elementsEqual(Self.moreOpenID.utf8) })
    else { return nil }
    moreOpenIsOpen.toggle()
    let others = handed.guests.filter { !Self.isMoreOpen($0) }
    // The fold and its rows go where they were, after the suggestions and before the events.
    return Handed(guests: others.filter { !Self.isEvents($0) }, suggestionIDs: handed.suggestionIDs)
      .adding(moreOpenGuests(drawn.tasks, at: drawn.place)).adding(others.filter(Self.isEvents))
  }

  /// The fold is of the visit: folded again when he comes back.
  mutating func visitEnded() {
    moreOpenIsOpen = false
  }

  /// A guest's report as what it means, against what was handed (a suggestion's only while it is among
  /// `handed.suggestionIDs`; a day or `Pick date…` only from one handed with a menu; any other id means nothing).
  func meaning(of guestID: String, _ actionID: String, in handed: Handed) -> Meaning {
    if handed.suggestionIDs.contains(where: { $0.utf8.elementsEqual(guestID.utf8) }) {
      if actionID == ActionID.apply { return .apply(itemId: guestID) }
      if actionID == ActionID.skip { return .skip(itemId: guestID) }
      // A menu's choice only from a suggestion handed with a menu.
      guard handed.guests.contains(where: { $0.menu != nil && $0.id.utf8.elementsEqual(guestID.utf8) }) else {
        return .nothing
      }
      switch ActionID.choice(of: actionID) {
      case (.day(let date), let madeFor)?: return .moveTo(itemId: guestID, date: date, madeFor: madeFor)
      case (.pick, let madeFor)?: return .pickDay(itemId: guestID, madeFor: madeFor)
      case nil: return .nothing
      }
    } else if guestID.utf8.elementsEqual(Self.moreOpenID.utf8) {
      return actionID == ActionID.toggle ? .toggleFold : .nothing
    } else if guestID.utf8.starts(with: Self.moreOpenRowPrefix.utf8), actionID == ActionID.add {
      return .add(taskId: String(guestID.dropFirst(Self.moreOpenRowPrefix.count)))
    } else if guestID.utf8.starts(with: Self.eventRowPrefix.utf8), actionID == ActionID.open {
      return .openEvent(eventId: String(guestID.dropFirst(Self.eventRowPrefix.count)))
    }
    return .nothing
  }

  // MARK: The events rows (§14.7)

  /// The day's events rows on a page of `blocks`, all at their anchor: after the last row of its whole block (none when
  /// `blocks` do not hold it), or before the first line.
  private mutating func eventGuests(of source: EventSource, on blocks: [Block]) -> [GuestRow] {
    eventRowsReads += 1
    guard let rows = EventRows.of(blocks: blocks, pageId: source.pageId, day: source.day, index: source.index) else {
      return []
    }
    let place: GuestRow.Place
    if let afterId = rows.anchor.afterId {
      guard let last = BlockRows.lastRowID(ofBlock: afterId, in: blocks) else { return [] }
      place = .after(lineID: last)
    } else {
      place = .after(lineID: nil)
    }
    let label = GuestRow(
      id: Self.eventsLabelID, place: place, kind: .label, words: "Events", detail: "", spokenKind: "", actions: [],
      wordsInk: .secondary)
    return (rows.anchor.labelled ? [label] : [])
      + rows.rows.map { row in
        GuestRow(
          id: Self.eventRowID(row.eventId), place: place,
          kind: .timed(GuestRow.LeadingText(text: row.time, quiet: row.timeIsQuiet, widest: Self.timeColumn)),
          words: row.title, detail: row.place, spokenKind: "", actions: [],
          tap: row.target == nil ? nil : GuestRow.Tap(id: ActionID.open), wordsInk: Self.ink(row.titleInk),
          detailInk: .tertiary, detailSymbol: "arrow.turn.down.right")
      }
  }

  private static func ink(_ ink: EventRows.Row.Ink) -> GuestRow.Ink {
    switch ink {
    case .label: .primary
    case .secondary: .secondary
    case .tertiary: .tertiary
    }
  }

  /// Where the events line goes: the first of the events rows handed (the label, when they are labelled).
  static func firstEventsGuest(in handed: Handed) -> String? {
    handed.guests.first(where: isEvents)?.id
  }

  private static func isEvents(_ guest: GuestRow) -> Bool {
    guest.id.utf8.elementsEqual(eventsLabelID.utf8) || guest.id.utf8.starts(with: eventRowPrefix.utf8)
  }

  // MARK: N more open (§13.5)

  /// `N more open`'s guests at `place`, as the line's state lets them be drawn: while it is `ready`, `failed` or
  /// `offline`, not `Preparing…`. An empty list draws nothing and forgets the fold.
  private mutating func moreOpenGuests(at place: GuestRow.Place?, tasks: [DraftView.OpenTask], preparing: Bool)
    -> [GuestRow]
  {
    if tasks.isEmpty { moreOpenIsOpen = false }
    guard let place, !tasks.isEmpty, !preparing else {
      drawnMoreOpen = nil
      return []
    }
    drawnMoreOpen = (tasks, place)
    return moreOpenGuests(tasks, at: place)
  }

  /// The fold, then, while it is open, a row for each to-do with its `plus`.
  private func moreOpenGuests(_ tasks: [DraftView.OpenTask], at place: GuestRow.Place) -> [GuestRow] {
    let fold = GuestRow(
      id: Self.moreOpenID, place: place, kind: .line, words: DraftMoreOpen.words(tasks.count), detail: "",
      spokenKind: "", actions: [], tap: GuestRow.Tap(id: ActionID.toggle, disclosure: moreOpenIsOpen ? .open : .folded))
    guard moreOpenIsOpen else { return [fold] }
    return [fold]
      + tasks.map { task in
        GuestRow(
          id: Self.moreOpenRowID(task.taskId), place: place, kind: .todo, words: task.title,
          detail: task.since.map(DayWords.shortLabel) ?? "", spokenKind: "",
          actions: [
            GuestRow.Action(
              id: ActionID.add, symbol: "plus", label: DraftMoreOpen.addLabel(task.title), spokenName: DraftMoreOpen.addToday)
          ])
      }
  }

  private static func isMoreOpen(_ guest: GuestRow) -> Bool {
    guest.id.utf8.elementsEqual(moreOpenID.utf8) || guest.id.utf8.starts(with: moreOpenRowPrefix.utf8)
  }
}

extension DraftView {
  /// Where `N more open` is drawn on a page of `blocks`: after the last row of `moreOpenAfterId`'s whole block (else
  /// the planning end's), after the suggestions placed there; with neither, at the start of the page. Nil, not
  /// drawn, when `blocks` do not hold that block (his typing took it away: drawn again at the next state).
  func moreOpenPlace(on blocks: [Block]) -> GuestRow.Place? {
    guard let anchor = moreOpenAfterId ?? planningEndId else { return .after(lineID: nil) }
    return BlockRows.lastRowID(ofBlock: anchor, in: blocks).map { .after(lineID: $0) }
  }
}

extension DraftView.Suggestion {
  /// The guest row it is drawn as on a page of `blocks` (the top-level blocks the list draws): after the last row of
  /// its anchor's whole block (no anchor: before the first line); a fill in the place of that row instead (an empty
  /// slot has no rows under it, so that is its own row), which the editor draws after the slot while he is in it or
  /// it holds words. Nil, not drawn, when `blocks` do not hold its anchor (his typing took it away since the state it
  /// was placed on: drawn again at the next).
  func guest(on blocks: [Block]) -> GuestRow? {
    guest(on: blocks, menu: nil)
  }

  /// `guest(on:)`, its small text ending in `menu` (`DayGuests.anotherDay`), when given.
  func guest(on blocks: [Block], menu: GuestRow.Menu?) -> GuestRow? {
    let place: GuestRow.Place
    if let anchorId {
      guard let last = BlockRows.lastRowID(ofBlock: anchorId, in: blocks) else { return nil }
      place = kind == .fill ? .replacing(lineID: last) : .after(lineID: last)
    } else {
      place = .after(lineID: nil)
    }
    let kind: GuestRow.Kind =
      switch mark {
      case .todo: .todo
      case .bullet: .bullet
      case .line: .line
      }
    return GuestRow(
      id: id, place: place, kind: kind, depth: 0, words: words, detail: detail ?? "", spokenDetail: spokenDetail,
      spokenKind: "Suggestion",
      actions: [
        GuestRow.Action(id: DayGuests.ActionID.apply, symbol: "checkmark", label: applyLabel, spokenName: "Apply"),
        GuestRow.Action(id: DayGuests.ActionID.skip, symbol: "xmark", label: skipLabel, spokenName: "Skip"),
      ], menu: menu)
  }
}
