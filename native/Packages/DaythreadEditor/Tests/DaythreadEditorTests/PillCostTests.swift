#if canImport(UIKit)
  import Foundation
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// What a pill costs drawn cold (M5, Task 5). On request only (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`), as the app's
    /// typing budget: a time holds only on the machine it was measured on. The figures are always printed.
    @MainActor
    @Suite(
      .enabled(
        if: ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_BUDGET"] == "1",
        "only when asked: TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1"))
    struct PillCostTests {
      /// 100 pills of `Tomorrow · 3 PM` at `category`, each drawn with nothing kept: the median in milliseconds, and the
      /// last image's width against Ruling 3's.
      private func coldPills(_ category: UIContentSizeCategory) -> (median: Double, width: CGFloat, expected: CGFloat) {
        let traits = UITraitCollection {
          $0.preferredContentSizeCategory = category
          $0.displayScale = 3
          $0.userInterfaceStyle = .light
          $0.layoutDirection = .leftToRight
        }
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.label]
        let clock = ContinuousClock()
        var runs: [Double] = []
        var width: CGFloat = 0
        for _ in 0..<100 {
          TokenImages.forgetAll()
          var image: UIImage?
          let took = clock.measure {
            image = TokenImages.pill(
              "Tomorrow · 3 PM", attributes: attributes, maxWidth: .greatestFiniteMagnitude, traits: traits)
          }
          width = image?.size.width ?? 0
          runs.append(took / .milliseconds(1))
        }
        TokenImages.forgetAll()
        let median = runs.sorted()[runs.count / 2]
        return (median, width, expectedPillWidth("Tomorrow · 3 PM", font: font))
      }

      /// M5: a cold pill at the largest size, the median of 100 under 1 ms; the default size's printed beside it.
      @Test func a_cold_pill_costs_under_a_millisecond_at_the_largest_size() {
        let standard = coldPills(.large)
        let largest = coldPills(.accessibilityExtraExtraExtraLarge)
        print(
          "M5: a cold pill of Tomorrow · 3 PM, median of 100: AX5 \(String(format: "%.4f", largest.median)) ms"
            + " (bar 1 ms), default \(String(format: "%.4f", standard.median)) ms")
        #expect(abs(largest.width - largest.expected) <= 1, "the measured image is \(largest.width) wide")
        #expect(abs(standard.width - standard.expected) <= 1, "the measured image is \(standard.width) wide")
        #expect(largest.median < 1, "ms, one cold pill at the largest size")
      }
    }
  }
#endif
