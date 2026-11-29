#if canImport(UIKit)
  import DaythreadCore
  import Synchronization
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// A tint's wait, held by the test until it lets it go. Not on the main actor: the list's wait runs off it, and the
  /// test turns the run loop meanwhile.
  final class HeldSleep: Sendable {
    private let state = Mutex<(asked: [Duration], waiting: [CheckedContinuation<Void, any Error>])>(([], []))

    var asked: [Duration] { state.withLock { $0.asked } }

    func sleep(_ duration: Duration) async throws {
      try await withCheckedThrowingContinuation { continuation in
        state.withLock {
          $0.asked.append(duration)
          $0.waiting.append(continuation)
        }
      }
    }

    /// Every wait asked for so far returns.
    func release() {
      let waiting = state.withLock { state in
        defer { state.waiting = [] }
        return state.waiting
      }
      for continuation in waiting { continuation.resume() }
    }
  }

  extension OnScreen {
    /// A jump to a row: the list puts it a third of the way down and keeps it there through the header's layouts, and a
    /// tint in the accent colour lies over it for a moment (Task 6 of 1d.3a).
    @MainActor
    @Suite struct JumpTests {
      /// A page of `p1`…`p80` under a header 120 points tall (as `HeaderTests` makes it), with the guest `g1` after
      /// `p50`, its tint's wait held by the test.
      private func page(_ blocks: [Block] = (1...80).map { block("p\($0)", "paragraph", text: "Line \($0)") }) throws
        -> (screen: Screen, header: NSLayoutConstraint, sleep: HeldSleep)
      {
        let screen = try Screen.editing(blocks)
        let header = UIView()
        let height = header.heightAnchor.constraint(equalToConstant: 120)
        height.priority = .required - 1
        height.isActive = true
        screen.controller.headerView = header
        screen.controller.setGuestRows([
          GuestRow(
            id: "g1", place: .after(lineID: "p50"), kind: .line, words: "A guest", detail: "", spokenKind: "",
            actions: [])
        ])
        let sleep = HeldSleep()
        screen.controller.tintSleep = { try await sleep.sleep($0) }
        _ = screen.list
        return (screen, height, sleep)
      }

      private func index(_ item: ListItem, in screen: Screen) throws -> IndexPath {
        _ = screen.list
        let index = try #require(screen.controller.orderedItems.firstIndex(of: item), "\(item) is not listed")
        return IndexPath(item: index, section: 0)
      }

      /// Where the row's top is under the top of the list's frame, as the layout has it now.
      private func onScreen(_ item: ListItem, in screen: Screen) throws -> CGFloat {
        let list = screen.list
        let row = try #require(list.layoutAttributesForItem(at: try index(item, in: screen)))
        return row.frame.minY - list.contentOffset.y
      }

      /// A third of the way down what the list shows under its top inset and above its bottom safe area.
      private func thirdDown(_ list: UICollectionView) -> CGFloat {
        list.adjustedContentInset.top
          + (list.bounds.height - list.adjustedContentInset.top - list.safeAreaInsets.bottom) / 3
      }

      private func bottom(of list: UICollectionView) -> CGFloat {
        max(-list.adjustedContentInset.top, list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height)
      }

      /// Waits for the row's top to be `place` points under the list's top, within half a point.
      private func settles(_ item: ListItem, at place: CGFloat, in screen: Screen) -> Bool {
        screen.wait { ((try? onScreen(item, in: screen)).map { abs($0 - place) < 0.5 }) ?? false }
      }

      // MARK: the scroll

      @Test func with_no_position_the_row_is_at_the_top() throws {
        let (screen, _, _) = try page()
        #expect(screen.controller.scroll(toRow: "p40", animated: false))
        #expect(settles(.line("p40"), at: screen.list.adjustedContentInset.top, in: screen))
      }

      @Test func a_third_down_puts_the_rows_top_a_third_of_the_way_down() throws {
        let (screen, _, _) = try page()
        #expect(screen.controller.scroll(toRow: "p40", animated: false, position: .thirdDown))
        #expect(settles(.line("p40"), at: thirdDown(screen.list), in: screen), "at \(String(describing: try? onScreen(.line("p40"), in: screen)))")

        // With a line holding the keyboard: the keyboard is not counted.
        let typed = try index(.line("p20"), in: screen)
        _ = screen.controller.scroll(toRow: "p20", animated: false)
        let line = try screen.focus(typed.item)
        _ = screen.wait(1) { false }
        #expect(line.isFirstResponder)
        #expect(screen.controller.scroll(toRow: "p45", animated: false, position: .thirdDown))
        #expect(settles(.line("p45"), at: thirdDown(screen.list), in: screen), "at \(String(describing: try? onScreen(.line("p45"), in: screen)))")
      }

      @Test func near_the_ends_it_goes_as_far_as_the_content_allows() throws {
        let (screen, _, _) = try page()
        _ = screen.controller.scroll(toRow: "p40", animated: false)
        #expect(screen.controller.scroll(toRow: "p2", animated: false, position: .thirdDown))
        #expect(screen.wait { abs(screen.list.contentOffset.y + screen.list.adjustedContentInset.top) < 0.5 }, "at its top")

        #expect(screen.controller.scroll(toRow: "p80", animated: false, position: .thirdDown))
        #expect(screen.wait { abs(screen.list.contentOffset.y - bottom(of: screen.list)) < 0.5 }, "at its bottom")
      }

      @Test func a_guest_is_scrolled_to_by_its_id() throws {
        let (screen, _, _) = try page()
        #expect(screen.controller.scroll(toGuest: "g1", animated: false, position: .thirdDown))
        #expect(settles(.guest("g1"), at: thirdDown(screen.list), in: screen))

        let before = screen.list.contentOffset
        #expect(!screen.controller.scroll(toGuest: "nowhere", animated: false, position: .thirdDown))
        screen.controller.setGuestRows([
          GuestRow(
            id: "g2", place: .after(lineID: "absent"), kind: .line, words: "Not drawn", detail: "", spokenKind: "",
            actions: [])
        ])
        #expect(!screen.controller.scroll(toGuest: "g2", animated: false), "a guest whose line is not listed")
        _ = screen.wait(0.2) { false }
        #expect(screen.list.contentOffset == before, "nothing moved")
      }

      @Test func a_header_change_after_a_jump_keeps_the_row_where_it_was_put() throws {
        let (screen, header, _) = try page()
        #expect(screen.controller.scroll(toRow: "p40", animated: false, position: .thirdDown))
        let place = thirdDown(screen.list)
        #expect(settles(.line("p40"), at: place, in: screen))

        header.constant = 320
        screen.controller.headerDidChange()
        #expect(settles(.line("p40"), at: place, in: screen), "at \(String(describing: try? onScreen(.line("p40"), in: screen)))")

        // He drags: the row is his to move, and a later change of the header no longer puts it back.
        let list = screen.list
        list.delegate?.scrollViewWillBeginDragging?(list)
        list.setContentOffset(CGPoint(x: 0, y: list.contentOffset.y + 100), animated: false)
        let dragged = try onScreen(.line("p40"), in: screen)
        header.constant = 120
        screen.controller.headerDidChange()
        _ = screen.wait(0.3) { false }
        #expect(abs(try onScreen(.line("p40"), in: screen) - place) > 50, "put back where the jump put it")
        #expect(abs(dragged - place) > 50)

        // A row near the top, the list at its top and the whole header on screen above it: the list by itself would
        // move the row down with the header.
        #expect(screen.controller.scroll(toRow: "p2", animated: false, position: .thirdDown))
        #expect(screen.wait { abs(screen.list.contentOffset.y + screen.list.adjustedContentInset.top) < 0.5 }, "at its top")
        let near = try onScreen(.line("p2"), in: screen)
        header.constant = 320
        screen.controller.headerDidChange()
        #expect(
          settles(.line("p2"), at: near, in: screen),
          "at \(String(describing: try? onScreen(.line("p2"), in: screen))), put at \(near)")
      }

      // MARK: the tint

      /// The tint's view: over the row's frame, the accent colour at 0.15, taking no touch.
      private func expectTint(over item: ListItem, in screen: Screen) throws -> UIView {
        let tint = try #require(screen.controller.tintView, "no tint")
        let list = screen.list
        let row = try #require(list.layoutAttributesForItem(at: try index(item, in: screen))).frame
        let frame = tint.convert(tint.bounds, to: list)
        #expect(abs(frame.minY - row.minY) < 0.5 && abs(frame.height - row.height) < 0.5, "\(frame) is not \(row)")
        #expect(frame.minX <= row.minX + 0.5 && frame.maxX >= row.maxX - 0.5)
        let traits = list.traitCollection
        #expect(
          tint.backgroundColor?.resolvedColor(with: traits) == list.tintColor.withAlphaComponent(0.15).resolvedColor(with: traits))
        #expect(!tint.isUserInteractionEnabled)
        #expect(list.hitTest(CGPoint(x: row.midX, y: row.midY), with: nil) !== tint)
        return tint
      }

      @Test func a_tint_lies_over_the_row_until_its_time_is_up() throws {
        let (screen, _, sleep) = try page()
        _ = screen.controller.scroll(toRow: "p40", animated: false, position: .thirdDown)
        #expect(screen.controller.tint(row: "p40"))
        _ = try expectTint(over: .line("p40"), in: screen)
        #expect(screen.wait { sleep.asked == [.seconds(1.5)] }, "asked \(sleep.asked)")
        #expect(DocumentViewController.tintDuration == .seconds(1.5))

        #expect(!screen.wait(0.2) { screen.controller.tintView == nil }, "gone before its time")
        sleep.release()
        #expect(screen.wait { screen.controller.tintView == nil })
      }

      @Test func with_reduce_motion_the_tint_is_shown_and_then_gone() throws {
        let (screen, _, sleep) = try page()
        screen.controller.reducesMotion = { true }
        #expect(screen.controller.tint(row: "p3"))
        let tint = try expectTint(over: .line("p3"), in: screen)
        #expect(screen.wait { !sleep.asked.isEmpty })
        _ = screen.wait(0.3) { false }
        #expect(tint.alpha == 1, "faded")
        #expect(tint.layer.animationKeys()?.isEmpty ?? true, "animated")
        sleep.release()
        #expect(screen.wait { screen.controller.tintView == nil })
      }

      @Test func a_reconfigure_does_not_cut_the_tint_short() throws {
        let (screen, _, sleep) = try page()
        #expect(screen.controller.tint(row: "p3"))
        let tint = try #require(screen.controller.tintView)
        #expect(screen.wait { sleep.asked.count == 1 })

        screen.controller.actingRow = "p3"
        screen.controller.actingRow = nil
        screen.controller.setGuestRows([
          GuestRow(
            id: "g1", place: .after(lineID: "p50"), kind: .line, words: "A guest", detail: "", spokenKind: "",
            actions: [])
        ])
        var blocks = try screen.blocks()
        blocks[5] = block("p6", "paragraph", text: "Line 6, from elsewhere")
        screen.controller.replace(document: Document.write(blocks), in: try makeWorkspace())
        _ = screen.wait(0.3) { false }
        #expect(try screen.words()[5] == "Line 6, from elsewhere")
        #expect(screen.controller.tintView === tint, "the tint was cut short or restarted")
        #expect(tint.superview != nil)
        #expect(sleep.asked.count == 1, "restarted")
        sleep.release()
        #expect(screen.wait { screen.controller.tintView == nil })
      }

      @Test func a_guest_is_tinted_by_its_id() throws {
        let (screen, _, sleep) = try page()
        _ = screen.controller.scroll(toGuest: "g1", animated: false, position: .thirdDown)
        #expect(screen.controller.tint(guest: "g1"))
        _ = try expectTint(over: .guest("g1"), in: screen)
        #expect(!screen.controller.tint(guest: "nowhere"))
        sleep.release()
        #expect(screen.wait { screen.controller.tintView == nil })
      }

      @Test func a_second_tint_replaces_the_first() throws {
        let (screen, _, sleep) = try page()
        #expect(screen.controller.tint(row: "p3"))
        let first = try #require(screen.controller.tintView)
        #expect(screen.controller.tint(row: "p5"))
        let second = try expectTint(over: .line("p5"), in: screen)
        #expect(first !== second)
        #expect(first.superview == nil, "the first is still drawn")
        #expect(screen.wait { sleep.asked.count == 2 })
        // The first's wait returning takes nothing away.
        sleep.release()
        #expect(screen.wait { screen.controller.tintView == nil })
        #expect(second.superview == nil)
      }

      @Test func a_line_not_listed_is_neither_scrolled_to_nor_tinted() throws {
        let blocks = (1...80).map { block("p\($0)", "paragraph", text: "Line \($0)") } + [Block(
          id: "e1", type: "paragraph", props: JSONObject(), content: .array([]))]
        let (screen, _, _) = try page(blocks)
        screen.controller.setGuestRows([
          GuestRow(
            id: "g3", place: .replacing(lineID: "e1"), kind: .todo, words: "In its place", detail: "", spokenKind: "",
            actions: [])
        ])
        _ = screen.list
        #expect(screen.controller.hiddenLines == ["e1"])
        _ = screen.controller.scroll(toRow: "p10", animated: false)
        let before = screen.list.contentOffset
        #expect(!screen.controller.scroll(toRow: "e1", animated: false, position: .thirdDown))
        #expect(!screen.controller.tint(row: "e1"))
        #expect(screen.controller.tintView == nil)
        _ = screen.wait(0.2) { false }
        #expect(screen.list.contentOffset == before)
      }
    }
  }
#endif
