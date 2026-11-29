import DaythreadCore
import DaythreadEditor

/// The composer of the page's guest rows: their ids, where they go on a page's words, every `GuestRow` the page shows,
/// and what a guest's reported action means. Handed what the screen reads (the draft's view, the line's state, the
/// page's words, the hold's answer); the screen keeps handing to the list and every action.
struct DayGuests {
  /// The fold's guest id; its rows' are `more-open:<taskId>`.
  static let moreOpenID = "more-open"
  private static let moreOpenRowPrefix = "more-open:"

  static func moreOpenRowID(_ taskId: String) -> String { moreOpenRowPrefix + taskId }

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

  /// The suggestions and where `N more open` goes, placed on one page's words.
  struct Placed: Equatable {
    let suggestions: [GuestRow]
    /// Nil: not drawn, the line it follows gone with his typing until the next state.
    let moreOpenAt: GuestRow.Place?
    var placesSuggestions: Bool { !suggestions.isEmpty }

    static let nothing = Placed(suggestions: [], moreOpenAt: nil)
  }

  enum Meaning: Equatable { case apply(itemId: String), skip(itemId: String), toggleFold, add(taskId: String), nothing }

  /// The fold of `N more open`: folded at first, forgotten when its list empties or the visit ends.
  private(set) var moreOpenIsOpen = false
  /// How many times `place` parsed a page's words (tests read it, as `draftReads`).
  private(set) var placings = 0
  /// What was placed last, and the words it was placed on: worked out again only for other words or another view.
  private var placedOn: (document: String, placed: Placed)?
  /// The to-dos the fold was last worked out with, and where: its tap hands the guests again from these, with no read
  /// of the draft.
  private var drawnMoreOpen: (tasks: [DraftView.OpenTask], place: GuestRow.Place)?

  /// `view`'s suggestions and `N more open`'s place on `document`'s words; kept for the same words and view, so a draw
  /// that changes neither parses no page again. A suggestion whose anchor his typing removed is not among them until
  /// the next state, nor is `N more open` when the line it follows is gone. (Task 8 changes this signature; see there.)
  mutating func place(on document: String, view: DraftView?) -> Placed {
    guard let view, !view.suggestions.isEmpty || !view.moreOpen.isEmpty else { return .nothing }
    if let drawn = placedOn, drawn.document.utf8.elementsEqual(document.utf8) { return drawn.placed }
    placings += 1
    let blocks = Document.blocks(document)
    let placed = Placed(
      suggestions: view.suggestions.compactMap { $0.guest(on: blocks) },
      moreOpenAt: view.moreOpen.isEmpty ? nil : view.moreOpenPlace(on: blocks))
    placedOn = (document, placed)
    return placed
  }

  /// A new draft view was read: what was placed on the last one is forgotten.
  mutating func viewChanged() {
    placedOn = nil
  }

  /// From the hold's answer: what is handed (the suggestions, then `N more open`'s fold and, open, its rows; `N more
  /// open` only while not `preparing`) and what is withheld (what the line counts while held). `N more open` alone is
  /// never held: it is kept back with the suggestions unless the hold began with it on screen.
  mutating func compose(_ placed: Placed, view: DraftView?, preparing: Bool, answer: SuggestionHold.Answer)
    -> (handed: Handed, withheld: Handed)
  {
    let wouldDraw = Handed.suggestions(placed.suggestions)
    let moreOpen = moreOpenGuests(at: placed.moreOpenAt, tasks: view?.moreOpen ?? [], preparing: preparing)
    switch answer {
    case .everything: return (wouldDraw.adding(moreOpen), .none)
    case .held(keepingMoreOpen: true): return (Handed.none.adding(moreOpen), wouldDraw)
    case .held(keepingMoreOpen: false): return (.none, wouldDraw)
    }
  }

  /// The fold's tap: `handed` again with the fold flipped, from what it was last drawn with; nil when it is not handed.
  mutating func toggleFold(in handed: Handed) -> Handed? {
    guard let drawn = drawnMoreOpen, handed.guests.contains(where: { $0.id.utf8.elementsEqual(Self.moreOpenID.utf8) })
    else { return nil }
    moreOpenIsOpen.toggle()
    let others = handed.guests.filter { !Self.isMoreOpen($0) }
    return Handed(guests: others, suggestionIDs: handed.suggestionIDs)
      .adding(moreOpenGuests(drawn.tasks, at: drawn.place))
  }

  /// The fold is of the visit: folded again when he comes back.
  mutating func visitEnded() {
    moreOpenIsOpen = false
  }

  /// A guest's report as what it means, against what was handed (a suggestion's only while it is among
  /// `handed.suggestionIDs`).
  func meaning(of guestID: String, _ actionID: String, in handed: Handed) -> Meaning {
    if handed.suggestionIDs.contains(where: { $0.utf8.elementsEqual(guestID.utf8) }) {
      return actionID == "apply" ? .apply(itemId: guestID) : .skip(itemId: guestID)
    } else if guestID.utf8.elementsEqual(Self.moreOpenID.utf8) {
      return actionID == "toggle" ? .toggleFold : .nothing
    } else if guestID.utf8.starts(with: Self.moreOpenRowPrefix.utf8), actionID == "add" {
      return .add(taskId: String(guestID.dropFirst(Self.moreOpenRowPrefix.count)))
    }
    return .nothing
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
      spokenKind: "", actions: [], tap: GuestRow.Tap(id: "toggle", disclosure: moreOpenIsOpen ? .open : .folded))
    guard moreOpenIsOpen else { return [fold] }
    return [fold]
      + tasks.map { task in
        GuestRow(
          id: Self.moreOpenRowID(task.taskId), place: place, kind: .todo, words: task.title,
          detail: task.since.map(DayWords.shortLabel) ?? "", spokenKind: "",
          actions: [
            GuestRow.Action(
              id: "add", symbol: "plus", label: DraftMoreOpen.addLabel(task.title), spokenName: DraftMoreOpen.addToday)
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
        GuestRow.Action(id: "apply", symbol: "checkmark", label: applyLabel, spokenName: "Apply"),
        GuestRow.Action(id: "skip", symbol: "xmark", label: skipLabel, spokenName: "Skip"),
      ])
  }
}
