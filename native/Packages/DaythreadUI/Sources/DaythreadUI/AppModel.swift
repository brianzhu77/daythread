import DaythreadCore
import DaythreadSync
import Foundation
import Observation
import os

/// Why a sign-in did not go through, in the cases the screen tells apart.
public enum SignInFailure: Equatable, Sendable {
  case wrong, unconfirmed, notInvited
  /// Too many tries; the seconds to wait.
  case wait(seconds: Int)
  case offline, unavailable

  init(_ error: any Error) {
    switch error as? TransportError {
    case .refused(status: 401, reason: "wrong"?)?: self = .wrong
    case .refused(status: 401, reason: "unconfirmed"?)?: self = .unconfirmed
    case .refused(status: 403, reason: "not-invited"?)?: self = .notInvited
    case .wait(let seconds)?: self = .wait(seconds: seconds)
    case .offline?: self = .offline
    default: self = .unavailable
    }
  }
}

/// What the screens draw from: the engine's latest state, followed for as long as the model lives, with the ticks this
/// model has made and the engine has not yet drawn replayed over it.
///
/// The record of a tick: the engine's answer cannot come in the frame of the tap, since it is an actor that writes to
/// disk first. So `tick` records the action and draws it at once, and the record goes only when the engine draws it
/// too: once `enqueue` has returned its ticket and a state with `enqueued` at or past that ticket has arrived, in
/// either order. A record whose entry the engine could not store goes at once. Every record goes when the account
/// changes, so nothing of one account is drawn under another.
@MainActor
@Observable
public final class AppModel {
  /// The engine's latest state; until its first arrives (it sends one as soon as it is asked), the state of an engine
  /// that has not started.
  public private(set) var state = SyncState()
  /// The account whose copy is drawn: `state.workspace == nil ? nil : state.owner`, the screens' own rule. Observed;
  /// set in `receive(_:)` only when it differs, so an update that reads it runs again only on an account change. (Not
  /// the private `shownOwner`, which keeps the last owner through a state with no owner.)
  public private(set) var drawnOwner: String?
  /// Pages whose document does not write back byte for byte (Debug builds only); nil when every page does.
  private(set) var roundTrip: RoundTrip?
  /// False when the device's store could not be opened and changes live in memory for this launch only.
  public let keepsChanges: Bool

  struct RoundTrip: Equatable {
    let failing: Int
    let total: Int
  }

  /// An action handed to the engine and not yet drawn by it; `ticket` once `enqueue` has returned it.
  private struct Record {
    let id: Int
    let action: JSONValue
    var ticket: Int?
  }

  /// In the order made, which is the order the engine is handed them.
  private var records: [Record] = []
  @ObservationIgnored private var nextRecord = 0
  /// When each to-do was last ticked, for the double-tap guard.
  @ObservationIgnored private var lastTicks: [String: Date] = [:]
  @ObservationIgnored let engine: SyncEngine
  @ObservationIgnored let now: () -> Date
  @ObservationIgnored private var following: Task<Void, Never>?
  @ObservationIgnored private var auditedRevision: Int?
  /// The owner of the last state that named one, with or without a copy: kept through a state with no owner.
  @ObservationIgnored private var shownOwner: String?

  /// Counts the times a page stopped having calls waiting: its last call answered, or its calls dropped. Observed, so
  /// a screen that held back an outside change while it was ahead (`isWriting`) looks again once it is not.
  private(set) var answeredWrites = 0
  /// The calls for pages' words not yet handed to the engine, in the order made; `callInFlight` is the one it is
  /// answering. A single task hands them over one at a time (`sendCalls`), so they reach the engine in that order.
  @ObservationIgnored private var queuedCalls: [QueuedCall] = []
  @ObservationIgnored private var callInFlight: WritingCall?
  @ObservationIgnored private var sendingCalls: Task<Void, Never>?
  /// Pages whose last document the engine did not store: the screen holds words the engine does not have.
  @ObservationIgnored private var unstored: Set<String> = []
  /// Pages whose last call the engine answered before the state it published with it arrived, with that state's
  /// `draftsWritten`: until it arrives, the state here is older than the screen.
  @ObservationIgnored private var drawnAfter: [String: Int] = [:]
  /// The pages a day screen edits, by how many screens edit each: their drafts are merged by the screen.
  @ObservationIgnored private var openPages: [String: Int] = [:]
  /// For each draft of a page that is not open and was behind, the revision whose copy it was merged with, so each
  /// behind state is merged once.
  @ObservationIgnored private var mergedAt: [String: Int] = [:]

  /// The ticks whose hand-over to the engine (`enqueue`) has not returned yet, by record: a row action waits for
  /// them, so a tick made before it is in the outbox before the command is queued.
  @ObservationIgnored private var tickHandovers: [Int: Task<Void, Never>] = [:]
  /// Callers waiting for a state that `isDue`, made under `owner` (`stateWhere`).
  @ObservationIgnored private var stateWaits: [StateWait] = []
  /// The engine's states have stopped (its stream finished): no wait can be answered by one any more.
  @ObservationIgnored private var statesEnded = false

  private struct StateWait {
    let isDue: (SyncState) -> Bool
    let owner: String
    /// Handed the state that satisfied it when that state is `owner`'s, else nil.
    let arrived: CheckedContinuation<SyncState?, Never>
  }

  /// Something of his words is on its way to the engine or ahead of the state here: a writing call waits or is being
  /// answered, the engine did not store the last one, or the state that holds it has not arrived. Observed (unlike
  /// the queue it is read from) so that an Undo offered can be withdrawn the moment he types; set only when it
  /// changes, so a keystroke behind another notifies nobody.
  private(set) var wordsOnTheirWay = false

  // MARK: The day's draft (`AppModel+DayDraft.swift`)

  /// This run's ask for each day page's draft, by page id; none is stored on the device.
  var draftAsks: [String: DraftAsk] = [:]
  /// The number of each page's latest ask: only it writes the page's ask, so a late answer leaves a newer one alone.
  @ObservationIgnored var latestDraftAsks: [String: Int] = [:]
  @ObservationIgnored var draftAsksMade = 0
  /// The asks whose answer is in hand and whose outcome is not written yet, by number (`draftAsk(of:)`).
  var answeredDraftAsks: Set<Int> = []
  /// Counts the times the asks were forgotten (`forgetDraftAsks`): an answer of an earlier run sends nothing.
  @ObservationIgnored var draftAskRun = 0
  /// The answers whose `set-draft` waits for the Undo slot to be let go.
  @ObservationIgnored var undoSlotWaits: [CheckedContinuation<Void, Never>] = []
  /// The drafts the last skip's ticket's index parsed rather than reused (tests read it).
  @ObservationIgnored var skipTicketDraftsParsed: Int?
  /// False in hosted tests that do not script an ask: the model then never asks by itself.
  @ObservationIgnored let asksForDayDrafts: Bool
  /// How an ask waits out `DraftAsk.lostAfter`.
  @ObservationIgnored let draftSleep: @Sendable (Duration) async throws -> Void

  /// True while any screen holds the server's Undo slot (`holdUndoSlot`): an action of its is out, or its notice
  /// offers an `Undo` that the slot holds. While true, an answer's `set-draft` waits (§13.3); it goes as soon as this
  /// is false.
  public private(set) var holdsUndoSlot = false
  /// The screens holding the slot, each by its own identity: one letting go never lets go of another's hold.
  @ObservationIgnored private var undoSlotHolders: Set<ObjectIdentifier> = []

  /// `holder` holds the server's Undo slot, or lets go of its own hold. A screen lets go before it is gone (its
  /// deinit), so an identity in the set is never one a new object has taken.
  public func holdUndoSlot(_ holds: Bool, for holder: AnyObject) {
    if holds {
      undoSlotHolders.insert(ObjectIdentifier(holder))
    } else {
      undoSlotHolders.remove(ObjectIdentifier(holder))
    }
    let held = !undoSlotHolders.isEmpty
    guard held != holdsUndoSlot else { return }
    holdsUndoSlot = held
    guard !held, !undoSlotWaits.isEmpty else { return }
    let waiting = undoSlotWaits
    undoSlotWaits = []
    for wait in waiting { wait.resume() }
  }

  /// True while some holder has an action (or an `Undo`) out: one at a time for the whole app (§15.6, D8), whichever
  /// screen began it. Observed.
  public private(set) var actionIsOut = false
  /// The holder of the action out, by its identity. A holder ends its action before it is gone (its deinit), so the
  /// identity is never one a new object has taken.
  @ObservationIgnored private var actionHolder: ObjectIdentifier?
  /// How many actions were begun (tests: one per send of a sheet).
  @ObservationIgnored private(set) var actionsBegun = 0

  /// True, and the action held for `holder`, when no action is out; false otherwise, the same holder's included: no
  /// site begins twice.
  public func beginAction(for holder: AnyObject) -> Bool {
    guard actionHolder == nil else { return false }
    actionHolder = ObjectIdentifier(holder)
    actionIsOut = true
    actionsBegun += 1
    return true
  }

  /// Ends `holder`'s action; nothing when another holds it, or none is out.
  public func endAction(for holder: AnyObject) {
    guard actionHolder == ObjectIdentifier(holder) else { return }
    actionHolder = nil
    actionIsOut = false
  }

  /// The web drops a second tap on the same to-do this soon after the first.
  private static let doubleTap: TimeInterval = 0.5

  public convenience init(engine: SyncEngine, keepsChanges: Bool = true, now: @escaping () -> Date = Date.init) {
    self.init(engine: engine, keepsChanges: keepsChanges, now: now, states: nil)
  }

  /// `states`: what the model follows in place of the engine's own states, for tests that hand them over late.
  /// `asksForDayDrafts`: whether it asks for today's draft by itself; `draftSleep`: how an ask waits to be lost.
  init(
    engine: SyncEngine, keepsChanges: Bool, now: @escaping () -> Date, states: AsyncStream<SyncState>?,
    asksForDayDrafts: Bool = true, draftSleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep
  ) {
    self.engine = engine
    self.keepsChanges = keepsChanges
    self.now = now
    givenStates = states
    self.asksForDayDrafts = asksForDayDrafts
    self.draftSleep = draftSleep
    today = LocalDate.today(in: TimeZone.current.identifier, at: now())
  }

  @ObservationIgnored private let givenStates: AsyncStream<SyncState>?

  isolated deinit {
    following?.cancel()
    endStateWaits()
    // A send waiting for the slot keeps the model alive (its task holds it), so this is reached only with none
    // waiting; kept so that no wait could ever be dropped unanswered.
    for wait in undoSlotWaits { wait.resume() }
  }

  /// What screens draw: the engine's workspace with this model's not-yet-accepted actions replayed over it. Replaying
  /// one the engine already draws changes nothing a screen shows: it sets the same status again.
  public var workspace: Workspace? {
    records.reduce(state.workspace) { $0?.predicting($1.action) }
  }

  /// The actions `workspace` replays over the state's, by record: with `state.published`, a cheap value that changes
  /// whenever `workspace` can, so a screen decides whether to read again without comparing workspaces.
  var replayedRecords: [Int] { records.map(\.id) }

  /// The account's day: today in the workspace's zone, or the device's before there is a workspace. It moves only in
  /// `checkToday`, which runs whenever a state arrives, so a tick and the screen it is made on read the same day.
  public private(set) var today: LocalDate

  /// When `today` next changes, unless the zone does, and how long until then; both by the model's clock, which a
  /// timer must count from rather than the device's.
  public var nextDayChange: (at: Date, in: TimeInterval) {
    let now = now()
    let change = DayClock.nextChange(after: now, timezone: zone)
    return (change, change.timeIntervalSince(now))
  }

  /// Moves `today` to the account's day of this moment. The screen calls it at `nextDayChange` and whenever the day
  /// may have changed while nothing was looking (the app becoming active, the system's clock or zone changing).
  public func checkToday() {
    let day = LocalDate.today(in: zone, at: now())
    if day != today { today = day }
  }

  private var zone: String {
    state.workspace?.timezone ?? TimeZone.current.identifier
  }

  /// Follows the engine's states, then shows the device's copy and asks the server. Calling it again does nothing.
  public func start() {
    guard following == nil else { return }
    let states = givenStates ?? engine.states
    following = Task { [weak self] in
      for await state in states {
        guard let self else { return }
        self.receive(state)
      }
      // No state will come to answer what waits for one.
      self?.endStateWaits()
    }
    let engine = engine
    Task { await engine.start() }
  }

  /// Nil once signed in.
  public func signIn(email: String, password: String) async -> SignInFailure? {
    do {
      try await engine.signIn(email: email, password: password, timezone: TimeZone.current.identifier)
      // Forgotten once per account change. The engine publishes the signed-in state before this returns, and it can
      // reach `receive` first, which then forgot whatever the change needed; the screen may since have asked for
      // today's draft or he may have ticked, and forgetting again would ask a second time and drop the tick.
      if !receivedSignedIn { forgetTicks() }
      return nil
    } catch {
      return SignInFailure(error)
    }
  }

  public enum SignOutAnswer: Equatable, Sendable {
    case signedOut
    /// Nobody was signed out: this many changes are not sent yet, and he is asked before they are erased.
    case unsent(Int)
  }

  /// Without `discardingUnsent`, tries once to send what is waiting, and signs out only when nothing is left unsent.
  public func signOut(discardingUnsent: Bool) async -> SignOutAnswer {
    // The words he typed a moment ago are counted too: everything handed over first reaches the engine.
    _ = await Self.answer(enqueue(.flush, owner: nil))
    let unsent = await engine.signOut(discardingUnsent: discardingUnsent)
    guard unsent == 0 else { return .unsent(unsent) }
    // `receive` forgets when the signed-out state reaches it; only one that has not arrived yet is forgotten for here.
    if state.phase != .signedOut { forgetTicks() }
    return .signedOut
  }

  public func refresh() async {
    await engine.refresh()
  }

  // MARK: Changes

  private static let tickLog = Logger(subsystem: "app.daythread.Daythread", category: "tick")

  /// Works out the status from what is drawn, records the action, and hands it to the engine.
  /// Returns false when nothing was done: the to-do cannot be ticked, or the same to-do was tapped under 500 ms ago.
  @discardableResult
  public func tick(taskId: String) -> Bool {
    guard let drawn = workspace, let task = drawn.task(taskId) else { return false }
    let status: TodoTask.Status
    switch task.status {
    case .open: status = .done
    case .done: status = .open
    case .cancelled, .other: return false
    }
    let time = now()
    if let last = lastTicks[taskId], time.timeIntervalSince(last) < Self.doubleTap { return false }
    lastTicks[taskId] = time

    let action = Command.taskStatus(taskId: taskId, status: status, today: today)
    let label = ChangeLabel.text(for: action, in: drawn)
    let id = nextRecord
    nextRecord += 1
    records.append(Record(id: id, action: action))
    let engine = engine
    tickHandovers[id] = Task { [weak self] in
      defer { self?.tickHandovers[id] = nil }
      // An account change between the tap and this turn dropped the record; its action is not that account's.
      guard self?.records.contains(where: { $0.id == id }) == true else { return }
      let ticket: Int?
      do {
        ticket = try await engine.enqueue(action: action, label: label)
      } catch {
        // Nothing shown yet, or signing out: the tap simply does not count. Anything else is the store refusing a
        // change he made, and this line is the only trace of it. The error's type only: never his words or ids.
        if error as? SyncError != .notReady {
          Self.tickLog.error("A tick was not stored: \(String(describing: type(of: error)), privacy: .public)")
        }
        ticket = nil
      }
      self?.accepted(id, ticket: ticket)
    }
    return true
  }

  public func keep(_ id: Int) async {
    await engine.keep(id)
  }

  public func discard(_ id: Int) async {
    await engine.discard(id)
  }

  /// Sends `action` and waits for the server; nothing is stored, so nothing is sent later. `owner` is the account the
  /// screen showed when he tapped; nil sends nothing (`.signedOut`).
  public func perform(_ action: JSONValue, owner: String?) async -> Performed {
    guard let owner else { return .signedOut }
    return await engine.perform(action: action, expectedOwner: owner)
  }

  /// `enqueue` returned; a nil ticket means nothing was stored, and the circle goes back to what the copy has.
  private func accepted(_ id: Int, ticket: Int?) {
    guard let index = records.firstIndex(where: { $0.id == id }) else { return }
    guard let ticket else {
      records.remove(at: index)
      return
    }
    records[index].ticket = ticket
    dropDrawnRecords()
  }

  /// Drops the records the engine's latest state draws.
  private func dropDrawnRecords() {
    let enqueued = state.enqueued
    if records.contains(where: { $0.ticket.map { $0 <= enqueued } ?? false }) {
      records.removeAll { $0.ticket.map { $0 <= enqueued } ?? false }
    }
  }

  /// A signed-in state has reached `receive`: an account's copy is drawn, and `receive` already forgot what the
  /// account change before it needed forgetting (on the signed-out state, or on the owner changing).
  private var receivedSignedIn: Bool { state.phase == .ready && state.owner != nil }

  /// The account changed or nobody is signed in: nothing of one account is drawn, sent or merged under another.
  private func forgetTicks() {
    if !records.isEmpty { records = [] }
    lastTicks = [:]
    dropQueuedCalls()
    if !unstored.isEmpty || !drawnAfter.isEmpty {
      unstored = []
      drawnAfter = [:]
      answeredWrites += 1
    }
    mergedAt = [:]
    forgetDraftAsks()
    noteWordsOnTheirWay()
  }

  private func receive(_ state: SyncState) {
    // The engine may move to another account's copy on its own (an owner mismatch, then a load): what was made for
    // the pages of the one before is not made on this one's, whose day pages have the same ids.
    let ownerChanged = state.owner.map { owner in shownOwner.map { $0 != owner } ?? false } ?? false
    if let owner = state.owner { shownOwner = owner }
    self.state = state
    let drawn = state.workspace == nil ? nil : state.owner
    if drawn != drawnOwner { drawnOwner = drawn }
    checkToday()
    if state.phase == .signedOut || ownerChanged {
      forgetTicks()
    }
    let waitedFor = drawnAfter.count
    drawnAfter = drawnAfter.filter { $0.value > state.draftsWritten }
    if drawnAfter.count != waitedFor { answeredWrites += 1 }
    noteWordsOnTheirWay()
    if state.phase != .signedOut {
      dropDrawnRecords()
      mergeDraftsNotOpen()
    }
    // A wait is for a number, never for the order in which this state and the answer that named it arrive.
    if stateWaits.contains(where: { $0.isDue(state) }) {
      let due = stateWaits.filter { $0.isDue(state) }
      stateWaits.removeAll { $0.isDue(state) }
      for wait in due { wait.arrived.resume(returning: state.owner == wait.owner ? state : nil) }
    }
    #if DEBUG
      if let workspace = state.workspace { audit(workspace) }
    #endif
  }

  // MARK: Audit

  private static let auditLog = Logger(subsystem: "app.daythread.Daythread", category: "audit")

  /// Checks each new revision once, off the main actor; a result that a newer revision overtook is dropped.
  private func audit(_ workspace: Workspace) {
    guard workspace.revision != auditedRevision else { return }
    auditedRevision = workspace.revision
    Task { [weak self] in
      let failing = await Self.pagesThatDoNotRoundTrip(workspace)
      let total = workspace.pages.count
      Self.auditLog.log(
        "Round trip at revision \(workspace.revision): \(failing.count) of \(total) pages fail \(failing.joined(separator: ", "), privacy: .public)"
      )
      guard let self, self.auditedRevision == workspace.revision else { return }
      self.roundTrip = failing.isEmpty ? nil : RoundTrip(failing: failing.count, total: total)
    }
  }

  @concurrent
  private nonisolated static func pagesThatDoNotRoundTrip(_ workspace: Workspace) async -> [String] {
    Audit.pagesThatDoNotRoundTrip(workspace)
  }
}

// MARK: - Writing

/// A call about a page's words, handed to the engine in the order the screen made it.
private enum WritingCall {
  case keep(pageId: String, document: String, singleDeleteIds: [String], startedFrom: String)
  case rebase(pageId: String, baseDocument: String, document: String, singleDeleteIds: [String])
  case discard(pageId: String)
  /// Nothing for the engine: answered once every call made before it has been.
  case flush

  var pageId: String? {
    switch self {
    case .keep(let pageId, _, _, _), .rebase(let pageId, _, _, _), .discard(let pageId): pageId
    case .flush: nil
    }
  }

  func isFor(_ pageId: String) -> Bool {
    self.pageId?.utf8.elementsEqual(pageId.utf8) ?? false
  }
}

private struct QueuedCall {
  var call: WritingCall
  /// The account whose state the call was made under, which the engine makes it under or not at all; nil for a
  /// flush, which is nobody's.
  var owner: String?
  /// Each is told whether the engine did what was asked, then finished; finished with no answer when the call is
  /// dropped.
  var answers: [AsyncStream<Bool>.Continuation]
}

/// The open page's words live with the screen (`native-phase-1.md` §10.5); the model hands them to the engine. Every
/// call about a page's words (keep, rebase, discard, and the point a save now waits for) goes through one queue that a single task empties one
/// call at a time, so the engine receives them in the order made: one task per call could reach the actor in another
/// order, and a rebase landing after a later keystroke's keep would overwrite that keystroke in the store.
extension AppModel {
  private static let writingLog = Logger(subsystem: "app.daythread.Daythread", category: "writing")

  /// Hands the engine the open page's document after a change. Never awaited by the caller. While it waits behind
  /// the page's earlier calls, a newer document for the same page takes its place: only the newest words need to
  /// reach the engine. `startedFrom` is the page his words were typed onto, which the engine takes as the base of a
  /// draft it does not have yet; of several documents that went as one, the first one's. `owner` is the account whose
  /// page the screen's words were typed on, which may no longer be the one the state shows: the engine refuses the
  /// call on another account's copy.
  public func wrote(pageId: String, document: String, singleDeleteIds: [String], startedFrom: String, owner: String) {
    if let last = queuedCalls.indices.last, case .keep(let waiting, _, _, let firstStart) = queuedCalls[last].call,
      waiting.utf8.elementsEqual(pageId.utf8), queuedCalls[last].owner == owner
    {
      queuedCalls[last].call = .keep(
        pageId: pageId, document: document, singleDeleteIds: singleDeleteIds, startedFrom: firstStart)
      return
    }
    queuedCalls.append(
      QueuedCall(
        call: .keep(pageId: pageId, document: document, singleDeleteIds: singleDeleteIds, startedFrom: startedFrom),
        owner: owner, answers: []))
    sendCalls()
    noteWordsOnTheirWay()
  }

  /// Sends what is waiting now (leaving the day, leaving the foreground), once every change handed over before it is
  /// stored. The task ends when the engine's pass has. The pass is not a call in the queue: it waits for the network,
  /// and what he types meanwhile is stored at once, not after it.
  @discardableResult
  public func saveNow() -> Task<Void, Never> {
    let stored = enqueue(.flush, owner: nil)
    let engine = engine
    return Task {
      _ = await Self.answer(stored)
      await engine.saveNow()
    }
  }

  /// Under the account the state shows now; with none shown, nothing is done.
  public func discardDraft(pageId: String) async {
    guard let owner = state.owner else { return }
    _ = await Self.answer(enqueue(.discard(pageId: pageId), owner: owner))
  }

  /// The stored draft's words as plain text, one line per row, for "Copy draft"; nil when the page has none. Read
  /// once every change handed over before has been stored.
  public func draftText(of pageId: String) async -> String? {
    _ = await Self.answer(enqueue(.flush, owner: nil))
    guard let draft = await engine.draft(of: pageId) else { return nil }
    let page = state.workspace?.page(pageId)
    // As the engine draws a draft: only a day page reads its date into a `@date` chip.
    return DraftMerging.plainText(of: draft.document, pageDate: page?.type == "daily" ? page?.date : nil)
  }

  /// The pair the open page's draft is merged with, read in one turn of the engine (`SyncEngine.merging`).
  func merging(_ pageId: String) async -> (baseDocument: String, theirs: String)? {
    await engine.merging(pageId)
  }

  /// Hands the engine the merged page as the draft on the server's page (`SyncEngine.rebaseDraft`), behind the calls
  /// made before it, with the rows he removed one at a time that the list still names. `owner` is the account the
  /// state showed when the merge began: the words merged are that account's. The task answers whether the engine
  /// took it.
  func rebase(
    pageId: String, baseDocument: String, document: String, singleDeleteIds: [String], owner: String
  ) -> Task<Bool, Never> {
    let answer = enqueue(
      .rebase(pageId: pageId, baseDocument: baseDocument, document: document, singleDeleteIds: singleDeleteIds),
      owner: owner)
    return Task { await Self.answer(answer) }
  }

  /// Whether the state here may not draw what the screen wrote on the page yet: a call for it waits or is being
  /// answered, the engine did not store the last one, or the engine answered it and the state it published with it
  /// has not arrived. While it may not, the page here can be an older version of what is on screen; once it does, the
  /// published page is the truth, and a page that differs from the screen's was changed from outside. Which reaches
  /// the model first, a call's answer or the state published inside the call, is not promised, so the state is known
  /// by its number (`SyncState.draftsWritten`). `answeredWrites` makes the screen look again once it stops.
  func isWriting(_ pageId: String) -> Bool {
    callInFlight?.isFor(pageId) == true || queuedCalls.contains { $0.call.isFor(pageId) } || unstored.contains(pageId)
      || drawnAfter[pageId] != nil
  }

  /// The engine answered a call for the page: until a state at its number arrives, the state here does not draw it.
  private func waitForTheState(of pageId: String, madeUnder owner: String) async {
    let written = await engine.draftsWritten
    // Under another account the page's memory went with the one before.
    guard shownOwner == owner, written > state.draftsWritten else { return }
    drawnAfter[pageId] = max(drawnAfter[pageId] ?? 0, written)
  }

  /// A day screen edits the page: its draft, when behind, is the screen's to merge.
  func opened(_ pageId: String) {
    openPages[pageId, default: 0] += 1
  }

  func closed(_ pageId: String) {
    guard let count = openPages[pageId] else { return }
    openPages[pageId] = count > 1 ? count - 1 : nil
  }

  private func enqueue(_ call: WritingCall, owner: String?) -> AsyncStream<Bool> {
    let (answer, continuation) = AsyncStream.makeStream(of: Bool.self)
    queuedCalls.append(QueuedCall(call: call, owner: owner, answers: [continuation]))
    sendCalls()
    noteWordsOnTheirWay()
    return answer
  }

  /// False when the call was dropped.
  private static func answer(_ stream: AsyncStream<Bool>) async -> Bool {
    for await answer in stream { return answer }
    return false
  }

  private func sendCalls() {
    guard sendingCalls == nil else { return }
    sendingCalls = Task { [weak self] in
      while let call = self?.nextCall() {
        let answer = await self?.perform(call) ?? false
        self?.answered(call, answer)
      }
    }
  }

  private func nextCall() -> QueuedCall? {
    guard !queuedCalls.isEmpty else {
      sendingCalls = nil
      return nil
    }
    let call = queuedCalls.removeFirst()
    callInFlight = call.call
    noteWordsOnTheirWay()
    return call
  }

  private func answered(_ call: QueuedCall, _ answer: Bool) {
    callInFlight = nil
    noteWordsOnTheirWay()
    if let pageId = call.call.pageId, !isWriting(pageId) { answeredWrites += 1 }
    for continuation in call.answers {
      continuation.yield(answer)
      continuation.finish()
    }
  }

  /// The calls not yet handed over go unanswered: they were made under the account that is gone. The one being
  /// answered names the account it was made under, and the engine refuses it on another account's copy.
  private func dropQueuedCalls() {
    let dropped = queuedCalls
    guard !dropped.isEmpty else { return }
    queuedCalls = []
    for call in dropped { for continuation in call.answers { continuation.finish() } }
    // The pages they were for may have nothing waiting now.
    answeredWrites += 1
  }

  private func perform(_ queued: QueuedCall) async -> Bool {
    let engine = engine
    guard let owner = queued.owner else { return true }
    switch queued.call {
    case .keep(let pageId, let document, let singleDeleteIds, let startedFrom):
      do {
        try await engine.keepDraft(
          pageId: pageId, document: document, singleDeleteIds: singleDeleteIds, startedFrom: startedFrom,
          expectedOwner: owner)
        unstored.remove(pageId)
        await waitForTheState(of: pageId, madeUnder: owner)
        return true
      } catch {
        // The screen keeps his words, and his next change hands them over again; but not words refused because the
        // account changed meanwhile, which the new account's page must not wait for. The error's type only.
        if shownOwner == owner { unstored.insert(pageId) }
        if error as? SyncError != .notReady {
          Self.writingLog.error(
            "A page's words were not stored: \(String(describing: type(of: error)), privacy: .public)")
        }
        return false
      }
    case .rebase(let pageId, let baseDocument, let document, let singleDeleteIds):
      do {
        let taken = try await engine.rebaseDraft(
          pageId: pageId, baseDocument: baseDocument, document: document, singleDeleteIds: singleDeleteIds,
          expectedOwner: owner)
        if taken {
          unstored.remove(pageId)
          await waitForTheState(of: pageId, madeUnder: owner)
        }
        return taken
      } catch {
        if error as? SyncError != .notReady {
          Self.writingLog.error(
            "A merged page was not stored: \(String(describing: type(of: error)), privacy: .public)")
        }
        return false
      }
    case .discard(let pageId):
      await engine.discardDraft(pageId: pageId, expectedOwner: owner)
      if shownOwner == owner { unstored.remove(pageId) }
      await waitForTheState(of: pageId, madeUnder: owner)
      return true
    case .flush:
      return true
    }
  }

  /// A draft of a page no screen edits that is behind the server's page is merged from the stored draft and handed
  /// back as the draft: once per behind state (the copy's revision), never in a loop. Not while calls for the page
  /// wait: what they hold is newer than the stored draft, and the state they publish brings the merge back.
  private func mergeDraftsNotOpen() {
    let behind = state.drafts.filter { $0.state == .behind }.map(\.id)
    mergedAt = mergedAt.filter { behind.contains($0.key) }
    guard let revision = state.workspace?.revision, let owner = state.owner else { return }
    for pageId in behind where openPages[pageId] == nil && mergedAt[pageId] != revision && !isWriting(pageId) {
      mergedAt[pageId] = revision
      let engine = engine
      Task { [weak self] in
        // The pair and the draft are read as the engine shows them now; under another account than `owner` the
        // rebase is refused.
        guard let pair = await engine.merging(pageId), let draft = await engine.draft(of: pageId), let self else {
          return
        }
        guard self.openPages[pageId] == nil, !self.isWriting(pageId) else {
          self.mergedAt[pageId] = nil
          return
        }
        let merged = DraftMerging.merged(draft: draft, mine: draft.document, theirs: pair.theirs)
        // The stored draft's rows, but for any the merged page holds again.
        _ = self.enqueue(
          .rebase(
            pageId: pageId, baseDocument: pair.theirs, document: merged.document,
            singleDeleteIds: DraftMerging.rowsStillRemoved(draft.singleDeleteIds, from: merged.document)),
          owner: owner)
      }
    }
  }
}

// MARK: - Row actions

/// What a row action came to (`native-phase-1.md` §11.4).
public enum RowActed: Sendable, Equatable {
  /// The server did it: the notice's words, and the operation an Undo would undo.
  case done(text: String, operationId: String)
  /// Not sent, failed or refused: nothing changed (`Not done · your text is kept`).
  case notDone
}

/// What a change came to, and the published number of the state holding the answer (§17.5's hold waits for a reading
/// at or past it); nil when not done.
public struct Changed: Sendable, Equatable {
  public let acted: RowActed
  public let published: Int?
}

extension AppModel {
  /// §11.4 steps 2 to 4 for the row's to-do: hands over every writing call queued before it, then performs the
  /// command with the page not to overtake. Returns once a state holding the answer has arrived (counted by
  /// `SyncState.published`, never assumed from order), so the words read the workspace after it. `action` is never
  /// `.pickDate`. `owner` is the account the row was drawn under; another's answers `.notDone`. `pageId` nil: a screen
  /// with no page of its own (Tasks), so there is no page for the answer not to overtake.
  ///
  /// `still` is asked after his words are handed over and before the command goes; false sends nothing and answers
  /// `.notDone`. The screen reads in it what it showed when he tapped (the row and its menu, or the to-do in `Not
  /// today`), against the workspace and the words it draws now: the hand-over suspends, and a state may have arrived
  /// meanwhile.
  public func act(
    _ action: RowAction, taskId: String, pageId: String?, pageDate: LocalDate, owner: String,
    still: @MainActor () -> Bool
  ) async -> RowActed {
    let today = today
    guard let command = Command.forRow(action, taskId: taskId, pageDate: pageDate, today: today),
      await handOverHisWords(owner: owner), still(),
      // The to-do as it is drawn once his words are, before the action: a to-do typed a moment ago is in it now,
      // and a notice words its Due date from it.
      let task = workspace?.task(taskId)
    else { return .notDone }
    guard let answer = await performWaited(command, notOvertaking: pageId, owner: owner) else { return .notDone }
    // Only the off item's words read where the to-do is planned after the answer; no other action pays for it.
    let plannedAfter = action == .notToday ? workspace.flatMap { TodoIndex($0).plannedOn(taskId) } : nil
    let receipt = answer.receipt.flatMap(Receipt.init) ?? Self.noReceipt
    let text = RowNotice.text(
      after: action, task: task, pageDate: pageDate, today: today, receipt: receipt, plannedAfter: plannedAfter)
    return .done(text: text, operationId: answer.operationId)
  }

  /// §12.4: plans a to-do that is not a row of the page shown (`plan-task` with no `from`): the strip's `Bring back`
  /// and `Another day`, and 1d.2's `N more open`. As `act`: his words handed over first, then the command sent and
  /// waited for, `pageId` not overtaken (nil: no page to wait for); returns once a state holding the answer has
  /// arrived. `notice` is the words of a done answer. `.notDone` when the to-do is not in the workspace, for another
  /// owner, when `still` answers false once his words are handed over (as `act`'s), or when it fails, is refused or is
  /// not sent.
  public func plan(
    _ taskId: String, on date: LocalDate, notOvertaking pageId: String?, owner: String, notice: String,
    still: @MainActor () -> Bool
  ) async -> RowActed {
    let today = today
    let command = Command.planTask(taskId: taskId, date: date, from: nil, today: today)
    return await change(
      command, taskId: taskId, notOvertaking: pageId, owner: owner, notice: { _ in notice }, still: still
    ).acted
  }

  /// §17.9, the generic step of an action on a to-do that is not a row of the page shown: his words handed over, then
  /// `still()`, then the to-do read in the drawn workspace (a to-do typed a moment ago is in it by then), then `command`
  /// performed and waited for. `notice` is handed the receipt, nil for an `already-applied` answer, and words the done
  /// answer. `.notDone` with no number when it was not sent, the account is not `owner`'s, or it failed or was refused.
  public func change(
    _ command: JSONValue, taskId: String, notOvertaking pageId: String?, owner: String,
    notice: (JSONValue?) -> String, still: @MainActor () -> Bool
  ) async -> Changed {
    guard await handOverHisWords(owner: owner), still(), workspace?.task(taskId) != nil,
      let answer = await performWaited(command, notOvertaking: pageId, owner: owner)
    else { return Changed(acted: .notDone, published: nil) }
    return Changed(
      acted: .done(text: notice(answer.receipt), operationId: answer.operationId), published: answer.published)
  }

  /// §11.4 steps 3 and 4: performs `command` with `pageId` not overtaken, and returns its answer once a state holding
  /// it has arrived under `owner`; nil when it was not applied, or that state is not `owner`'s.
  private func performWaited(_ command: JSONValue, notOvertaking pageId: String?, owner: String) async
    -> Performed.Answer?
  {
    guard
      case .applied(let answer) = await engine.perform(action: command, expectedOwner: owner, notOvertaking: pageId),
      await stateHolding(answer.published, madeUnder: owner)
    else { return nil }
    return answer
  }

  /// Sends `undo` the same way; `pageId` nil for an action that had no page to wait for. Returns `Undone`, `refused`
  /// when the server refused it because something changed since (`RowNotice.cantUndo` for a row's or the strip's,
  /// `DraftNotice.cantUndo` for a draft's apply), or `Couldn't undo · your text is kept`.
  func undo(_ operationId: String, pageId: String?, owner: String, refused: String) async -> Notice {
    await takeBack(Command.undo(targetOperationId: operationId), pageId: pageId, owner: owner, refused: refused)
  }

  /// An Undo's `command` (the server's `undo`, or a skip's `reopen-draft`), sent and waited for as an action is: his
  /// words handed over first, `pageId` not overtaken. `refused` is said for the server's "Cannot undo after later
  /// changes", which it answers to both.
  func takeBack(_ command: JSONValue, pageId: String?, owner: String, refused: String) async -> Notice {
    let couldNot = Notice(text: RowNotice.couldntUndo, kind: .failed, undoing: nil)
    guard await handOverHisWords(owner: owner) else { return couldNot }
    switch await engine.perform(action: command, expectedOwner: owner, notOvertaking: pageId) {
    case .applied(let answer):
      guard await stateHolding(answer.published, madeUnder: owner) else { return couldNot }
      return Notice(text: RowNotice.undone, kind: .undone, undoing: nil)
    case .refused(let reason) where reason.contains("Cannot undo after later changes"):
      return Notice(text: refused, kind: .failed, undoing: nil)
    default:
      return couldNot
    }
  }

  /// §11.5: nothing of his waits to be sent (the state's `unsent`, the writing calls not yet handed over, the ticks
  /// recorded and not yet in the outbox) and the server's slot is this operation's. Observable.
  public func offersUndo(_ operationId: String) -> Bool {
    guard let slot = state.undoSlot, slot.operationId.utf8.elementsEqual(operationId.utf8) else { return false }
    return !state.unsent && !wordsOnTheirWay && records.isEmpty
  }

  /// A receipt that says nothing: the reply had none (`already-applied`), so the notice is worded without it.
  private static let noReceipt = Receipt(.object(["message": .string("")]))!

  /// §11.4 steps 1 and 2 from the model's side, before a command is queued: the ticks made before it are in the
  /// outbox, every writing call made before it has reached the engine, and a state that draws them has arrived here
  /// (counted by `draftsWritten`), so the workspace read next holds what he typed. False when the account is not
  /// `owner`'s, or no state will come.
  func handOverHisWords(owner: String) async -> Bool {
    for handover in Array(tickHandovers.values) { await handover.value }
    _ = await Self.answer(enqueue(.flush, owner: nil))
    let written = await engine.draftsWritten
    return await stateWhere({ $0.draftsWritten >= written }, madeUnder: owner) != nil
  }

  /// Returns once a state numbered `published` or more has arrived here, whichever came first, it or the answer
  /// that named it; true when that state is still `owner`'s.
  func stateHolding(_ published: Int, madeUnder owner: String) async -> Bool {
    await stateReached(published, madeUnder: owner) != nil
  }

  /// `stateHolding`, handing back the state that held the answer: the first numbered `published` or more to arrive,
  /// not whichever the model holds when the caller resumes (a newer one may have arrived in between). Nil when it is
  /// not `owner`'s, or no state will come.
  func stateReached(_ published: Int, madeUnder owner: String) async -> SyncState? {
    await stateWhere({ $0.published >= published }, madeUnder: owner)
  }

  /// Returns once a state for which `isDue` holds has arrived here (the one here now, if it does): that state, when it
  /// is `owner`'s. Nil at once when the states have stopped.
  private func stateWhere(_ isDue: @escaping (SyncState) -> Bool, madeUnder owner: String) async -> SyncState? {
    if isDue(state) { return state.owner == owner ? state : nil }
    guard !statesEnded else { return nil }
    return await withCheckedContinuation { arrived in
      stateWaits.append(StateWait(isDue: isDue, owner: owner, arrived: arrived))
    }
  }

  /// The states stopped, or the model is going: every wait is answered nil, and so is every later one.
  fileprivate func endStateWaits() {
    statesEnded = true
    let waiting = stateWaits
    stateWaits = []
    for wait in waiting { wait.arrived.resume(returning: nil) }
  }

  /// Sets `wordsOnTheirWay` from the queue, the call in flight, and the pages ahead of the state.
  fileprivate func noteWordsOnTheirWay() {
    let now = !queuedCalls.isEmpty || callInFlight != nil || !unstored.isEmpty || !drawnAfter.isEmpty
    if now != wordsOnTheirWay { wordsOnTheirWay = now }
  }
}
