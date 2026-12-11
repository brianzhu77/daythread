#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// The rows' heights are measured once for the process (R19): a list at the caret on a new screen at a size, a
    /// weight and a width already measured builds no measuring list. Each test empties the shared store first, so
    /// it does not depend on the suites run before it.
    @MainActor
    @Suite struct CaretListHeightTests {
      /// A page of one empty paragraph, `p`.
      private func emptyLine() -> [Block] {
        [block("p", "paragraph", text: nil)]
      }

      /// A fresh screen `width` wide at `category`, bold or not, in the window's horizontal size class or `sizeClass`,
      /// with `/` typed in `p`: the measuring lists its first open built, and the panel's frame.
      private func firstOpen(
        width: CGFloat = 390, category: UIContentSizeCategory = .large, bold: Bool = false,
        sizeClass: UIUserInterfaceSizeClass? = nil
      ) throws -> (built: Int, frame: CGRect) {
        let screen = try Screen.editing(emptyLine(), width: width, category: category)
        defer {
          screen.window.endEditing(true)
          screen.window.isHidden = true
        }
        if bold {
          // The window's override reaches its views at a later turn.
          screen.window.traitOverrides.legibilityWeight = .bold
          #expect(screen.wait { screen.list.traitCollection.legibilityWeight == .bold })
        }
        if let sizeClass {
          screen.window.traitOverrides.horizontalSizeClass = sizeClass
          #expect(screen.wait { screen.list.traitCollection.horizontalSizeClass == sizeClass })
        }
        _ = screen.list
        let typedIn = try screen.focus(0)
        let before = CaretList.measuringListsBuilt
        typedIn.insertText("/")
        _ = screen.list
        let panel = try #require(screen.controller.caretList)
        #expect(panel.traitCollection.legibilityWeight == (bold ? .bold : .regular))
        if let sizeClass { #expect(panel.traitCollection.horizontalSizeClass == sizeClass) }
        #expect(!panel.isHidden)
        #expect(panel.rows.count == 9)
        return (CaretList.measuringListsBuilt - before, panel.frame)
      }

      @Test func a_first_open_measures_the_rows() throws {
        CaretList.forgetMeasuredHeights()
        let opened = try firstOpen()
        #expect(opened.built > 0, "the first open in the process measures the rows")
      }

      @Test func a_second_screen_at_the_same_size_and_width_measures_nothing() throws {
        CaretList.forgetMeasuredHeights()
        let first = try firstOpen()
        let second = try firstOpen()
        #expect(first.built > 0)
        #expect(second.built == 0, "the heights measured on the first screen are kept")
        #expect(second.frame == first.frame)
      }

      @Test func another_size_category_measures_again() throws {
        CaretList.forgetMeasuredHeights()
        _ = try firstOpen()
        let larger = try firstOpen(category: .extraExtraLarge)
        #expect(larger.built > 0)
      }

      @Test func another_width_measures_again() throws {
        CaretList.forgetMeasuredHeights()
        // At the accessibility sizes the panel is 360 wide, or the window's width less 40: 350 here, 310 there.
        _ = try firstOpen(width: 390, category: .accessibilityLarge)
        let narrower = try firstOpen(width: 350, category: .accessibilityLarge)
        #expect(narrower.built > 0)
      }

      @Test func bold_text_measures_again() throws {
        CaretList.forgetMeasuredHeights()
        _ = try firstOpen()
        let bold = try firstOpen(bold: true)
        #expect(bold.built > 0)
      }

      @Test func another_horizontal_size_class_measures_again() throws {
        CaretList.forgetMeasuredHeights()
        // The same panel width (350 at the accessibility sizes in a 390-point window) in both size classes.
        let compact = try firstOpen(category: .accessibilityLarge, sizeClass: .compact)
        let regular = try firstOpen(category: .accessibilityLarge, sizeClass: .regular)
        #expect(compact.built > 0)
        #expect(regular.frame.width == compact.frame.width)
        #expect(regular.built > 0, "a list in another size class has other cell margins")
      }
    }
  }
#endif
