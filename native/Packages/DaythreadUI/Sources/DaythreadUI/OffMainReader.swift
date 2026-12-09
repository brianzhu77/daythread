#if canImport(UIKit)
  import DaythreadCore
  import DaythreadSync

  /// The state a workspace drawn is of, by two cheap values: `SyncState.published` (every state) and the model's
  /// replayed records (every prediction). Equal values mean the same `model.workspace`, so the main actor compares
  /// these, never a workspace.
  struct ReadAt: Equatable, Sendable {
    let published: Int
    let replayed: [Int]
  }

  /// A screen's lists of the workspace drawn (`model.workspace`, stored drafts drawn over it), worked out off the main
  /// actor while the screen is on screen (§16.9): lifted from the Tasks screen, so every screen that reads one keeps
  /// the same reviewed rules. One reading at a time, a newer ask waiting for it; nothing applied over a newer ask, nor
  /// under an account the state no longer shows; the main actor compares no workspace.
  ///
  /// The screen calls `admitsUpdate()` first in its `updateProperties` and `ask(_:)` last, `appeared()` and
  /// `disappeared()` from its appearance, and `accountChanged()` from its own reset. A reading read is reported once
  /// through `applied`, with the state it is of; one found equal to the shown lists' source is not applied, and
  /// `moved` reports the state the shown lists are now of (§17.5: a sheet waiting for a reading at or past a published
  /// number would otherwise wait for ever). A reading dropped (overtaken, of an owner no longer shown, or started
  /// before a reset) reports through neither.
  ///
  /// What the screen owes it:
  /// - It calls `accountChanged()` whenever the owner it shows changes, in its window or not (the tab bar resets a
  ///   screen off its window). `ReadFrom` holds no owner, so without it an equal workspace under another account would
  ///   come back unchanged, and `appliedOwner` would stay the last one's. A reading started before it is never
  ///   applied and its index never kept, whatever owner the state shows when it returns (off the window no ask follows
  ///   a reset to overtake it); the last ask being forgotten, the screen's next update in its window asks again.
  /// - `appeared()` asks for no update: the screen calls `setNeedsUpdateProperties()` itself on appearing, as Tasks
  ///   does in `viewIsAppearing`, so what changed while it was away is asked for once.
  /// - `Asked` is compared on the main actor with every published state: it must be cheap to compare and hold no
  ///   workspace.
  /// - Inside `applied`, `shown` and `appliedOwner` are still the previous reading's; they are recorded after it
  ///   returns. Inside `moved`, `shown` is already of the state it hands.
  /// - The window gates starting a reading, not applying one: a reading out when the screen disappears is still
  ///   applied when it returns, unless an account change came meanwhile.
  @MainActor
  final class OffMainReader<Asked: Equatable & Sendable, Lists: Sendable> {
    /// One type for every reader's (outside the generic class), so `RowSheets` takes the readings of any.
    typealias ReadAt = DaythreadUI.ReadAt

    /// What a reading reads. Compared only off the main actor (`work`): equal to what the lists shown were read from,
    /// the reading is not made and nothing is applied.
    struct ReadFrom: Equatable, Sendable {
      let workspace: Workspace
      let asked: Asked
      let today: LocalDate
    }

    /// What the lists shown were read from, the state that was (moved on by a reading found unchanged), and their
    /// index (a screen may reuse it at that state).
    struct Shown {
      let from: ReadFrom
      let readAt: ReadAt
      let index: TodoIndex
    }

    /// How a reading is made: the index (reusing `previous`) and the lists, off the main actor.
    typealias Read = @Sendable (ReadFrom, _ previous: TodoIndex?) async -> (TodoIndex, Lists)

    /// What the main actor compares to decide whether to ask for a reading: cheap values only. It holds no workspace,
    /// so no state compares one on the main actor (a year's workspace with a draft took about 126 ms, 1e.1's Task 8).
    /// The published number changes with every state and the replayed records with every prediction, so whatever can
    /// change the workspace drawn changes the key; asking too often costs a reading off the main actor, never a frame.
    private struct AskKey: Equatable {
      let readAt: ReadAt
      let today: LocalDate
      let asked: Asked
      let owner: String?
    }

    private enum Reading: Sendable {
      case unchanged
      case read(TodoIndex, Lists)
    }

    /// The step off the main actor around `read`: nothing when the lists shown were read from the same.
    @concurrent private nonisolated static func work(
      _ from: ReadFrom, previous: TodoIndex?, shown: ReadFrom?, read: Read
    ) async -> Reading {
      if from == shown { return .unchanged }
      let (index, lists) = await read(from, previous)
      return .read(index, lists)
    }

    let model: AppModel
    private let read: Read
    private let applied: @MainActor (_ lists: Lists, _ owner: String?, _ readAt: ReadAt) -> Void
    private let needsUpdate: @MainActor () -> Void
    private let moved: @MainActor (_ readAt: ReadAt) -> Void
    /// An index of the screen's own to start from, asked when the reader holds none: the workspace it is of, and the
    /// account it was built under (`init`).
    private let lend: (@MainActor () -> (workspace: Workspace, index: TodoIndex, owner: String?)?)?

    /// From `appeared()` until `disappeared()`: only then does a reading start.
    private(set) var inWindow = false
    private(set) var readingsStarted = 0
    private(set) var readingsApplied = 0
    /// Times `admitsUpdate()` answered no, the screen being off its window (tests).
    private(set) var updatesOffWindow = 0
    private var lastAsked: AskKey?
    /// One reading at a time: while one is out, a newer ask waits here, and starts when it returns.
    private var readingOut = false
    private var askWaiting = false
    /// The last index built and the account it was built under: the next reading of that account reuses it (its
    /// parsed drafts).
    private var lastIndex: (index: TodoIndex, owner: String?)?
    /// What the lists shown were read from; nil after an account change.
    private(set) var shown: Shown?
    /// The account whose lists were last applied (and `shown` is of); nil before the first and after an account change.
    private(set) var appliedOwner: String?
    /// Counts `accountChanged()` and `forget()`: a reading started under an earlier count is dropped whole when it
    /// returns.
    private var resets = 0

    /// `lend`: asked at the start of a reading only while the reader holds no index of its own (its first, and the
    /// first after `forget()` or `accountChanged()`); the index it hands is the reading's `previous` when it was built
    /// under the account the reading is of (code units), and is otherwise not taken. A screen lends the newest index it
    /// built itself, so a first reading parses no draft that screen already parsed (D62).
    init(
      model: AppModel, read: @escaping Read,
      applied: @escaping @MainActor (_ lists: Lists, _ owner: String?, _ readAt: ReadAt) -> Void,
      needsUpdate: @escaping @MainActor () -> Void,
      moved: @escaping @MainActor (_ readAt: ReadAt) -> Void = { _ in },
      lend: (@MainActor () -> (workspace: Workspace, index: TodoIndex, owner: String?)?)? = nil
    ) {
      self.model = model
      self.read = read
      self.applied = applied
      self.needsUpdate = needsUpdate
      self.moved = moved
      self.lend = lend
    }

    /// Whether it keeps an index: the last built, or the shown lists' (tests; a closed sheet's reader holds none).
    var holdsAnIndex: Bool { lastIndex != nil || shown != nil }

    /// The state `model.workspace` is of now.
    var readAtNow: ReadAt { ReadAt(published: model.state.published, replayed: model.replayedRecords) }

    func appeared() { inWindow = true }

    func disappeared() { inWindow = false }

    /// Off its window the screen reads nothing (so nothing it reads asks for an update again); its appearance asks.
    func admitsUpdate() -> Bool {
      guard inWindow else {
        updatesOffWindow += 1
        return false
      }
      return true
    }

    /// Asks for a reading of what is drawn now, unless the state, today, `asked` and the account are those last asked.
    func ask(_ asked: Asked) {
      let state = model.state
      let key = AskKey(
        readAt: readAtNow, today: model.today, asked: asked, owner: state.workspace == nil ? nil : state.owner)
      guard key != lastAsked else { return }
      lastAsked = key
      start()
    }

    /// The reader's part of an account change: nothing of the last account's is lent, shown or taken as asked.
    func accountChanged() {
      forget()
    }

    /// Drops the index and the lists shown, and resets the asks: what it read is let go (a closed day sheet's reader
    /// holds no year's index), and the next ask is read whatever it asks. A reading out now is dropped whole when it
    /// returns, so it keeps no index either.
    func forget() {
      resets += 1
      lastIndex = nil
      shown = nil
      lastAsked = nil
      // A waiting ask is of the screen's choice before the reset: the reading out, dropped, asks an update instead.
      askWaiting = false
      appliedOwner = nil
    }

    /// Starts a reading of what is drawn now, or, while one is out, leaves the ask waiting for it.
    private func start() {
      guard !readingOut else {
        askWaiting = true
        return
      }
      guard inWindow, let key = lastAsked, let workspace = model.workspace else {
        // Asked again when the screen is back (or a copy is).
        lastAsked = nil
        return
      }
      readingOut = true
      readingsStarted += 1
      let from = ReadFrom(workspace: workspace, asked: key.asked, today: key.today)
      // Read in the same turn as the workspace: the state it is of.
      let readAt = readAtNow
      let previous = lastIndex.flatMap { $0.owner == key.owner ? $0.index : nil } ?? lent(to: key.owner)
      let shownFrom = shown?.from
      let read = read
      let resets = resets
      Task { [weak self] in
        let reading = await Self.work(from, previous: previous, shown: shownFrom, read: read)
        self?.returned(reading, of: from, at: readAt, owner: key.owner, resets: resets)
      }
    }

    /// The lent index, when the reader holds none of its own and it was built under `owner`.
    private func lent(to owner: String?) -> TodoIndex? {
      guard lastIndex == nil, let lent = lend?() else { return nil }
      let sameOwner =
        switch (lent.owner, owner) {
        case (nil, nil): true
        case (let lender?, let reader?): lender.hasSameCodeUnits(as: reader)
        default: false
        }
      return sameOwner ? lent.index : nil
    }

    /// A reading back: started before an account change, it is dropped whole (nothing applied, its index not kept);
    /// overtaken by a newer ask, that one starts (with the index just built) and this is not applied; made under an
    /// account the state no longer shows, what was asked is forgotten and asked again; else applied.
    private func returned(_ reading: Reading, of from: ReadFrom, at readAt: ReadAt, owner: String?, resets: Int) {
      readingOut = false
      guard resets == self.resets else {
        // Even under the owner shown again (one, another, one): it is of the screen's choice before its reset.
        if askWaiting {
          askWaiting = false
          start()
        } else {
          lastAsked = nil
          needsUpdate()
        }
        return
      }
      if case .read(let index, _) = reading { lastIndex = (index, owner) }
      if askWaiting {
        askWaiting = false
        start()
        return
      }
      guard owner == (model.state.workspace == nil ? nil : model.state.owner) else {
        // A safety net: the ask's key holds the published number, so a state since asks again by itself; should a
        // state ever not, the account may be back before an update would ask: ask now for what is drawn.
        lastAsked = nil
        needsUpdate()
        return
      }
      guard case .read(let index, let lists) = reading else {
        // Equal to the shown lists' source: the new copy is kept, so the old workspace is not held beside it, with the
        // state it is of, so a screen reuses the index at that state.
        // `shown` is never nil here: only a reset clears it, and a reset bumps `resets`, so a reading started before
        // it was dropped above; one started after it found no `shown` to equal and was read.
        if let index = shown?.index {
          shown = Shown(from: from, readAt: readAt, index: index)
          moved(readAt)
        }
        return
      }
      // The screen's own work first, then the record, in the order the Tasks screen kept them before the lift.
      applied(lists, owner, readAt)
      shown = Shown(from: from, readAt: readAt, index: index)
      appliedOwner = owner
      readingsApplied += 1
    }
  }
#endif
