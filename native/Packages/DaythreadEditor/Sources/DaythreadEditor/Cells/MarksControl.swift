#if canImport(UIKit)
  import UIKit

  /// The repeat mark's control: clear, laid over the marks' label, which draws the mark. It takes no first
  /// responder, so the words keep the caret and the keyboard; its pressed look is the label's, drawn by the cell.
  final class MarksControl: UIControl {
    /// Told when the press begins and ends (touch up inside or outside, cancelled).
    var onHighlight: ((Bool) -> Void)?

    override var isHighlighted: Bool {
      didSet { if isHighlighted != oldValue { onHighlight?(isHighlighted) } }
    }

    override init(frame: CGRect) {
      super.init(frame: frame)
      MarksControl.makeQuiet(self)
      // UIKit sends a plain control no primary action for a touch (a button gets one): a touch that ends inside sends
      // it, once, so a tap reaches what VoiceOver's and the keyboard's activations reach. None for a touch that ends
      // outside or is cancelled. Its owner adds nothing else for `.touchUpInside` and clears its press's owner in the
      // primary action's own handler, so nothing depends on the order a control calls one event's actions in (seen to
      // be the order added, but not documented).
      addAction(
        UIAction { [weak self] _ in self?.sendActions(for: .primaryActionTriggered) }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Clear, and no element of its own: the cell's elements speak for it, framed on the part, not the touch area.
    static func makeQuiet(_ control: UIControl) {
      control.backgroundColor = .clear
      control.isAccessibilityElement = false
      control.translatesAutoresizingMaskIntoConstraints = true
      control.isHidden = true
    }
  }

  /// The `Blocked by` line's control: a button, or a pop-up of the blockers' lines. Made `.custom` with no title,
  /// image or background, so it draws nothing: the label under it draws the words.
  final class MarksButton: UIButton {
    var onHighlight: ((Bool) -> Void)?

    override var isHighlighted: Bool {
      didSet { if isHighlighted != oldValue { onHighlight?(isHighlighted) } }
    }

    /// Quiet from the start, as the repeat's control is: hidden until the cell places it over a line that opens.
    override init(frame: CGRect) {
      super.init(frame: frame)
      MarksControl.makeQuiet(self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// No focus while it is not placed: an unlabelled clear button.
    override var canBecomeFocused: Bool { !isHidden && super.canBecomeFocused }
  }
#endif
