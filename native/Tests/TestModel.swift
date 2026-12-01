import DaythreadCore
import DaythreadSync
import Foundation
import Synchronization
import Testing
import UIKit

@testable import DaythreadUI

/// A window `width` points wide and a phone's height, in the test host's scene, for a screen that must be laid out
/// and presented as on a device.
@MainActor
func testWindow(width: CGFloat, height: CGFloat = 874) throws -> UIWindow {
  let scene = try #require(
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first, "the test host has a scene")
  let window = UIWindow(windowScene: scene)
  window.frame = CGRect(x: 0, y: 0, width: width, height: height)
  return window
}

/// Noon UTC on Wednesday, Nov 25 2026.
let noon = Date(timeIntervalSince1970: 1_795_608_000)

let one = Session(token: "token-one", owner: "one", expiresAt: noon.addingTimeInterval(86_400 * 30))

/// The time `now` gives; the test moves it.
@MainActor
final class Clock {
  var date = noon
}

/// The engine's time, which a test moves; read from the engine's actor, so it is held under a lock.
final class EngineClock: Sendable {
  private let date: Mutex<Date>

  init(_ date: Date) {
    self.date = Mutex(date)
  }

  var now: Date {
    get { date.withLock { $0 } }
    set { date.withLock { $0 = newValue } }
  }
}

/// A wait that ends only when cancelled: the engine's waits (450 ms after a change, before a retry) never run out, so
/// only what the test does sends a draft.
let neverEnding: @Sendable (Duration) async throws -> Void = { _ in
  try await Task.sleep(nanoseconds: 86_400_000_000_000)
}

/// A model signed in as `one` over `copy`, its engine past its first pass. The engine's own clock stays at the
/// start, so it asks for no day page the copy lacks after the test moves the model's. `drafts` are in the store before
/// the engine starts.
@MainActor
struct Harness {
  let server: TestServer
  let store: TestStore
  let engine: SyncEngine
  let model: AppModel

  /// `relay`: the engine's states reach the model through it, so a test can hand them over late. `engineClock`: the
  /// engine reads its time from it, so a test can move the engine's day; without one it stays at the start.
  /// `asksForDayDrafts`: off unless a test opts in, so a test that shows today meets no ask it did not script;
  /// `draftSleep` is how the model waits out an ask's 60 seconds. `starts`: false leaves the model not started, with
  /// no state but the first and no copy shown; the test starts it.
  init(
    copy: Workspace, clock: Clock = Clock(), drafts: [PageDraft] = [],
    sleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep, relay: StateRelay? = nil,
    engineClock: EngineClock? = nil, asksForDayDrafts: Bool = false,
    draftSleep: @escaping @Sendable (Duration) async throws -> Void = SyncEngine.sleep, starts: Bool = true
  ) async throws {
    server = TestServer([
      .account(Account(owner: "one", email: "one@example.com", signIn: true)),
      .workspace(.unchanged(revision: copy.revision, owner: "one")),
    ])
    store = TestStore()
    try await store.replace(with: copy, owner: "one")
    for draft in drafts { try await store.put(draft) }
    let tokens = MemoryTokenStore()
    try tokens.write(one)
    let start = clock.date
    let now: @Sendable () -> Date
    if let engineClock {
      now = { engineClock.now }
    } else {
      now = { start }
    }
    engine = SyncEngine(transport: server, tokens: tokens, store: store, sleep: sleep, now: now)
    model = AppModel(
      engine: engine, keepsChanges: true, now: { clock.date }, states: relay?.follow(engine.states),
      asksForDayDrafts: asksForDayDrafts, draftSleep: draftSleep)
    guard starts else { return }
    model.start()
    try await until { [model] in model.state.phase == .ready && model.state.workspace != nil }
    await engine.settled()
  }

  func status(_ taskId: String) -> TodoTask.Status? {
    model.workspace?.task(taskId)?.status
  }
}

/// Hands the engine's states to a model in the order published, or keeps them back while held: the order in which a
/// state and the answer to the call that published it reach the model is not promised, and a test can turn it round.
@MainActor
final class StateRelay {
  private var held = false
  private(set) var kept: [SyncState] = []
  private var continuation: AsyncStream<SyncState>.Continuation?
  private var forwarding: Task<Void, Never>?

  func follow(_ source: AsyncStream<SyncState>) -> AsyncStream<SyncState> {
    let (stream, continuation) = AsyncStream.makeStream(of: SyncState.self)
    self.continuation = continuation
    forwarding = Task { [weak self] in
      for await state in source { self?.pass(state) }
    }
    return stream
  }

  func hold() { held = true }

  /// Forgets the states kept back: the model next gets whatever comes after them, as a reader that subscribes late
  /// gets only the current state.
  func discardKept() { kept = [] }

  /// Ends the model's stream, as when the engine is gone.
  func finish() {
    forwarding?.cancel()
    continuation?.finish()
  }

  /// Changes every state kept back, so the model gets states the engine never made (one with no copy, say).
  func changeKept(_ change: (inout SyncState) -> Void) {
    for index in kept.indices { change(&kept[index]) }
  }

  func release() {
    held = false
    for state in kept { continuation?.yield(state) }
    kept = []
  }

  private func pass(_ state: SyncState) {
    if held { kept.append(state) } else { continuation?.yield(state) }
  }

  isolated deinit {
    forwarding?.cancel()
    continuation?.finish()
  }
}

/// Waits, a few milliseconds at a time, for `condition`; records an issue after two seconds.
@MainActor
func until(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
  for _ in 0..<400 {
    if condition() { return }
    try await Task.sleep(for: .milliseconds(5))
  }
  Issue.record("Timed out waiting", sourceLocation: sourceLocation)
}
