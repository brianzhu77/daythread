#if canImport(UIKit)
  import DaythreadCore
  import Foundation
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// What a held line costs (M7, Task 3 of 1f.1). On request only (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`), as the
    /// app's typing budget: a time holds only on the machine it was measured on. The figures are always printed.
    @MainActor
    @Suite(
      .enabled(
        if: ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_BUDGET"] == "1",
        "only when asked: TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1"))
    struct LineMoveCostTests {
      private func milliseconds(_ runs: [Double]) -> String {
        runs.map { String(format: "%.4f", $0) }.joined(separator: " ")
      }

      /// M7: the landing over 300 rows (depths 0, 1, 2, 1 in turn), at 100 heights spread evenly over them; the median
      /// of one call under 1 ms.
      @Test func the_landing_over_300_rows_costs_under_a_millisecond() {
        let depths = [0, 1, 2, 1]
        var built: [LandingRow] = []
        for index in 0..<300 {
          let top = Double(index) * 44
          built.append(
            LandingRow(id: "r\(index)", depth: depths[index % 4], minY: top, maxY: top + 44, isHeld: index == 7))
        }
        let synthetic = LandingRows(built)
        let clock = ContinuousClock()
        var landed = 0
        var runs: [Double] = []
        for step in 0..<100 {
          // 100 heights spread evenly over the 300 rows (every third row), each in its row's lower half, where the
          // landing also reads the next row.
          let y = Double(step) * 132 + 30
          let took = clock.measure {
            if synthetic.landing(atY: y) != nil { landed += 1 }
          }
          runs.append(took / .milliseconds(1))
        }
        let median = runs.sorted()[runs.count / 2]
        print(
          "M7: the landing over 300 rows, 100 heights: runs \(milliseconds(runs)), median"
            + " \(String(format: "%.4f", median)) ms (bar 1 ms); \(landed) landed")
        #expect(landed == 100, "no height is over the held row r7")
        #expect(median < 1, "ms, one landing over 300 rows")
      }

      /// The rows' frames read from a laid-out page of 300 lines into a `LandingRows`, ten times; the median under
      /// 5 ms (Question 11).
      @Test func reading_300_rows_frames_is_printed() throws {
        let screen = try Screen.editing((0..<300).map { block("l\($0)", "paragraph", text: "Line \($0)") })
        _ = screen.list
        let clock = ContinuousClock()
        var counted: [Int] = []
        var runs: [Double] = []
        for _ in 0..<10 {
          let took = clock.measure {
            counted.append(screen.controller.landingRows(holding: []).count)
          }
          runs.append(took / .milliseconds(1))
        }
        let median = runs.sorted()[runs.count / 2]
        print(
          "M7: reading 300 rows' frames: runs \(milliseconds(runs)), median \(String(format: "%.4f", median)) ms"
            + " (bar 5 ms)")
        #expect(counted == Array(repeating: 300, count: 10))
        #expect(screen.controller.landingRowsRead == 10)
        #expect(median < 5, "ms, one read of 300 rows' frames")
      }

      /// One update's landing while a line of a 300-line page is held (Task 8): from the cache while the list stands
      /// still, read again after each scroll (the autoscroll's case), and read live as before the cache. 100 updates
      /// each; the medians printed, a miss under the read's 5 ms bar.
      @Test func a_held_landing_with_and_without_the_cache_is_printed() throws {
        let screen = try Screen.editing((0..<300).map { block("l\($0)", "paragraph", text: "Line \($0)") })
        let list = screen.list
        let controller = screen.controller
        controller.beginHold(["l299"], lifting: .line("l299"))
        let clock = ContinuousClock()
        let top = list.contentOffset.y
        let heights = (0..<100).map { top + 100 + CGFloat($0) * 6 }
        func median(_ runs: [Double]) -> Double { runs.sorted()[runs.count / 2] }

        let readBefore = controller.landingRowsRead
        var cached: [Double] = []
        for y in heights {
          cached.append(clock.measure { _ = controller.landing(atY: y) } / .milliseconds(1))
        }
        let cachedReads = controller.landingRowsRead - readBefore

        var live: [Double] = []
        for y in heights {
          live.append(
            clock.measure { _ = controller.landingRows(holding: ["l299"]).landing(atY: Double(y)) }
              / .milliseconds(1))
        }

        let missBefore = controller.landingRowsRead
        var missed: [Double] = []
        for (step, y) in heights.enumerated() {
          list.setContentOffset(CGPoint(x: 0, y: top + CGFloat(step + 1) * 5), animated: false)
          list.layoutIfNeeded()
          let finger = y + CGFloat(step + 1) * 5
          missed.append(clock.measure { _ = controller.landing(atY: finger) } / .milliseconds(1))
        }
        let missReads = controller.landingRowsRead - missBefore

        print(
          "Task 8: a held landing over 300 rows, 100 updates: cached median"
            + " \(String(format: "%.4f", median(cached))) ms (first \(String(format: "%.4f", cached[0])) ms,"
            + " \(cachedReads) read); after each scroll median \(String(format: "%.4f", median(missed))) ms"
            + " (\(missReads) reads); live median \(String(format: "%.4f", median(live))) ms")
        #expect(cachedReads == 1)
        #expect(missReads == 100)
        #expect(median(missed) < 5, "ms, a landing read again after a scroll")
      }
    }
  }
#endif
