#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// Bullets `a` and `b`, then `p` with `p1` nested under it and `p11` under that (depth 0, 0, 0, 1, 2).
  private func nestedBullets() -> [Block] {
    [
      block("a", "bulletListItem", text: "Bullet a"), block("b", "bulletListItem", text: "Bullet b"),
      block(
        "p", "bulletListItem", text: "A parent",
        children: [
          block(
            "p1", "bulletListItem", text: "First child",
            children: [block("p11", "bulletListItem", text: "Grandchild")])
        ]),
    ]
  }

  extension OnScreen {
    /// The drop line (Task 7 of 1f.1, D71): a 2-pt view in the tint, over the rows, at the landing's height and
    /// depth, mirrored in a right-to-left layout. The drag's own callbacks are the real-touch tests'; these pin where
    /// the line is put and when it is gone.
    @MainActor
    @Suite struct DropLineTests {
      private func showing(category: UIContentSizeCategory = .large) throws -> Screen {
        try Screen.editing(nestedBullets(), width: 390, height: 844, category: category)
      }

      private func landing(at depth: Int, y: Double = 200) -> Landing {
        Landing(target: MoveTarget(id: "b", place: .before), lineY: y, depth: depth)
      }

      /// Where the content of row `id` starts, in the window's points (what is seen): its cell's content leading
      /// layout margin, so it holds the row's own indentation.
      private func contentLeadingEdge(of id: String, in screen: Screen) throws -> CGFloat {
        let index = try #require(screen.controller.orderedItems.firstIndex(of: .line(id)), "\(id) is not listed")
        let content = try screen.cell(index).contentView
        let edge =
          screen.list.effectiveUserInterfaceLayoutDirection == .rightToLeft
          ? CGPoint(x: content.bounds.maxX - content.layoutMargins.right, y: 0)
          : CGPoint(x: content.layoutMargins.left, y: 0)
        return content.convert(edge, to: nil).x
      }

      /// The line as seen, in the window's points.
      private func seen(_ line: UIView) -> CGRect { line.convert(line.bounds, to: nil) }

      private func lineInTheList(_ screen: Screen) -> UIView { screen.controller.dropLine }

      // MARK: where the line sits

      @Test func the_drop_line_sits_at_the_landing_inset_to_its_depth() throws {
        let screen = try showing()
        let line = lineInTheList(screen)
        for (depth, row) in [(0, "a"), (1, "p1"), (2, "p11")] {
          screen.controller.showDropLine(landing(at: depth))
          #expect(!line.isHidden)
          #expect(line.superview === screen.list)
          #expect(seen(line).minX == (try contentLeadingEdge(of: row, in: screen)), "depth \(depth)")
          #expect(line.frame.midY == 200)
          #expect(line.frame.height == 2)
          #expect(
            seen(line).maxX == screen.list.bounds.width - screen.list.layoutMargins.right, "its trailing edge")
        }
      }

      @Test func in_a_right_to_left_layout_the_inset_is_on_the_right() throws {
        let screen = try showing()
        screen.list.semanticContentAttribute = .forceRightToLeft
        screen.list.layoutIfNeeded()
        let line = lineInTheList(screen)
        for (depth, row) in [(0, "a"), (2, "p11")] {
          screen.controller.showDropLine(landing(at: depth))
          #expect(seen(line).maxX == (try contentLeadingEdge(of: row, in: screen)), "depth \(depth)")
          #expect(seen(line).minX == screen.list.layoutMargins.left, "its trailing edge is on the left")
          #expect(line.frame.midY == 200)
          #expect(line.frame.height == 2)
        }
        #expect(
          seen(lineInTheList(screen)).maxX < screen.list.bounds.width - 2 * DocumentViewController.indentationWidth + 1,
          "depth 2 is moved in from the right")
      }

      @Test func at_the_largest_size_the_inset_follows_the_rows() throws {
        let screen = try showing(category: .accessibilityExtraExtraExtraLarge)
        let line = lineInTheList(screen)
        for (depth, row) in [(0, "a"), (2, "p11")] {
          screen.controller.showDropLine(landing(at: depth, y: 300))
          #expect(seen(line).minX == (try contentLeadingEdge(of: row, in: screen)), "depth \(depth)")
          #expect(line.frame.midY == 300)
          #expect(line.frame.height == 2)
        }
      }

      @Test func the_drop_line_is_the_tint_over_the_rows() throws {
        let screen = try showing()
        let line = lineInTheList(screen)
        #expect(line.backgroundColor == screen.list.tintColor)
        #expect(line.layer.zPosition == 1000)
        #expect(!line.isUserInteractionEnabled, "a touch goes through it")
      }

      // MARK: when it is gone

      @Test func it_is_hidden_until_a_landing_shows() throws {
        let screen = try showing()
        #expect(lineInTheList(screen).isHidden)
      }

      @Test func no_landing_hides_the_drop_line() throws {
        let screen = try showing()
        screen.controller.showDropLine(landing(at: 0))
        #expect(!lineInTheList(screen).isHidden)
        screen.controller.showDropLine(nil)
        #expect(lineInTheList(screen).isHidden)
      }

      @Test func the_end_of_a_hold_hides_it() throws {
        let screen = try showing()
        screen.controller.beginHold(["a"], lifting: .line("a"))
        screen.controller.showDropLine(landing(at: 1))
        #expect(!lineInTheList(screen).isHidden)
        screen.controller.endHold()
        #expect(lineInTheList(screen).isHidden)
      }

      /// A drop is drawn over the list: the line is gone before the page moves, accepted or refused.
      @Test func a_drop_hides_it() throws {
        let screen = try showing()
        screen.controller.beginHold(["a"], lifting: .line("a"))
        screen.controller.showDropLine(landing(at: 0))
        let b = try #require(screen.controller.orderedItems.firstIndex(of: .line("b")))
        let frame = try #require(screen.list.layoutAttributesForItem(at: IndexPath(item: b, section: 0))?.frame)
        _ = screen.controller.dropHeld(atY: frame.maxY - 2)
        #expect(lineInTheList(screen).isHidden)
        screen.controller.endHold()
        screen.controller.showDropLine(landing(at: 0))
        #expect(screen.controller.dropHeld(atY: 100) == nil, "nothing is held")
        #expect(lineInTheList(screen).isHidden, "a refused drop hides it as well")
      }
    }
  }
#endif
