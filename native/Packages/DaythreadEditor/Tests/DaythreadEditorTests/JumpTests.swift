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

  /// How long, in the run loop's turns, a test waits for a released tint to go. Its end comes from a task off the main
  /// actor, which CI's simulator once left unrun for the 5 seconds a wait gives by default. A wait ends as soon as the
  /// tint has gone, so a green run takes no longer.
  private let releasedTintGoes: TimeInterval = 30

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

      /// Puts the caret in the line and waits for it to hold the keyboard, for the keyboard's inset on the list, and
      /// for the list's scroll to the caret (the line wholly in what the list shows above the keyboard).
      private func type(in name: String, on screen: Screen) throws -> LineTextView {
        let line = try screen.focus(try index(.line(name), in: screen).item)
        _ = screen.wait {
          let list = screen.list
          let shown = list.bounds.inset(by: list.adjustedContentInset)
          return line.isFirstResponder && list.contentInset.bottom > 0
            && shown.contains(line.convert(line.bounds, to: list))
        }
        return line
      }

      private func frameInWindow(_ view: UIView) -> CGRect {
        view.convert(view.bounds, to: nil)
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
        _ = screen.controller.scroll(toRow: "p20", animated: false)
        let line = try type(in: "p20", on: screen)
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

      /// After a jump he puts the caret in a line low on the screen: the keyboard rises and the list scrolls to the
      /// caret. A later change of the header keeps his line where it is, not the row jumped to.
      @Test func a_kept_jump_gives_way_to_the_line_he_types_in() throws {
        let (screen, header, _) = try page()
        #expect(screen.controller.scroll(toRow: "p40", animated: false, position: .thirdDown))
        #expect(settles(.line("p40"), at: thirdDown(screen.list), in: screen))
        let jumpedTo = screen.list.contentOffset.y
        let line = try type(in: "p49", on: screen)
        #expect(screen.list.contentInset.bottom > 0, "the keyboard is up")
        #expect(abs(screen.list.contentOffset.y - jumpedTo) > 0.5, "the list scrolled to the caret")
        let before = frameInWindow(line)

        header.constant = 320
        screen.controller.headerDidChange()
        #expect(screen.wait { abs(frameInWindow(line).minY - before.minY) < 0.5 }, "\(frameInWindow(line)) was \(before)")
        #expect(line.isFirstResponder)
      }

      /// He types while a jump is kept, and guests arrive above his line: the list keeps his line where it is, and a
      /// later change of the header does too.
      @Test func guests_arriving_after_a_jump_leave_the_typed_line_where_it_is() throws {
        let (screen, header, _) = try page()
        _ = screen.controller.scroll(toRow: "p40", animated: false)
        let line = try type(in: "p45", on: screen)
        #expect(screen.controller.scroll(toRow: "p40", animated: false, position: .thirdDown))
        _ = screen.wait { abs(((try? onScreen(.line("p40"), in: screen)) ?? 0) - thirdDown(screen.list)) < 0.5 }
        let before = frameInWindow(line)

        screen.controller.setGuestRows([
          GuestRow(
            id: "g1", place: .after(lineID: "p50"), kind: .line, words: "A guest", detail: "", spokenKind: "",
            actions: []),
          GuestRow(
            id: "a1", place: .after(lineID: "p41"), kind: .line, words: "Above", detail: "", spokenKind: "", actions: []),
          GuestRow(
            id: "a2", place: .after(lineID: "p42"), kind: .line, words: "Above too", detail: "", spokenKind: "",
            actions: []),
        ])
        #expect(screen.wait { abs(frameInWindow(line).minY - before.minY) < 0.5 }, "the guests moved his line")

        header.constant = 320
        screen.controller.headerDidChange()
        _ = screen.wait(0.3) { false }
        #expect(abs(frameInWindow(line).minY - before.minY) < 0.5, "\(frameInWindow(line)) was \(before)")
        #expect(line.isFirstResponder)
      }

      /// A tap on the status bar scrolls the list to its top: the jump is no longer kept.
      @Test func a_scroll_to_the_top_ends_the_keep() throws {
        let (screen, header, _) = try page()
        #expect(screen.controller.scroll(toRow: "p2", animated: false, position: .thirdDown))
        let list = screen.list
        #expect(screen.wait { abs(list.contentOffset.y + list.adjustedContentInset.top) < 0.5 }, "at its top")
        let put = try onScreen(.line("p2"), in: screen)
        list.delegate?.scrollViewDidScrollToTop?(list)

        header.constant = 320
        screen.controller.headerDidChange()
        #expect(settles(.line("p2"), at: put + 200, in: screen), "kept after the scroll to the top")
      }

      /// The row jumped to is no longer listed when the header changes: the keep ends, and does not come back when the
      /// row is listed again.
      @Test func a_keep_whose_row_is_gone_does_not_come_back() throws {
        let (screen, header, _) = try page()
        let early = GuestRow(
          id: "g1", place: .after(lineID: "p1"), kind: .line, words: "A guest", detail: "", spokenKind: "", actions: [])
        screen.controller.setGuestRows([early])
        #expect(screen.controller.scroll(toGuest: "g1", animated: false, position: .thirdDown))
        let list = screen.list
        #expect(screen.wait { abs(list.contentOffset.y + list.adjustedContentInset.top) < 0.5 }, "at its top")

        screen.controller.setGuestRows([])
        header.constant = 320
        screen.controller.headerDidChange()
        _ = screen.wait(0.3) { false }
        screen.controller.setGuestRows([early])
        _ = screen.wait(0.3) { false }
        let back = try onScreen(.guest("g1"), in: screen)

        header.constant = 520
        screen.controller.headerDidChange()
        #expect(settles(.guest("g1"), at: back + 200, in: screen), "the keep came back with its row")
      }

      // MARK: the wave's keep

      /// The row jumped to leaves the list and comes back before any change of the header: it is not kept.
      @Test func a_row_removed_and_restored_between_header_changes_is_not_kept() throws {
        let (screen, header, _) = try page()
        let early = GuestRow(
          id: "g1", place: .after(lineID: "p1"), kind: .line, words: "A guest", detail: "", spokenKind: "", actions: [])
        screen.controller.setGuestRows([early])
        #expect(screen.controller.scroll(toGuest: "g1", animated: false, position: .thirdDown))
        let list = screen.list
        #expect(screen.wait { abs(list.contentOffset.y + list.adjustedContentInset.top) < 0.5 }, "at its top")
        screen.controller.setGuestRows([])
        screen.controller.setGuestRows([early])
        _ = screen.wait(0.3) { false }
        let back = try onScreen(.guest("g1"), in: screen)

        header.constant = 320
        screen.controller.headerDidChange()
        #expect(settles(.guest("g1"), at: back + 200, in: screen), "the keep came back with its row")
      }

      /// He types in a line above the row jumped to, and his line grows by a line: a change of the header keeps his
      /// line where it is, not the row jumped to.
      @Test func the_line_he_types_in_wins_over_a_kept_jump() throws {
        let (screen, header, _) = try page()
        _ = screen.controller.scroll(toRow: "p30", animated: false)
        let line = try type(in: "p31", on: screen)
        #expect(screen.controller.scroll(toRow: "p34", animated: false, position: .thirdDown))
        #expect(settles(.line("p34"), at: thirdDown(screen.list), in: screen))
        let below = try onScreen(.line("p34"), in: screen)

        line.selectedRange = NSRange(location: (line.text as NSString).length, length: 0)
        line.insertText(" and a few more words, enough of them to wrap this line onto another one")
        #expect(screen.wait { ((try? onScreen(.line("p34"), in: screen)) ?? below) > below + 10 }, "his line did not grow")
        _ = screen.wait(0.3) { false }
        let before = frameInWindow(line)

        header.constant = 320
        screen.controller.headerDidChange()
        _ = screen.wait(0.3) { false }
        #expect(abs(frameInWindow(line).minY - before.minY) < 0.5, "\(frameInWindow(line)) was \(before)")
        #expect(line.isFirstResponder)
      }

      /// Another account's page with the same id (`edit` afresh): nothing of the jump on the page before is kept.
      @Test func an_afresh_edit_of_the_same_page_ends_the_jump_and_the_tint() throws {
        let (screen, header, sleep) = try page()
        defer { sleep.release() }
        #expect(screen.controller.scroll(toRow: "p2", animated: false, position: .thirdDown))
        #expect(screen.controller.tint(row: "p2"))
        let list = screen.list
        #expect(screen.wait { abs(list.contentOffset.y + list.adjustedContentInset.top) < 0.5 }, "at its top")

        let blocks = try screen.blocks()
        screen.controller.edit(page: try makePage(blocks), in: try makeWorkspace(), afresh: true)
        _ = screen.wait(0.3) { false }
        #expect(screen.controller.tintView == nil, "the tint carried over")
        let put = try onScreen(.line("p2"), in: screen)

        header.constant = 320
        screen.controller.headerDidChange()
        #expect(settles(.line("p2"), at: put + 200, in: screen), "the keep carried over")
      }

      // MARK: VoiceOver

      @Test func a_tint_tells_voiceover_where_it_is() throws {
        let (screen, _, sleep) = try page()
        defer { sleep.release() }
        var posted: [(UIAccessibility.Notification, UIView?)] = []
        screen.controller.postsAccessibilityNotification = { posted.append(($0, $1 as? UIView)) }

        _ = screen.controller.scroll(toRow: "p40", animated: false, position: .thirdDown)
        #expect(screen.controller.tint(row: "p40"))
        let row = try screen.cell(try index(.line("p40"), in: screen).item)
        #expect(posted.count == 1)
        #expect(posted.first?.0 == .layoutChanged)
        #expect(posted.first?.1 === row, "not the row's cell")

        _ = screen.controller.scroll(toGuest: "g1", animated: false, position: .thirdDown)
        #expect(screen.controller.tint(guest: "g1"))
        let guest = try screen.cell(try index(.guest("g1"), in: screen).item)
        #expect(posted.count == 2)
        #expect(posted.last?.0 == .layoutChanged)
        #expect(posted.last?.1 === guest, "not the guest's cell")

        #expect(!screen.controller.tint(row: "nowhere"))
        #expect(!screen.controller.tint(guest: "nowhere"))
        #expect(posted.count == 2, "posted for a row not listed")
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
        defer { sleep.release() }
        _ = screen.controller.scroll(toRow: "p40", animated: false, position: .thirdDown)
        #expect(screen.controller.tint(row: "p40"))
        _ = try expectTint(over: .line("p40"), in: screen)
        #expect(screen.wait { sleep.asked == [.seconds(1.5)] }, "asked \(sleep.asked)")
        #expect(DocumentViewController.tintDuration == .seconds(1.5))

        #expect(!screen.wait(0.2) { screen.controller.tintView == nil }, "gone before its time")
        sleep.release()
        #expect(screen.wait(releasedTintGoes) { screen.controller.tintView == nil })
      }

      @Test func with_reduce_motion_the_tint_is_shown_and_then_gone() throws {
        let (screen, _, sleep) = try page()
        defer { sleep.release() }
        screen.controller.reducesMotion = { true }
        #expect(screen.controller.tint(row: "p3"))
        let tint = try expectTint(over: .line("p3"), in: screen)
        #expect(screen.wait { !sleep.asked.isEmpty })
        _ = screen.wait(0.3) { false }
        #expect(tint.alpha == 1, "faded")
        #expect(tint.layer.animationKeys()?.isEmpty ?? true, "animated")
        sleep.release()
        #expect(screen.wait(releasedTintGoes) { screen.controller.tintView == nil })
      }

      @Test func a_reconfigure_does_not_cut_the_tint_short() throws {
        let (screen, _, sleep) = try page()
        defer { sleep.release() }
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
        #expect(screen.wait(releasedTintGoes) { screen.controller.tintView == nil })
      }

      /// The tint goes with its row when a row above it changes height, and goes away when its row leaves the list.
      @Test func the_tint_follows_its_row() throws {
        let (screen, _, sleep) = try page()
        defer { sleep.release() }
        _ = screen.controller.scroll(toRow: "p40", animated: false, position: .thirdDown)
        #expect(screen.controller.tint(row: "p40"))
        let before = try #require(screen.controller.tintView).frame

        var blocks = try screen.blocks()
        let p38 = try #require(blocks.firstIndex { $0.id == "p38" })
        blocks[p38] = block("p38", "paragraph", text: String(repeating: "A line long enough to wrap. ", count: 8))
        screen.controller.replace(document: Document.write(blocks), in: try makeWorkspace())
        #expect(screen.wait { (screen.controller.tintView?.frame.minY ?? 0) > before.minY + 20 }, "the tint stayed put")
        _ = try expectTint(over: .line("p40"), in: screen)

        #expect(screen.controller.tint(guest: "g1"))
        screen.controller.setGuestRows([])
        #expect(screen.wait { screen.controller.tintView == nil }, "a tint over a row no longer listed")
      }

      @Test func a_guest_is_tinted_by_its_id() throws {
        let (screen, _, sleep) = try page()
        defer { sleep.release() }
        _ = screen.controller.scroll(toGuest: "g1", animated: false, position: .thirdDown)
        #expect(screen.controller.tint(guest: "g1"))
        _ = try expectTint(over: .guest("g1"), in: screen)
        #expect(!screen.controller.tint(guest: "nowhere"))
        // `release` returns only the waits asked for so far: one made before the tint's task reached its sleep is lost,
        // and the tint then never goes (seen on CI, 2026-12-01).
        #expect(screen.wait { !sleep.asked.isEmpty })
        sleep.release()
        #expect(screen.wait(releasedTintGoes) { screen.controller.tintView == nil })
      }

      @Test func a_second_tint_replaces_the_first() throws {
        let (screen, _, sleep) = try page()
        defer { sleep.release() }
        #expect(screen.controller.tint(row: "p3"))
        let first = try #require(screen.controller.tintView)
        #expect(screen.controller.tint(row: "p5"))
        let second = try expectTint(over: .line("p5"), in: screen)
        #expect(first !== second)
        #expect(first.superview == nil, "the first is still drawn")
        #expect(screen.wait { sleep.asked.count == 2 })
        // The first's wait returning takes nothing away.
        sleep.release()
        #expect(screen.wait(releasedTintGoes) { screen.controller.tintView == nil })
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
