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

  /// A drag session the test stands in for: UIKit's `UIDragSession` is a protocol, so the delegate's own callbacks can be
  /// driven with it (a real session exists only under a touch).
  private final class StandInDragSession: NSObject, UIDragSession {
    var items: [UIDragItem]
    var localContext: Any?
    var allowsMoveOperation = true
    var isRestrictedToDraggingApplication = true
    init(items: [UIDragItem]) { self.items = items }
    func location(in view: UIView) -> CGPoint { .zero }
    func hasItemsConforming(toTypeIdentifiers typeIdentifiers: [String]) -> Bool { false }
    func canLoadObjects(ofClass aClass: any NSItemProviderReading.Type) -> Bool { false }
  }

  /// A drop session over a finger's place in the list, the stand-in drag session its local one.
  private final class StandInDropSession: NSObject, UIDropSession {
    let drag: StandInDragSession
    let progress = Progress()
    var finger: CGPoint
    var items: [UIDragItem] { drag.items }
    var localDragSession: (any UIDragSession)? { drag }
    var progressIndicatorStyle: UIDropSessionProgressIndicatorStyle = .default
    var allowsMoveOperation = true
    var isRestrictedToDraggingApplication = true
    init(drag: StandInDragSession, finger: CGPoint) {
      self.drag = drag
      self.finger = finger
    }
    func location(in view: UIView) -> CGPoint { finger }
    func hasItemsConforming(toTypeIdentifiers typeIdentifiers: [String]) -> Bool { false }
    func canLoadObjects(ofClass aClass: any NSItemProviderReading.Type) -> Bool { false }
    func loadObjects(
      ofClass aClass: any NSItemProviderReading.Type, completion: @escaping ([any NSItemProviderReading]) -> Void
    ) -> Progress { Progress() }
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

      // MARK: the drag's own callbacks (a stand-in session)

      private func lift(_ ids: [String], in screen: Screen) -> StandInDragSession {
        let item = UIDragItem(itemProvider: NSItemProvider())
        item.localObject = LineDrag.HeldLines(ids: ids, lifted: .line(ids[0]))
        let drag = StandInDragSession(items: [item])
        screen.controller.lineDrag.collectionView(screen.list, dragSessionWillBegin: drag)
        return drag
      }

      private func frame(of id: String, in screen: Screen) throws -> CGRect {
        let index = try #require(screen.controller.orderedItems.firstIndex(of: .line(id)), "\(id) is not listed")
        return try #require(screen.list.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame)
      }

      private func update(_ drag: StandInDragSession, atY y: CGFloat, in screen: Screen) -> UICollectionViewDropProposal {
        screen.controller.lineDrag.collectionView(
          screen.list, dropSessionDidUpdate: StandInDropSession(drag: drag, finger: CGPoint(x: 100, y: y)),
          withDestinationIndexPath: nil)
      }

      @Test func an_update_over_a_landing_shows_the_line_at_its_depth() throws {
        let screen = try showing()
        let drag = lift(["a"], in: screen)
        // The lower half of `b`: after b, depth 0.
        let b = try frame(of: "b", in: screen)
        let proposal = update(drag, atY: b.maxY - 4, in: screen)
        let line = lineInTheList(screen)
        #expect(proposal.operation == .move)
        #expect(!line.isHidden)
        #expect(line.frame.midY == b.maxY)
        #expect(seen(line).minX == (try contentLeadingEdge(of: "b", in: screen)))
        // The upper half of `p11`, nested two deep: before p11, depth 2.
        let p11 = try frame(of: "p11", in: screen)
        _ = update(drag, atY: p11.minY + 4, in: screen)
        #expect(line.frame.midY == p11.minY)
        #expect(seen(line).minX == (try contentLeadingEdge(of: "p11", in: screen)), "at p11's depth")
      }

      @Test func an_update_over_no_landing_hides_it_and_cancels() throws {
        let screen = try showing()
        let drag = lift(["a"], in: screen)
        let b = try frame(of: "b", in: screen)
        _ = update(drag, atY: b.maxY - 4, in: screen)
        #expect(!lineInTheList(screen).isHidden)
        // Over the held row itself.
        let proposal = update(drag, atY: try frame(of: "a", in: screen).midY, in: screen)
        #expect(proposal.operation == .cancel)
        #expect(lineInTheList(screen).isHidden)
      }

      @Test func the_drop_leaving_or_ending_hides_it() throws {
        let screen = try showing()
        let drag = lift(["a"], in: screen)
        let drop = StandInDropSession(drag: drag, finger: CGPoint(x: 100, y: try frame(of: "b", in: screen).maxY - 4))
        let delegate = screen.controller.lineDrag
        _ = update(drag, atY: drop.finger.y, in: screen)
        #expect(!lineInTheList(screen).isHidden)
        delegate.collectionView(screen.list, dropSessionDidExit: drop)
        #expect(lineInTheList(screen).isHidden, "the finger left the list")
        _ = update(drag, atY: drop.finger.y, in: screen)
        #expect(!lineInTheList(screen).isHidden)
        delegate.collectionView(screen.list, dropSessionDidEnd: drop)
        #expect(lineInTheList(screen).isHidden, "the drop session ended")
        _ = update(drag, atY: drop.finger.y, in: screen)
        #expect(!lineInTheList(screen).isHidden)
        delegate.collectionView(screen.list, dragSessionDidEnd: drag)
        #expect(lineInTheList(screen).isHidden, "the drag ended: cancelled, or ended by the system")
      }

      @Test func an_update_with_no_lift_begun_shows_nothing() throws {
        let screen = try showing()
        let item = UIDragItem(itemProvider: NSItemProvider())
        item.localObject = LineDrag.HeldLines(ids: ["a"], lifted: .line("a"))
        let drag = StandInDragSession(items: [item])  // never began: no `dragSessionWillBegin`
        let b = try frame(of: "b", in: screen)
        let proposal = update(drag, atY: b.maxY - 4, in: screen)
        #expect(proposal.operation == .cancel)
        #expect(lineInTheList(screen).isHidden)
      }

      // MARK: whole pixels

      @Test func the_line_sits_on_whole_pixels() throws {
        let screen = try showing()
        let scale = screen.list.traitCollection.displayScale
        #expect(scale == 3, "the simulator's iPhone 17 is a 3x screen")
        // A fractional y, as a row at a large text size gives.
        screen.controller.showDropLine(landing(at: 1, y: 200.3333))
        let line = lineInTheList(screen)
        #expect((line.frame.minY * scale).rounded() == line.frame.minY * scale, "y on the pixel grid")
        #expect((line.frame.minX * scale).rounded() == line.frame.minX * scale, "x on the pixel grid")
        #expect(abs(line.frame.midY - 200.3333) <= 1 / scale, "within a pixel of the landing")
        #expect(line.frame.height == 2)
      }
    }
  }
#endif
