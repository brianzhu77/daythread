#if canImport(UIKit)
  import DaythreadCore
  import Foundation
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// The on-screen tests' own wait (`Screen.wait`): what its seconds are seconds of.
    @MainActor
    @Suite struct ScreenWaitTests {
      @MainActor private final class Arrival {
        var arrived = false
      }

      /// Holds the main thread for one turn of the run loop, and arrives several passes of the run loop later, each
      /// pass setting the timer of the next: as a layout that sizes a cell, lays the list out again and then scrolls.
      private static func holdTheMainThread(for seconds: TimeInterval, then arrival: Arrival) {
        RunLoop.main.perform {
          Thread.sleep(forTimeInterval: seconds)
          hop(6, then: arrival)
        }
      }

      private nonisolated static func hop(_ left: Int, then arrival: Arrival) {
        let timer = Timer(timeInterval: 0, repeats: false) { _ in
          if left > 1 { hop(left - 1, then: arrival) } else { MainActor.assumeIsolated { arrival.arrived = true } }
        }
        RunLoop.main.add(timer, forMode: .common)
      }

      private func screen() throws -> Screen {
        try Screen.editing([Block(id: "p1", type: "paragraph", props: JSONObject(), content: .array([]))])
      }

      /// CI's simulator holds the main thread for seconds at a time, and what a test waits for (the keyboard, a scroll,
      /// a layout) happens in the turns after: the held turn is not time the system had.
      @Test func a_turn_the_main_thread_was_held_for_is_not_counted_against_the_wait() throws {
        let screen = try screen()
        let arrival = Arrival()
        // Twice the wait's whole patience, in one turn.
        Self.holdTheMainThread(for: 0.4, then: arrival)

        #expect(screen.wait(0.2) { arrival.arrived }, "the wait ended inside the held turn")
      }

      /// A wait used to let the screen settle (`wait(0.6) { false }`) gives it that many turns' worth, held or not.
      @Test func a_settling_wait_outlasts_a_held_turn() throws {
        let screen = try screen()
        let arrival = Arrival()
        Self.holdTheMainThread(for: 0.4, then: arrival)

        _ = screen.wait(0.2) { false }

        #expect(arrival.arrived, "the settling wait ended before the turn after the held one")
      }

      @Test func a_wait_for_what_never_comes_still_ends() throws {
        let screen = try screen()
        let began = Date()

        #expect(!screen.wait(0.2) { false })

        #expect(Date().timeIntervalSince(began) >= 0.2, "it waited its patience out")
        #expect(Date().timeIntervalSince(began) < 5, "and no longer than a slow machine needs for it")
      }
    }
  }
#endif
