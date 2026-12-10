#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// The chip `Call ` holds: tomorrow at 3 PM on the page of 2026-11-26.
  private let tomorrowAtThree: JSONValue = .object([
    "type": .string("dateMention"),
    "props": .object(["eventId": .string("e"), "date": .string("2026-11-27"), "time": .string("15:00")]),
  ])

  extension OnScreen {
    /// VoiceOver reads each chip as its label, read against the list's today; a new day relabels exactly the rows
    /// whose labels changed (Review Focus 5).
    @MainActor
    @Suite struct ChipRelabelTests {
      private let today = "2026-11-26"

      private func callRow(_ id: String = "a") -> Block {
        Block(id: id, type: "paragraph", content: .array([run("Call "), tomorrowAtThree]))
      }

      /// The faces of the chips in the words a row's cell was last given.
      private func faces(_ screen: Screen, _ item: Int) throws -> [ChipFace] {
        let rowCell = try #require(try screen.cell(item) as? LineBlockCell)
        return rowCell.words.runs.compactMap { $0.attributes[InlineDateChip.self] }
      }

      @Test func a_new_day_relabels_tomorrow_s_chip() throws {
        let screen = try Screen.editing([callRow(), block("b", "paragraph", text: "plain")], today: today)
        let callLine = try screen.line(0)
        #expect(callLine.accessibilityValue == "Call Tomorrow · 3 PM")

        screen.controller.today = LocalDate("2026-11-27")
        _ = screen.list

        #expect(screen.controller.redrawnRows == ["a"])
        #expect(try screen.line(0).accessibilityValue == "Call Today · 3 PM")
        #expect(try screen.line(1).accessibilityValue == "plain")
      }

      @Test func a_chip_in_the_row_being_composed_is_relabelled_when_it_ends() throws {
        let screen = try Screen.editing([callRow(), block("b", "paragraph", text: "plain")], today: today)
        let callLine = try screen.focus(0)
        callLine.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        #expect(screen.controller.isComposing)

        screen.controller.today = LocalDate("2026-11-27")
        _ = screen.list
        #expect(callLine.accessibilityValue?.contains("Tomorrow") == true)

        callLine.unmarkText()
        #expect(screen.wait { callLine.accessibilityValue?.contains("Today") == true })
        #expect(callLine.accessibilityValue == "Call Today · 3 PMni")
        let firstWords = try #require(try screen.words().first)
        #expect(firstWords.hasSuffix("ni"))
        #expect(try faces(screen, 0).map(\.label) == ["Today · 3 PM"])
      }

      /// The pill follows the words: still `Tomorrow` while he composes, then drawn with `Today` once the composition
      /// ends, though the redraw that follows finds the row's words already its own (Task 4's relabel through `typed`).
      @Test func the_pill_of_the_row_being_composed_takes_its_new_label_when_it_ends() throws {
        let screen = try Screen.editing([callRow(), block("b", "paragraph", text: "plain")], today: today)
        let callLine = try screen.focus(0)
        let font = try #require(callLine.attributedText.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let tomorrowWidth = expectedPillWidth("Tomorrow · 3 PM", font: font)
        let todayWidth = expectedPillWidth("Today · 3 PM", font: font)
        callLine.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        #expect(screen.controller.isComposing)

        screen.controller.today = LocalDate("2026-11-27")
        _ = screen.list
        #expect(abs(drawnPillWidth(in: callLine) - tomorrowWidth) <= 1, "still Tomorrow while he composes")

        callLine.unmarkText()
        #expect(screen.wait { callLine.accessibilityValue?.contains("Today") == true })
        let relabelled = screen.wait { abs(drawnPillWidth(in: callLine) - todayWidth) <= 1 }
        #expect(relabelled, "the pill is \(drawnPillWidth(in: callLine)) wide, Today's \(todayWidth)")
        #expect(callLine.text.hasSuffix("ni"))
      }

      /// A2: the composition that ends on the new day replaced one of two chips, so the line's chips are fewer in the
      /// same read in which the survivor's label changed: its pill is still drawn again, with `Today`.
      @Test func a_relabel_is_drawn_when_the_composition_also_removed_a_chip() throws {
        let monday: JSONValue = .object([
          "type": .string("dateMention"),
          "props": .object(["eventId": .string("m"), "date": .string("2026-11-30")]),
        ])
        let twoChips = Block(id: "a", type: "paragraph", content: .array([run("Call "), tomorrowAtThree, run(" "), monday]))
        let screen = try Screen.editing([twoChips, block("b", "paragraph", text: "plain")], today: today)
        let callLine = try screen.focus(0)
        let font = try #require(callLine.attributedText.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let todayWidth = expectedPillWidth("Today · 3 PM", font: font)
        #expect(try faces(screen, 0).count == 2)
        // Monday's chip selected; the composition replaces it.
        callLine.selectedRange = NSRange(location: 7, length: 1)
        callLine.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        #expect(screen.controller.isComposing)

        screen.controller.today = LocalDate("2026-11-27")
        _ = screen.list
        callLine.unmarkText()

        #expect(screen.wait { callLine.accessibilityValue == "Call Today · 3 PM ni" })
        #expect(try faces(screen, 0).map(\.label) == ["Today · 3 PM"])
        let relabelled = screen.wait { abs(drawnPillWidth(in: callLine) - todayWidth) <= 1 }
        #expect(relabelled, "the pill is \(drawnPillWidth(in: callLine)) wide, Today's \(todayWidth)")
      }

      @Test func the_circle_reads_the_chip_as_its_label() throws {
        let todoRow = Block(
          id: "t", type: "task", props: ["taskId": .string("k-t")], content: .array([run("Call "), tomorrowAtThree]))
        let screen = try Screen.editing([todoRow], tasks: [taskJSON("k-t", status: "open")], today: today)
        let todoCell = try #require(try screen.cell(0) as? TodoBlockCell)
        #expect(todoCell.circle.accessibilityLabel == "Complete Call Tomorrow · 3 PM")
      }

      @Test func typing_beside_a_chip_keeps_its_face() throws {
        let screen = try Screen.editing([callRow()], today: today)
        let before = try faces(screen, 0)
        let callLine = try screen.focus(0)
        callLine.insertText("x")

        let items = InlineContent(try screen.blocks()[0].content).items
        let chips = items.compactMap { item -> DateMention? in
          if case .token(let value) = item { DateMention(value) } else { nil }
        }
        #expect(chips.map(\.date) == [LocalDate("2026-11-27")!])
        #expect(chips.map(\.time) == ["15:00"])
        #expect(before.count == 1)
        #expect(try faces(screen, 0) == before)
        #expect(callLine.accessibilityValue == "Call Tomorrow · 3 PMx")
      }

      @Test func without_a_today_a_chip_reads_as_its_stored_words() throws {
        let screen = try Screen.editing([callRow()], today: today)
        screen.controller.today = nil
        _ = screen.list
        #expect(try screen.line(0).accessibilityValue == "Call @Nov 27 3pm")
      }
    }
  }
#endif
