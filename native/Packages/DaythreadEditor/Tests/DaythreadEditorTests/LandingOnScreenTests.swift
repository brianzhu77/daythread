#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// Five bullets `a`…`e`, a bullet `p` with `p1` and `p2` nested under it, and a synced block `s` with a line nested
  /// in it (not listed: a placeholder's children are not).
  private func movingBlocks() -> [Block] {
    ["a", "b", "c", "d", "e"].map { block($0, "bulletListItem", text: "Bullet \($0)") } + [
      block(
        "p", "bulletListItem", text: "A parent",
        children: [
          block("p1", "bulletListItem", text: "First child"), block("p2", "bulletListItem", text: "Second child"),
        ]),
      block("s", "syncedBlock", children: [block("s1", "paragraph", text: "Inside the synced block")]),
    ]
  }

  extension OnScreen {
    /// The landing read from the list's layout (Task 3 of 1f.1): the rows' frames as laid out, and where a finger's
    /// height over them lands.
    @MainActor
    @Suite struct LandingOnScreenTests {
      private func showing() throws -> Screen {
        try Screen.editing(movingBlocks(), width: 390, height: 844)
      }

      /// The frame the list's layout gives the item, in the list's content coordinates.
      private func frameOf(_ item: ListItem, in screen: Screen) throws -> CGRect {
        let list = screen.list
        let index = try #require(screen.controller.orderedItems.firstIndex(of: item), "\(item) is not listed")
        return try #require(list.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame)
      }

      private func upperHalf(of frame: CGRect) -> Double { Double(frame.midY) - 5 }
      private func lowerHalf(of frame: CGRect) -> Double { Double(frame.midY) + 5 }

      @Test func the_landing_reads_the_rows_as_laid_out() throws {
        let screen = try showing()
        let list = screen.list
        let read = screen.controller.landingRows(holding: [])
        let listedLines = screen.controller.orderedItems.enumerated().compactMap { index, item -> (String, Int)? in
          guard case .line(let id) = item else { return nil }
          return (id, index)
        }
        #expect(listedLines.map(\.0) == ["a", "b", "c", "d", "e", "p", "p1", "p2", "s"])
        #expect(read.count == listedLines.count)
        #expect(read.rows.map(\.id) == listedLines.map(\.0))
        for (row, line) in zip(read.rows, listedLines) {
          let laidOut = try #require(list.layoutAttributesForItem(at: IndexPath(item: line.1, section: 0))?.frame)
          #expect(row.minY == Double(laidOut.minY), "\(row.id)'s top")
          #expect(row.maxY == Double(laidOut.maxY), "\(row.id)'s bottom")
          #expect(!row.isHeld)
        }
        #expect(read.rows.map(\.depth) == [0, 0, 0, 0, 0, 0, 1, 1, 0])
        #expect(screen.controller.landingRowsRead == 1)
      }

      @Test func a_finger_on_a_line_s_upper_half_lands_before_it() throws {
        let screen = try showing()
        let cFrame = try frameOf(.line("c"), in: screen)
        let found = screen.controller.landingRows(holding: ["a"]).landing(atY: upperHalf(of: cFrame))
        #expect(
          found == Landing(target: MoveTarget(id: "c", place: .before), lineY: Double(cFrame.minY), depth: 0))
      }

      @Test func a_finger_on_a_line_s_lower_half_lands_after_it() throws {
        let screen = try showing()
        let cFrame = try frameOf(.line("c"), in: screen)
        let found = screen.controller.landingRows(holding: ["a"]).landing(atY: lowerHalf(of: cFrame))
        #expect(found == Landing(target: MoveTarget(id: "c", place: .after), lineY: Double(cFrame.maxY), depth: 0))
      }

      @Test func a_finger_below_a_parent_lands_before_its_first_child() throws {
        let screen = try showing()
        let parentFrame = try frameOf(.line("p"), in: screen)
        let childFrame = try frameOf(.line("p1"), in: screen)
        let found = screen.controller.landingRows(holding: ["a"]).landing(atY: lowerHalf(of: parentFrame))
        #expect(
          found == Landing(target: MoveTarget(id: "p1", place: .before), lineY: Double(childFrame.minY), depth: 1))
      }

      @Test func a_finger_on_a_synced_block_lands_beside_it() throws {
        let screen = try showing()
        let syncedFrame = try frameOf(.line("s"), in: screen)
        let read = screen.controller.landingRows(holding: ["a"])
        #expect(
          read.landing(atY: upperHalf(of: syncedFrame))
            == Landing(target: MoveTarget(id: "s", place: .before), lineY: Double(syncedFrame.minY), depth: 0))
        #expect(
          read.landing(atY: lowerHalf(of: syncedFrame))
            == Landing(target: MoveTarget(id: "s", place: .after), lineY: Double(syncedFrame.maxY), depth: 0))
      }

      @Test func a_finger_over_what_is_held_lands_nowhere() throws {
        let screen = try showing()
        let read = screen.controller.landingRows(holding: ["p"])
        #expect(read.rows.filter(\.isHeld).map(\.id) == ["p"], "the held block alone is marked, not its nested rows")
        for id in ["p", "p1", "p2"] {
          let heldFrame = try frameOf(.line(id), in: screen)
          #expect(read.landing(atY: upperHalf(of: heldFrame)) == nil, "over \(id)'s upper half")
          #expect(read.landing(atY: lowerHalf(of: heldFrame)) == nil, "over \(id)'s lower half")
        }
      }

      /// A page that (wrongly) holds `x` twice: `move` refuses a drop beside either, so neither row is a landing, and
      /// the drop line never promises one.
      @Test func a_line_whose_id_the_page_repeats_is_no_landing() throws {
        let screen = try Screen.editing([
          block("a", "bulletListItem", text: "First"), block("x", "bulletListItem", text: "Repeated once"),
          block("x", "bulletListItem", text: "Repeated twice"), block("c", "bulletListItem", text: "Last"),
        ])
        let listedLines = screen.controller.orderedItems.compactMap { item -> String? in
          guard case .line(let id) = item else { return nil }
          return id
        }
        #expect(listedLines == ["a", "x", "x#2", "c"], "the editor names the repeat x#2")
        let read = screen.controller.landingRows(holding: ["a"])
        #expect(read.rows.map(\.id) == ["a", "c"])
        for id in ["x", "x#2"] {
          let repeatedFrame = try frameOf(.line(id), in: screen)
          for y in [upperHalf(of: repeatedFrame), lowerHalf(of: repeatedFrame)] {
            let target = read.landing(atY: y)?.target.id
            #expect(target != "x" && target != "x#2", "over \(id) at \(y): \(String(describing: target))")
          }
        }
      }

      @Test func a_guest_row_is_no_landing() throws {
        let screen = try showing()
        screen.controller.setGuestRows([
          GuestRow(
            id: "g1", place: .after(lineID: "b"), kind: .line, words: "A guest after b", detail: "", spokenKind: "",
            actions: [])
        ])
        let guestFrame = try frameOf(.guest("g1"), in: screen)
        let cFrame = try frameOf(.line("c"), in: screen)
        let read = screen.controller.landingRows(holding: ["a"])
        #expect(!read.rows.contains { $0.id == "g1" })
        let beforeC = Landing(target: MoveTarget(id: "c", place: .before), lineY: Double(cFrame.minY), depth: 0)
        #expect(read.landing(atY: upperHalf(of: guestFrame)) == beforeC)
        #expect(read.landing(atY: lowerHalf(of: guestFrame)) == beforeC)
      }
    }
  }
#endif
