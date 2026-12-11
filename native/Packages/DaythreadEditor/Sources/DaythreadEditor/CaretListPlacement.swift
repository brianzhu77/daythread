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
  /// Kept from the bounds' left and right edges whenever the panel fits (R21).
  static let sideMargin: CGFloat = 10

  /// The panel's width in `bounds` (the visible bounds).
  static func panelWidth(accessibilitySizes: Bool, in bounds: CGRect) -> CGFloat {
    min(accessibilitySizes ? widthAtAccessibilitySizes : width, bounds.width - sideRoom)
  }

  /// The panel's frame in the visible bounds' coordinates. `anchor` is the union of the line's rects from the `/` to
  /// the caret; `bounds` the visible bounds (Ruling 11); `keyboardTop` the keyboard guide's top in the same coordinates.
  /// `rowHeight` is one row of one line, the caps' unit; `rowsHeight` the rows as laid out at the panel's width (a title
  /// that wraps makes its row taller), `rows × rowHeight` when not given.
  static func frame(
    rows: Int, rowHeight: CGFloat, rowsHeight: CGFloat? = nil, accessibilitySizes: Bool, anchor: CGRect,
    bounds: CGRect, keyboardTop: CGFloat, rightToLeft: Bool
  ) -> CGRect {
    guard rows > 0 else { return .zero }
    let wide = bounds.width >= wideFrom
    let panelWidth = panelWidth(accessibilitySizes: accessibilitySizes, in: bounds)
    let half = bounds.height / 2
    var cap = wide ? wideMaxHeight : min(phoneMaxHeight, half)
    if accessibilitySizes {
      // The web has no accessibility sizes: two and a half rows at least, so the list still reads as one that
      // scrolls, but on a phone never more than its half of the screen.
      cap = max(cap, rowsAtAccessibilitySizes * rowHeight)
      if !wide { cap = min(cap, half) }
    }
    let wanted = min(rowsHeight ?? CGFloat(rows) * rowHeight, cap, maxHeight)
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
    // `bottom-start` (`top-start`), then shifted inside the bounds keeping `sideMargin` from either edge (R21, over the
    // web's `shift()` with no padding); a panel too wide for that is centred. `panelWidth` leaves 20 each side, so the
    // centring is a guard only.
    let start = rightToLeft ? anchor.maxX - panelWidth : anchor.minX
    let x: CGFloat
    if panelWidth <= bounds.width - 2 * sideMargin {
      x = min(max(start, bounds.minX + sideMargin), bounds.maxX - sideMargin - panelWidth)
    } else {
      x = bounds.midX - panelWidth / 2
    }
    return CGRect(x: x, y: y, width: panelWidth, height: height)
  }
}
