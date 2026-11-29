import Foundation
import Testing

/// The tests' own wait (`soon`, `eventually`): what its ten seconds are seconds of.
@MainActor
@Suite struct SoonTests {
  @MainActor private final class Arrival {
    var arrived = false
  }

  /// Synchronous, so that the thread is held and no other turn runs meanwhile.
  private static func holdTheMainThread(for seconds: TimeInterval) {
    Thread.sleep(forTimeInterval: seconds)
  }

  /// CI's simulator holds the main thread for 5 to 15 seconds in the turn after a sheet is presented, and what the
  /// test waits for arrives in the turn after that: the held turn is not time the code under test had.
  @Test func a_turn_the_main_thread_was_held_for_is_not_counted_against_the_wait() async throws {
    let arrival = Arrival()
    Task { @MainActor in
      // Twice the wait's whole patience, in one turn.
      Self.holdTheMainThread(for: 0.4)
      Task { @MainActor in arrival.arrived = true }
    }

    try await soon(within: .milliseconds(200)) { arrival.arrived }

    #expect(arrival.arrived)
  }

  @Test func a_held_turn_is_not_counted_against_a_wait_for_an_actors_answer() async throws {
    let arrival = Arrival()
    Task { @MainActor in
      Self.holdTheMainThread(for: 0.4)
      Task { @MainActor in arrival.arrived = true }
    }

    try await eventually(within: .milliseconds(200)) { arrival.arrived }

    #expect(arrival.arrived)
  }

  @Test func a_wait_for_what_never_comes_still_ends() async throws {
    let clock = ContinuousClock()
    let began = clock.now

    await withKnownIssue {
      try await soon(within: .milliseconds(100)) { false }
    }

    #expect(clock.now - began >= .milliseconds(100), "it waited its patience out")
    #expect(clock.now - began < .seconds(5), "and no longer than a slow machine needs for it")
  }
}
