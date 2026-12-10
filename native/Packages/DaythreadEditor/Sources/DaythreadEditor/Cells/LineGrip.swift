#if canImport(UIKit)
  import UIKit

  /// The caret's line's handle (the web's `editor-touch-handle`, `page-editor.tsx`): 28 by 44, the system's
  /// `line.3.horizontal` in `.secondaryLabel`, with no backing (clear, as the web's while a line holds the caret). The
  /// list's own drag lifts the line from a press on it (`heldForLift`); it has no target and no action, so a tap does
  /// nothing (Question 8). A `UIControl`, so `LineBlockCell.hitTest` leaves it its touch.
  final class LineGrip: UIControl {
    static let size = CGSize(width: 28, height: 44)

    /// The symbol, at its default size whatever the text size: the control's size is fixed, as the web's.
    let glyph = UIImageView(image: UIImage(systemName: "line.3.horizontal"))

    override init(frame: CGRect) {
      super.init(frame: frame)
      glyph.tintColor = .secondaryLabel
      glyph.contentMode = .center
      addSubview(glyph)
      isAccessibilityElement = true
      accessibilityLabel = "Drag current section or block"
      accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
      super.layoutSubviews()
      glyph.frame = bounds
    }
  }
#endif
