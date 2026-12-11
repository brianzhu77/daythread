import CoreGraphics

/// The web's `/` menu placement (`suggestion-menu-placement.ts`) and sizes (`styles.css:217`, `:232-236`), ported
/// (Ruling 1, Correction 15).
enum CaretListPlacement {
  /// The web's phone layout below this width (`@media (max-width: 899px)`).
  static let wideFrom: CGFloat = 900
  static let width: CGFloat = 280
  static let widthAtAccessibilitySizes: CGFloat = 360
  /// `calc(100vw - 40px)`.
  static let sideRoom: CGFloat = 40
  /// `max-height: min(380px, 50vh)` under 900; `420px` from it.
  static let phoneMaxHeight: CGFloat = 380
  static let wideMaxHeight: CGFloat = 420
  static let rowsAtAccessibilitySizes: CGFloat = 2.5
  /// `OFFSET`, `PADDING`, `MIN_HEIGHT`, `MAX_HEIGHT`.
  static let offset: CGFloat = 10
  static let padding: CGFloat = 10
  static let roomWanted: CGFloat = 300
  static let maxHeight: CGFloat = 600

  /// The panel's frame in the visible bounds' coordinates. `anchor` is the union of the line's rects from the `/` to
  /// the caret; `bounds` the visible bounds (Ruling 11); `keyboardTop` the keyboard guide's top in the same coordinates.
  static func frame(
    rows: Int, rowHeight: CGFloat, accessibilitySizes: Bool, anchor: CGRect, bounds: CGRect, keyboardTop: CGFloat,
    rightToLeft: Bool
  ) -> CGRect {
    guard rows > 0 else { return .zero }
    let wide = bounds.width >= wideFrom
    let panelWidth = min(accessibilitySizes ? widthAtAccessibilitySizes : width, bounds.width - sideRoom)
    let half = bounds.height / 2
    var cap = wide ? wideMaxHeight : min(phoneMaxHeight, half)
    if accessibilitySizes {
      // The web has no accessibility sizes: two and a half rows at least, so the list still reads as one that
      // scrolls, but on a phone never more than its half of the screen.
      cap = max(cap, rowsAtAccessibilitySizes * rowHeight)
      if !wide { cap = min(cap, half) }
    }
    let wanted = min(CGFloat(rows) * rowHeight, cap, maxHeight)
    // `placeBelowUnlessCramped`: below the trigger unless the room there is under MIN_HEIGHT and there is more above;
    // the keyboard's top bounds the room below as the web's `bottomRoom` does.
    let below = anchor.maxY + offset
    let roomBelow = min(bounds.maxY, keyboardTop) - padding - below
    let roomAbove = anchor.minY - offset - (bounds.minY + padding)
    let height: CGFloat
    let y: CGFloat
    if roomBelow < roomWanted, roomAbove > roomBelow {
      height = min(wanted, max(0, roomAbove))
      y = anchor.minY - offset - height
    } else {
      height = min(wanted, max(0, roomBelow))
      y = below
    }
    // `bottom-start` (`top-start`), then `shift()` with no padding: kept inside the bounds across.
    let start = rightToLeft ? anchor.maxX - panelWidth : anchor.minX
    let x = min(max(start, bounds.minX), bounds.maxX - panelWidth)
    return CGRect(x: x, y: y, width: panelWidth, height: height)
  }
}
