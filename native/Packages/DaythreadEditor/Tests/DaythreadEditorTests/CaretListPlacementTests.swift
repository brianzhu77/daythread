import CoreGraphics
import Testing

@testable import DaythreadEditor

/// The web's `/` menu placement, ported: each case's numbers worked by hand from `suggestion-menu-placement.ts` and
/// `styles.css` (Ruling 1). Row height 44 and nine rows unless named: inputs, not the system's row height.
@Suite struct CaretListPlacementTests {
  /// A phone's visible bounds under its bar, the keyboard's top across them.
  private let phone = CGRect(x: 0, y: 100, width: 390, height: 744)
  private let phoneKeyboardTop: CGFloat = 508
  /// A wide window's.
  private let wide = CGRect(x: 0, y: 50, width: 1024, height: 718)
  private let wideKeyboardTop: CGFloat = 768

  private func placed(
    rows: Int = 9, rowHeight: CGFloat = 44, rowsHeight: CGFloat? = nil, accessibilitySizes: Bool = false,
    anchor: CGRect, bounds: CGRect, keyboardTop: CGFloat, rightToLeft: Bool = false
  ) -> CGRect {
    CaretListPlacement.frame(
      rows: rows, rowHeight: rowHeight, rowsHeight: rowsHeight, accessibilitySizes: accessibilitySizes,
      anchor: anchor, bounds: bounds, keyboardTop: keyboardTop, rightToLeft: rightToLeft)
  }

  /// At the largest sizes a title can wrap (`Numbered List` measured 155.33 tall where a one-line row is 93.33): the
  /// rows as laid out set the height, the cap of two and a half one-line rows still holds.
  @Test func rows_that_wrap_make_it_taller_under_the_same_cap() {
    let anchor = CGRect(x: 16, y: 200, width: 30, height: 22)
    let oneRow = placed(
      rows: 1, rowHeight: 93.33, rowsHeight: 155.33, accessibilitySizes: true, anchor: anchor, bounds: phone,
      keyboardTop: 844)
    #expect(oneRow == CGRect(x: 16, y: 232, width: 350, height: 155.33))
    // Nine rows, one of them wrapped: 8 × 93.33 + 155.33 = 902, held to the cap, min(380, 372) = 372.
    let nine = placed(
      rowHeight: 93.33, rowsHeight: 902, accessibilitySizes: true, anchor: anchor, bounds: phone, keyboardTop: 844)
    #expect(nine.height == 372)
  }

  // MARK: a phone's width

  @Test func below_the_slash() {
    let anchor = CGRect(x: 16, y: 200, width: 30, height: 22)
    // The cap is min(380, 744 / 2) = 372; the room below is 266, more than the 80 above.
    #expect(placed(anchor: anchor, bounds: phone, keyboardTop: phoneKeyboardTop) == CGRect(x: 16, y: 232, width: 280, height: 266))
  }

  @Test func above_it_near_the_keyboard() {
    let anchor = CGRect(x: 16, y: 450, width: 30, height: 22)
    #expect(placed(anchor: anchor, bounds: phone, keyboardTop: phoneKeyboardTop) == CGRect(x: 16, y: 110, width: 280, height: 330))
  }

  /// R21: 10 points kept from the right edge (390 - 10 - 280).
  @Test func shifted_inside_at_the_right_edge() {
    let anchor = CGRect(x: 300, y: 200, width: 30, height: 22)
    #expect(placed(anchor: anchor, bounds: phone, keyboardTop: phoneKeyboardTop).minX == 100)
  }

  @Test func a_narrow_screen_keeps_twenty_points_each_side() {
    let anchor = CGRect(x: 16, y: 200, width: 30, height: 22)
    let narrow = CGRect(x: 0, y: 100, width: 300, height: 744)
    #expect(placed(anchor: anchor, bounds: narrow, keyboardTop: phoneKeyboardTop).width == 260)
  }

  @Test func two_rows_are_two() {
    let anchor = CGRect(x: 16, y: 200, width: 30, height: 22)
    #expect(placed(rows: 2, anchor: anchor, bounds: phone, keyboardTop: phoneKeyboardTop).height == 88)
  }

  @Test func the_accessibility_sizes_hold_two_and_a_half_rows() {
    let anchor = CGRect(x: 16, y: 200, width: 30, height: 22)
    #expect(
      placed(rowHeight: 100, accessibilitySizes: true, anchor: anchor, bounds: phone, keyboardTop: phoneKeyboardTop)
        == CGRect(x: 16, y: 232, width: 350, height: 266))
    let noKeyboard = placed(rowHeight: 100, accessibilitySizes: true, anchor: anchor, bounds: phone, keyboardTop: 844)
    #expect(noKeyboard.height == 372)
    #expect(noKeyboard.height >= 250, "at least two and a half rows")
    #expect(noKeyboard.height <= phone.height / 2, "at most half the bounds")
  }

  // MARK: a wide window's width

  @Test func wide_below_the_slash() {
    let anchor = CGRect(x: 100, y: 200, width: 2, height: 22)
    #expect(placed(anchor: anchor, bounds: wide, keyboardTop: wideKeyboardTop) == CGRect(x: 100, y: 232, width: 280, height: 396))
  }

  @Test func wide_above_it_near_the_bottom() {
    let anchor = CGRect(x: 100, y: 600, width: 2, height: 22)
    #expect(placed(anchor: anchor, bounds: wide, keyboardTop: wideKeyboardTop) == CGRect(x: 100, y: 194, width: 280, height: 396))
  }

  /// R21: 1024 - 10 - 280.
  @Test func wide_shifted_inside() {
    let anchor = CGRect(x: 900, y: 200, width: 2, height: 22)
    #expect(placed(anchor: anchor, bounds: wide, keyboardTop: wideKeyboardTop).minX == 734)
  }

  @Test func right_to_left_ends_at_the_slash() {
    let anchor = CGRect(x: 500, y: 200, width: 2, height: 22)
    #expect(placed(anchor: anchor, bounds: wide, keyboardTop: wideKeyboardTop, rightToLeft: true).minX == 222)
  }

  @Test func a_docked_keyboard_leaves_it_below_with_less_room() {
    let anchor = CGRect(x: 100, y: 200, width: 2, height: 22)
    #expect(placed(anchor: anchor, bounds: wide, keyboardTop: 400) == CGRect(x: 100, y: 232, width: 280, height: 158))
  }

  @Test func wide_at_the_accessibility_sizes() {
    let anchor = CGRect(x: 100, y: 200, width: 2, height: 22)
    #expect(
      placed(rowHeight: 100, accessibilitySizes: true, anchor: anchor, bounds: wide, keyboardTop: wideKeyboardTop)
        == CGRect(x: 100, y: 232, width: 360, height: 420))
  }

  // MARK: R21, 10 points kept from the side edges

  /// The 360-wide panel at the largest sizes in a 402-point window (an iPhone 17), its `/` at 42: no longer flush with
  /// the right edge (42 to 402), 402 - 10 - 360 = 32.
  @Test func the_accessibility_panel_keeps_ten_from_the_right_edge() {
    let anchor = CGRect(x: 42, y: 200, width: 30, height: 22)
    let iPhone = CGRect(x: 0, y: 100, width: 402, height: 774)
    let frame = placed(rowHeight: 100, accessibilitySizes: true, anchor: anchor, bounds: iPhone, keyboardTop: 874)
    #expect(frame.width == 360)
    #expect(frame.minX == 32)
  }

  @Test func a_panel_that_fits_at_its_slash_is_not_moved() {
    let anchor = CGRect(x: 57, y: 200, width: 30, height: 22)
    let iPhone = CGRect(x: 0, y: 100, width: 402, height: 774)
    #expect(placed(anchor: anchor, bounds: iPhone, keyboardTop: 874).minX == 57)
    #expect(
      placed(anchor: CGRect(x: 300, y: 200, width: 2, height: 22), bounds: phone, keyboardTop: phoneKeyboardTop,
        rightToLeft: true).minX == 22, "right to left, ending at the slash: 302 - 280")
  }

  @Test func a_slash_near_the_left_edge_pulls_it_in_to_ten_and_no_further() {
    let anchor = CGRect(x: 4, y: 200, width: 2, height: 22)
    #expect(placed(anchor: anchor, bounds: phone, keyboardTop: phoneKeyboardTop).minX == 10)
    #expect(
      placed(anchor: anchor, bounds: phone, keyboardTop: phoneKeyboardTop, rightToLeft: true).minX == 10,
      "right to left: 6 - 280 held at 10")
    let offset = CGRect(x: 20, y: 100, width: 390, height: 744)
    #expect(
      placed(anchor: anchor.offsetBy(dx: 20, dy: 0), bounds: offset, keyboardTop: phoneKeyboardTop).minX == 30,
      "from the bounds' own left edge")
  }

  @Test func right_to_left_keeps_ten_from_the_right_edge() {
    let anchor = CGRect(x: 386, y: 200, width: 2, height: 22)
    #expect(placed(anchor: anchor, bounds: phone, keyboardTop: phoneKeyboardTop, rightToLeft: true).minX == 100)
  }

  // MARK: the rest

  @Test func an_ipad_in_portrait_takes_the_phone_s_figures() {
    let anchor = CGRect(x: 100, y: 200, width: 2, height: 22)
    let portrait = CGRect(x: 0, y: 50, width: 820, height: 1130)
    #expect(placed(anchor: anchor, bounds: portrait, keyboardTop: 1180) == CGRect(x: 100, y: 232, width: 280, height: 380))
  }

  // MARK: the accessibility sizes' own rules

  @Test func wide_at_the_accessibility_sizes_the_cap_grows_to_two_and_a_half_rows() {
    let anchor = CGRect(x: 100, y: 200, width: 2, height: 22)
    // max(420, 2.5 × 200) = 500, and no half-height limit from 900.
    #expect(
      placed(rowHeight: 200, accessibilitySizes: true, anchor: anchor, bounds: wide, keyboardTop: wideKeyboardTop)
        == CGRect(x: 100, y: 232, width: 360, height: 500))
  }

  @Test func on_the_phone_two_and_a_half_rows_still_stop_at_half_the_visible_height() {
    let anchor = CGRect(x: 16, y: 200, width: 30, height: 22)
    // max(372, 500) = 500, then at most 744 / 2 = 372; the room below is 602.
    #expect(
      placed(rowHeight: 200, accessibilitySizes: true, anchor: anchor, bounds: phone, keyboardTop: 844)
        == CGRect(x: 16, y: 232, width: 350, height: 372))
  }

  @Test func on_a_tall_phone_the_cap_grows_under_the_half() {
    let anchor = CGRect(x: 16, y: 100, width: 30, height: 22)
    let tall = CGRect(x: 0, y: 0, width: 390, height: 1000)
    // min(380, 500) = 380, max(380, 450) = 450, under the half of 500.
    #expect(
      placed(rowHeight: 180, accessibilitySizes: true, anchor: anchor, bounds: tall, keyboardTop: 1000)
        == CGRect(x: 16, y: 132, width: 350, height: 450))
  }

  @Test func nothing_is_taller_than_six_hundred() {
    let anchor = CGRect(x: 100, y: 100, width: 2, height: 22)
    let tallWide = CGRect(x: 0, y: 0, width: 1024, height: 1366)
    // max(420, 750) = 750, then MAX_HEIGHT 600; the room below is 1224.
    #expect(
      placed(rowHeight: 300, accessibilitySizes: true, anchor: anchor, bounds: tallWide, keyboardTop: 1366)
        == CGRect(x: 100, y: 132, width: 360, height: 600))
  }

  @Test func no_rows_no_frame() {
    let anchor = CGRect(x: 16, y: 200, width: 30, height: 22)
    #expect(placed(rows: 0, anchor: anchor, bounds: phone, keyboardTop: phoneKeyboardTop) == .zero)
  }
}
