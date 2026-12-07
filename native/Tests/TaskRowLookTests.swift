import CoreGraphics
import DaythreadCore
import Testing

@testable import DaythreadUI

/// How a Tasks row is drawn, read from its row and the screen's state with no window (§15.3).
@Suite struct TaskRowLookTests {
  private func drawn(
    _ row: TaskLists.Row, drawnDone: Bool = false, acting: Bool = false, actionsEnabled: Bool = true,
    keptBlockedLine: String? = nil, accessibilitySize: Bool = false, step: CGFloat = 44
  ) -> TaskRowLook {
    TaskRowLook(
      row: row, drawnDone: drawnDone, acting: acting, actionsEnabled: actionsEnabled,
      keptBlockedLine: keptBlockedLine, accessibilitySize: accessibilitySize, step: step)
  }

  @Test func the_words_ink() throws {
    let setAside = try TasksFixtures.listed("plants", in: try TasksFixtures.lists(.notToday))
    let open = try TasksFixtures.listed("read", in: try TasksFixtures.lists(.open))
    #expect(drawn(setAside).wordsInk == .secondary)
    #expect(drawn(open, acting: true).wordsInk == .tertiary)
    #expect(drawn(open, drawnDone: true).wordsInk == .tertiary)
    #expect(drawn(open, drawnDone: true).struck)
    #expect(drawn(open).wordsInk == .label)
    #expect(!drawn(open).struck)
    #expect(drawn(setAside, drawnDone: true).wordsInk == .tertiary)
  }

  @Test func the_repeat_mark_goes_when_drawn_done() throws {
    let bins = try TasksFixtures.listed("bins", in: try TasksFixtures.lists(.today))
    #expect(bins.repeatName == "Repeats every week")
    #expect(drawn(bins).showsRepeat)
    #expect(!drawn(bins, drawnDone: true).showsRepeat)
    // The repeat's name is the mark's own element (a button), no longer part of the words.
    #expect(drawn(bins).spoken == "Take out the bins")
    #expect(drawn(bins, drawnDone: true).spoken == "Take out the bins")
  }

  /// The mark's tap chooses the menu's `Repeat…` item (whatever its words now), enabled when the row's actions are.
  @Test func the_repeat_mark_chooses_the_menus_repeat_item() throws {
    let todayLists = try TasksFixtures.lists(.today)
    let bins = try TasksFixtures.listed("bins", in: todayLists)
    let binsChoice = try #require(drawn(bins).repeatItem(of: todayLists.menu(of: bins)))
    #expect(binsChoice.action == .editRepeat)
    #expect(binsChoice.title == "Repeat · Every week…")
    let keyed = try #require(todayLists.menus[bins.menuKey])
    #expect(drawn(bins).repeatItem(of: keyed) == nil, "the keyed menu holds no third group")

    #expect(drawn(bins).markEnabled)
    #expect(!drawn(bins, actionsEnabled: false).markEnabled, "held, or an action out")
    #expect(!drawn(bins, drawnDone: true, actionsEnabled: false).markEnabled)
  }

  /// Whenever a row draws its mark, its menu offers the item the mark chooses, in every list: a mark whose tap finds no
  /// `Repeat…` would do nothing, in silence (1e.3b adds `Blocked by…` to the same group).
  @Test func every_row_that_draws_its_mark_offers_the_item_it_chooses() throws {
    var marks = 0
    for view in TaskLists.View.allCases {
      let viewLists = try TasksFixtures.lists(view)
      for row in viewLists.sections.flatMap(\.rows) where drawn(row).showsRepeat {
        marks += 1
        #expect(
          drawn(row).repeatItem(of: viewLists.menu(of: row))?.action == .editRepeat, "\(view): \(row.taskId)")
      }
    }
    #expect(marks > 0, "no row of the fixtures repeats: the check would not tell")
  }

  /// The mark's target: the glyph with `moreInset` each side (D46), not widened to 44 as `⋯`'s is.
  @Test func the_repeat_marks_target_is_its_glyph_and_eight_points_each_side() {
    #expect(TaskRowLook.repeatMarkWidth(glyph: 17) == 33)
    #expect(TaskRowLook.repeatMarkWidth(glyph: 40) == 56)
  }

  @Test func the_tag_goes_under_the_words_only_at_the_accessibility_sizes() throws {
    let bank = try TasksFixtures.listed("bank", in: try TasksFixtures.lists(.today))
    #expect(!drawn(bank).tagUnderWords)
    #expect(drawn(bank, accessibilitySize: true).tagUnderWords)
  }

  @Test func the_padding_is_depth_times_the_step() throws {
    let todayLists = try TasksFixtures.lists(.today, in: try TasksFixtures.workspace(grandchild: true))
    let cream = try TasksFixtures.listed("cream", in: todayLists)
    #expect(cream.depth == 2)
    #expect(drawn(cream, step: 44).leadingPadding == 88)
    #expect(drawn(try TasksFixtures.listed("pack", in: todayLists), step: 61).leadingPadding == 0)
  }

  /// From the accessibility sizes a level is the day page editor's fixed 20 points, depth not capped: the circle's
  /// width there would leave the words a few letters a line. The circle's target keeps the step; VoiceOver's words do
  /// not change.
  @Test func at_the_accessibility_sizes_a_level_is_twenty_points() throws {
    let todayLists = try TasksFixtures.lists(.today, in: try TasksFixtures.workspace(grandchild: true))
    let cream = try TasksFixtures.listed("cream", in: todayLists)
    let sun = try TasksFixtures.listed("sun", in: todayLists)
    let pack = try TasksFixtures.listed("pack", in: todayLists)
    #expect(TaskRowLook.accessibilityLevel == 20)
    #expect(drawn(cream, accessibilitySize: true, step: 77).leadingPadding == 40)
    #expect(drawn(sun, accessibilitySize: true, step: 77).leadingPadding == 20)
    #expect(drawn(pack, accessibilitySize: true, step: 77).leadingPadding == 0)
    #expect(drawn(cream, accessibilitySize: true, step: 77).step == 77)
    #expect(drawn(cream, step: 44).leadingPadding == 88)
    #expect(drawn(cream, accessibilitySize: true).spoken == drawn(cream).spoken)
  }

  /// `⋯`'s target: the glyph with 8 points each side, never under 44, so the words keep 8 points before its ink.
  @Test func the_more_target_keeps_eight_points_each_side_of_its_glyph() {
    #expect(TaskRowLook.moreInset == 8)
    #expect(TaskRowLook.moreWidth(glyph: 18) == 44)
    #expect(TaskRowLook.moreWidth(glyph: 28) == 44)
    #expect(TaskRowLook.moreWidth(glyph: 60) == 76)
  }

  @Test func the_step_is_the_circles_target() {
    #expect(TaskRowLook.step(circleWidth: 20) == 44)
    #expect(TaskRowLook.step(circleWidth: 61) == 61)
  }

  @Test func custom_actions_follow_the_menu() throws {
    let todayLists = try TasksFixtures.lists(.today)
    let pack = try TasksFixtures.listed("pack", in: todayLists)
    let packMenu = try #require(todayLists.menus[pack.menuKey])
    #expect(
      drawn(pack).customActions(of: packMenu).map(\.title) == [
        "Not today", "Tomorrow · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…",
      ])
    #expect(drawn(pack, actionsEnabled: false).customActions(of: packMenu).isEmpty)
  }

  @Test func the_circle_says_done_or_not_done() throws {
    let pack = try TasksFixtures.listed("pack", in: try TasksFixtures.lists(.today))
    #expect(drawn(pack).circleValue == "not done")
    #expect(drawn(pack).circleSymbol == "circle")
    #expect(drawn(pack, drawnDone: true).circleValue == "done")
    #expect(drawn(pack, drawnDone: true).circleSymbol == "checkmark.circle.fill")
  }

  @Test func a_passed_tag_is_red() throws {
    let passed = try TasksFixtures.lists(
      .open, in: try TasksFixtures.workspace(changing: ["bank": ["deadlineOn": .string("2026-11-24")]]))
    let wasDue = try TasksFixtures.listed("bank", in: passed)
    #expect(wasDue.tag == "Was due Tue")
    #expect(drawn(wasDue).tagIsRed)
    let open = try TasksFixtures.lists(.open)
    #expect(!drawn(try TasksFixtures.listed("bank", in: open)).tagIsRed)
    let untagged = try TasksFixtures.listed("pack", in: open)
    #expect(drawn(untagged).tag == nil)
    #expect(!drawn(untagged).tagIsRed)
  }

  @Test func not_today_follows_the_label_in_upcoming_only() throws {
    let upcoming = try TasksFixtures.lists(.upcoming)
    #expect(drawn(try TasksFixtures.listed("plants", in: upcoming)).showsNotTodayMark)
    #expect(!drawn(try TasksFixtures.listed("plants", in: try TasksFixtures.lists(.notToday))).showsNotTodayMark)
    #expect(!drawn(try TasksFixtures.listed("flights", in: upcoming)).showsNotTodayMark)
  }

  @Test func the_parent_line() throws {
    let open = try TasksFixtures.lists(.open)
    let boxes = try TasksFixtures.listed("boxes", in: open)
    #expect(boxes.parentWords == "Clean the garage")
    #expect(drawn(boxes).parentLine == "↳ Clean the garage")
    #expect(drawn(try TasksFixtures.listed("read", in: open)).parentLine == nil)
  }

  @Test func the_blocked_line() throws {
    let open = try TasksFixtures.lists(.open)
    let paint = try TasksFixtures.listed("paint", in: open)
    #expect(drawn(paint).blockedControl == .words("Blocked by Buy paint"))
    #expect(drawn(paint, keptBlockedLine: "Blocked by Buy paint").blockedControl == .words("Blocked by Buy paint"))
    let bike = try TasksFixtures.listed("bike", in: open)
    #expect(drawn(bike, keptBlockedLine: "Blocked by Pack the bag").blockedControl == .kept("Blocked by Pack the bag"))
    #expect(drawn(bike).blockedControl == .noLine)
  }

  /// One blocker whose line is on a live day page: a button opening it; several: a menu of their titles in link order,
  /// one whose line is on no day page disabled (nil); one that cannot open: words; a kept empty line: no control.
  @Test func the_blocked_line_is_a_button_a_menu_or_words() throws {
    let world = try TasksFixtures.linkedWorkspace()
    let todayLists = try TasksFixtures.lists(.today, in: world)
    let openLists = try TasksFixtures.lists(.open, in: world)
    let bank = try TasksFixtures.listed("bank", in: todayLists)
    #expect(
      drawn(bank).blockedControl
        == .one("Blocked by Book the flights", day: LocalDate("2026-11-27")!, blockId: "row-flights"))
    let bike = try TasksFixtures.listed("bike", in: openLists)
    #expect(
      drawn(bike).blockedControl
        == .several(
          "Blocked by 2",
          items: [
            BlockedControl.Item(
              title: "Pack the bag", opens: BlockedControl.Opens(day: LocalDate("2026-11-26")!, blockId: "row-pack")),
            BlockedControl.Item(title: "Buy paint", opens: nil),
          ]))
    let paint = try TasksFixtures.listed("paint", in: openLists)
    #expect(drawn(paint).blockedControl == .words("Blocked by Buy paint"))
    let pack = try TasksFixtures.listed("pack", in: todayLists)
    #expect(drawn(pack, keptBlockedLine: "Blocked by 2").blockedControl == .kept("Blocked by 2"))
    #expect(drawn(pack).blockedControl == .noLine)
    // Ids are compared by code units: a block id canonically equal to `row-flights`'s but not the same is another.
    #expect(
      BlockedControl.one("x", day: TasksFixtures.today, blockId: "caf\u{E9}")
        != BlockedControl.one("x", day: TasksFixtures.today, blockId: "cafe\u{301}"))
  }
}
