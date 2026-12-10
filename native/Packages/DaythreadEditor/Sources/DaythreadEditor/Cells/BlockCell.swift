#if canImport(UIKit)
  import UIKit

  /// What every block cell shares: how far its row is moved in by its depth. Cells take their depth only
  /// through `setDepth`, so no kind of row can forget the indent.
  class BlockCell: UICollectionViewListCell {
    /// How far the row is moved in, in points.
    final var indentation: CGFloat { CGFloat(indentationLevel) * indentationWidth }

    final func setDepth(_ depth: Int) {
      indentationLevel = depth
      indentationWidth = DocumentViewController.indentationWidth
      indentationDidChange()
    }

    /// A cell that places a view of its own (not part of its content configuration) moves it here.
    func indentationDidChange() {}

    /// The alpha the row is drawn with while it moves with a held line (a drag is out), or nil for the list's own.
    final var heldAlpha: CGFloat? {
      didSet { alpha = heldAlpha ?? 1 }
    }

    /// The list sets a cell's alpha from its layout attributes each time it applies them (a new width, a row measured
    /// as the autoscroll brings it on, an animated snapshot's layout), with no `willDisplay` after: measured, a held
    /// row came back at 1. So the held alpha is applied again here.
    override func apply(_ layoutAttributes: UICollectionViewLayoutAttributes) {
      super.apply(layoutAttributes)
      if let heldAlpha { alpha = heldAlpha }
    }
  }

  /// How a line's words are set: the system text style, and what the row's kind adds to it.
  struct LineLook: Equatable {
    var textStyle: UIFont.TextStyle
    var bold = false
    var color: UIColor = .label
    var struckThrough = false
  }

  /// A row whose words are a text view: a paragraph, heading, list item, quote or to-do.
  ///
  /// The row is still laid out by the system's list content view, from a label that holds the same words in no colour
  /// (`InlineTextStorage.measure`): it sizes the row, places the bullet, number or circle in its image slot and keeps
  /// the margins, indent and safe area as before. The text view lies over that label, on the cell (a view inside the
  /// list's content view gets no touches), and draws the words and the caret.
  class LineBlockCell: BlockCell {
    let line = LineTextView()
    /// The row's words as last configured or typed.
    private(set) var words = AttributedString()
    /// The faces of the chips in `words`, to tell a relabel from a keystroke (`wordsWereTyped`).
    private var faces: [ChipFace] = []
    private var look = LineLook(textStyle: .body)

    /// What the text view was last given, so a configure that changes nothing leaves the words, the caret and the
    /// selection alone.
    private struct Shown: Equatable {
      var words: AttributedString
      var look: LineLook
      var contentSize: UIContentSizeCategory
      var appearance: UIUserInterfaceStyle
      /// What else changes a pill's picture (`TokenImages`' key).
      var contrast: UIAccessibilityContrast
      var direction: UIUserInterfaceLayoutDirection
      /// The widest a chip may be drawn: the line's width when the words hold a chip, else 0.
      var tokenWidth: CGFloat
    }
    private var shown: Shown?
    private var lineHeight: CGFloat = 0
    private var wordConstraints: [NSLayoutConstraint] = []
    private weak var wordGuide: UILayoutGuide?

    /// The handle the caret's line lifts from (Correction 2): over the row at its trailing edge, centred on the words'
    /// first line, taking no room from them (it lies over a full line's last points, as the web's does). Made, hidden,
    /// when first asked for: a row the caret never enters holds no grip (nor another image view among its subviews).
    private(set) lazy var grip: LineGrip = {
      let made = LineGrip()
      made.isHidden = true
      addSubview(made)
      return made
    }()

    /// Shown while the row's line holds the caret and lines drag; set from `LineInput`. Its change only hides or shows
    /// the grip and asks for a layout, where the grip is placed: never `setNeedsUpdateConfiguration`, no constraint, no
    /// margin, so the words neither move nor rewrap.
    var gripShown = false {
      didSet {
        guard gripShown != oldValue else { return }
        grip.isHidden = !gripShown
        gripPlacedFor = nil
        setNeedsLayout()
      }
    }

    override init(frame: CGRect) {
      super.init(frame: frame)
      line.translatesAutoresizingMaskIntoConstraints = false
      addSubview(line)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Sets the row's words and whether they can be typed into. `delegate` hears what is typed.
    final func setWords(
      _ words: AttributedString, look: LineLook, editable: Bool, rowID: String, delegate: LineTextViewDelegate?
    ) {
      if let bound = line.rowID, bound != rowID { releaseLine() }
      self.words = words
      self.look = look
      line.rowID = rowID
      line.delegate = delegate
      line.isEditable = editable
      line.isSelectable = editable
      // A page that is only shown is drawn as before: its words take no touch, and the row gets it.
      line.isUserInteractionEnabled = editable
      (line.words, faces) = InlineAttributedText.reading(words)
      showChipDays()
      wordsDidChange()
      setNeedsUpdateConfiguration()
    }

    /// Draws the same words with another look (a row dimmed while an action is out), keeping the caret and the
    /// selection; never over marked text (`applyWords`).
    final func setLook(_ look: LineLook) {
      guard look != self.look else { return }
      self.look = look
      setNeedsUpdateConfiguration()
    }

    /// The words he typed are on screen already: they become the row's without being drawn again, unless their chips
    /// read otherwise now (a composition that ended on a new day relabels them through here, and the redraw after it
    /// finds these words already the row's): then the pills are drawn again (`applyWords`), the caret kept. Told by a
    /// face now in the line that was not among the faces before, whatever their count: the same read may also remove a
    /// chip. A chip deleted leaves only faces it had, which the text view already shows.
    final func wordsWereTyped(_ words: AttributedString) {
      self.words = words
      let read = InlineAttributedText.reading(words)
      let facesChanged = read.faces != faces
      if facesChanged, read.faces.contains(where: { !faces.contains($0) }) {
        setNeedsUpdateConfiguration()
      } else {
        shown?.words = words
      }
      faces = read.faces
      if facesChanged { showChipDays() }
      line.words = read.spoken
      line.syncedText = line.text
      wordsDidChange()
    }

    /// Draws `words` into the text view whatever it shows now: it showed words the page no longer holds.
    final func redrawWords(_ words: AttributedString) {
      self.words = words
      shown = nil
      (line.words, faces) = InlineAttributedText.reading(words)
      showChipDays()
      wordsDidChange()
      updateConfiguration(using: configurationState)
    }

    /// The line's chip days from `faces`, given to it only when they changed: its VoiceOver actions are made again then.
    private func showChipDays() {
      let days = InlineAttributedText.chipDays(faces)
      if days != line.chipDays { line.chipDays = days }
    }

    /// The line is about to speak for another row, or for none: whatever it holds is read into the row it belongs to
    /// first (its resign commits marked text, as the keyboard goes, so nothing takes the keyboard back for it), nothing
    /// deferred is applied to it later, and it gives up the keyboard.
    final func releaseLine() {
      line.cancelPendingReplacement()
      guard line.isFirstResponder else { return }
      line.isBeingReleased = true
      line.resignFirstResponder()
      line.isBeingReleased = false
    }

    override func prepareForReuse() {
      releaseLine()
      gripShown = false
      super.prepareForReuse()
    }

    /// The text view's text changed, typed or composed: the label follows it, and the list is told the row's
    /// height changed when it did. The cell is not reconfigured and the list does not rebuild it, so the keyboard and
    /// the caret stay.
    final func lineTextDidChange() {
      updateConfiguration(using: configurationState)
      let height = fittedLineHeight()
      if abs(height - lineHeight) > 0.5 {
        lineHeight = height
        invalidateRowHeight()
      }
    }

    /// Sizes the row again in place. The cell's own self-sizing invalidation (`invalidateIntrinsicContentSize`) is
    /// not enough: after words set in a fallback font (Chinese, emoji) the list kept the row at a height measured
    /// before (seen on the simulator), where an invalidation of this one item measures it afresh.
    private func invalidateRowHeight() {
      invalidateIntrinsicContentSize()
      guard let list = superview as? UICollectionView, let indexPath = list.indexPath(for: self) else { return }
      let context = UICollectionViewLayoutInvalidationContext()
      context.invalidateItems(at: [indexPath])
      list.collectionViewLayout.invalidateLayout(with: context)
    }

    /// The attributes typing at a place in the line takes: those `probe` (the words with a character typed there)
    /// is drawn with at `offset`.
    final func typingAttributes(for probe: AttributedString, at offset: Int) -> [NSAttributedString.Key: Any]? {
      // No token is drawn: what is read here is the attributes of a character typed beside them (M6).
      let drawn = display(probe, traits: traitCollection, drawsTokens: false)
      guard offset < drawn.length else { return nil }
      var attributes = drawn.attributes(at: offset, effectiveRange: nil)
      // A typed character is words, never part of a chip.
      attributes[.attachment] = nil
      attributes[InlineTextStorage.tokenWords] = nil
      attributes[InlineTextStorage.chipDate] = nil
      return attributes
    }

    /// How far below the text view's top the middle of its first line lies: half the line's font's height, as the text
    /// view lays a line out without the font's leading (`LineTextView`), words in a fallback font (Chinese, emoji)
    /// included (measured on the simulator). Only a chip (an attachment drawn from words that may fall back, a page
    /// titled in Chinese) can make the line taller: then the first line is read as the text view lays it out. Reading
    /// the layout on every keystroke cost close to a millisecond in `TypingFeelTests`, so plain words never do.
    final func firstLineMidline(traits: UITraitCollection) -> CGFloat {
      // The storage itself: `attributedText` would copy the whole line on every keystroke.
      let text = line.textStorage
      if text.containsAttachments(in: NSRange(location: 0, length: text.length)), let manager = line.textLayoutManager {
        var midline: CGFloat?
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) {
          fragment in
          if let first = fragment.textLineFragments.first {
            midline = fragment.layoutFragmentFrame.minY + first.typographicBounds.midY
          }
          return false
        }
        if let midline, midline > 0 { return midline }
      }
      guard let font = baseAttributes(traits: traits)[.font] as? UIFont else { return 0 }
      return (font.ascender - font.descender) / 2
    }

    /// For a subclass: the circle's name, say, which is made from the words.
    func wordsDidChange() {}

    /// Called by a subclass's `updateConfiguration` on its content: the text view is given the words when they or how
    /// they look changed (never while it holds marked text), and the content is given the label that lays them out.
    final func applyWords(to content: inout UIListContentConfiguration, traits: UITraitCollection) {
      let next = Shown(
        words: words, look: look, contentSize: traits.preferredContentSizeCategory,
        appearance: traits.userInterfaceStyle, contrast: traits.accessibilityContrast,
        direction: effectiveUserInterfaceLayoutDirection, tokenWidth: tokenWidth)
      if next != shown, line.markedTextRange == nil {
        let widest = tokenWidth > 0 ? tokenWidth : .greatestFiniteMagnitude
        let drawn = display(words, traits: traits, maxTokenWidth: widest)
        line.show(drawn)
        // Until the screen sets them from the run at the caret, typing looks like the line's last words. A pill's
        // character is not struck (its image strikes its label): typing after one reads the words undrawn.
        var typing = drawn.length > 0 ? drawn.attributes(at: drawn.length - 1, effectiveRange: nil) : [:]
        if typing[.attachment] != nil {
          let undrawn = display(words, traits: traits, drawsTokens: false)
          typing = undrawn.attributes(at: undrawn.length - 1, effectiveRange: nil)
        }
        typing[.attachment] = nil
        typing[InlineTextStorage.tokenWords] = nil
        typing[InlineTextStorage.chipDate] = nil
        line.typingAttributes = typing.isEmpty ? baseAttributes(traits: traits) : typing
        shown = next
      }
      content.attributedText = InlineTextStorage.measure(
        line.attributedText, typing: baseAttributes(traits: traits), traits: traits)
      content.textProperties.adjustsFontForContentSizeCategory = false
    }

    /// Called by a subclass once its content configuration is set: the text view lies over the label's frame, across
    /// to the content's trailing margin, so it wraps where the label does. Remade when the content view gives a new
    /// guide.
    final func pinWords() {
      guard let content = contentView as? UIListContentView, let guide = content.textLayoutGuide, guide !== wordGuide
      else { return }
      NSLayoutConstraint.deactivate(wordConstraints)
      wordConstraints = [
        line.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
        line.trailingAnchor.constraint(equalTo: content.layoutMarginsGuide.trailingAnchor),
        line.topAnchor.constraint(equalTo: guide.topAnchor),
        line.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
      ]
      NSLayoutConstraint.activate(wordConstraints)
      wordGuide = guide
    }

    override func layoutSubviews() {
      super.layoutSubviews()
      // The list cell keeps its content view on top; the words must be above it to get the touch, and the grip above
      // the words. Raised only when out of order, so a keystroke does not reorder the row.
      let top: [UIView] = gripShown ? [line, grip] : [line]
      if !subviews.suffix(top.count).elementsEqual(top, by: ===) { top.forEach(bringSubviewToFront) }
      if gripShown { placeGripIfMoved() }
      lineHeight = fittedLineHeight()
      // A chip is drawn no wider than the line, which is known once the line is laid out.
      if let shown, shown.tokenWidth != tokenWidth { setNeedsUpdateConfiguration() }
    }

    /// Where the grip's trailing edge lies, in the cell: the row's trailing edge inside the safe area (the leading
    /// edge, mirrored, in right to left), as the web's sits at the page's edge. A row with a control of its own there
    /// answers where that control starts.
    func gripTrailingEdge() -> CGFloat {
      effectiveUserInterfaceLayoutDirection == .rightToLeft
        ? bounds.minX + safeAreaInsets.left : bounds.maxX - safeAreaInsets.right
    }

    /// What the grip was last placed for: the row's size, the words' frame, the safe area, the text size, the
    /// direction and the trailing edge (a to-do's plan button moves it). A keystroke that changes none of them places
    /// it no more, so the first line's midline (a walk of the laid-out text when the words hold a chip) is not read.
    private struct GripPlace: Equatable {
      let bounds: CGRect
      let words: CGRect
      let safeArea: UIEdgeInsets
      let category: UIContentSizeCategory
      let direction: UIUserInterfaceLayoutDirection
      let edge: CGFloat
    }
    private var gripPlacedFor: GripPlace?
    /// How many times the grip was placed, for the tests.
    private(set) var gripPlacements = 0
    /// How many times a new accessibility list was stored, for the tests.
    private(set) var accessibilityListsStored = 0

    private func placeGripIfMoved() {
      let place = GripPlace(
        bounds: bounds, words: line.frame, safeArea: safeAreaInsets,
        category: traitCollection.preferredContentSizeCategory, direction: effectiveUserInterfaceLayoutDirection,
        edge: gripTrailingEdge())
      guard place != gripPlacedFor else { return }
      gripPlacedFor = place
      placeGrip()
    }

    /// At the trailing edge, its centre on the words' first line, as the web's `firstLineCenter`; above the words
    /// in z-order (see `layoutSubviews`).
    private func placeGrip() {
      gripPlacements += 1
      let size = LineGrip.size
      let edge = gripTrailingEdge()
      let x = effectiveUserInterfaceLayoutDirection == .rightToLeft ? edge : edge - size.width
      let midline = line.frame.minY + firstLineMidline(traits: traitCollection)
      grip.frame = CGRect(x: x, y: midline - size.height / 2, width: size.width, height: size.height)
    }

    /// VoiceOver reaches the grip after the row's own elements while it shows. The kinds of row set their elements
    /// themselves (the words, a to-do's circle and parts), so the grip is added here as they are read.
    override var accessibilityElements: [Any]? {
      get {
        guard gripShown, let elements = super.accessibilityElements else { return super.accessibilityElements }
        return elements + [grip]
      }
      // A kind of row that compares the list it reads (the grip added) with its own stores it again each time; the
      // same elements are not stored again.
      set {
        let stored = (super.accessibilityElements ?? []).map { $0 as AnyObject }
        if let newValue, newValue.map({ $0 as AnyObject }).elementsEqual(stored, by: ===) { return }
        accessibilityListsStored += 1
        super.accessibilityElements = newValue
      }
    }

    /// The widest a chip in these words may be: the line's width, once it has one; 0 when they hold no chip.
    private var tokenWidth: CGFloat {
      guard words.runs.contains(where: { $0.attributes[InlineToken.self] != nil }) else { return 0 }
      return line.bounds.width
    }

    /// A touch anywhere in an editable row that is not on a control (the circle) goes to its words, so a tap in the
    /// row's margins or on its bullet puts the caret in the line.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
      guard let hit = super.hitTest(point, with: event) else { return nil }
      guard line.isEditable, !(hit is UIControl), !hit.isDescendant(of: line) else { return hit }
      return line
    }

    private func display(
      _ words: AttributedString, traits: UITraitCollection, maxTokenWidth: CGFloat = .greatestFiniteMagnitude,
      drawsTokens: Bool = true
    ) -> NSAttributedString {
      var drawing = traits
      if drawsTokens {
        // A pill's symbol stands on the leading side of the row's direction, which a list forced right to left gives
        // its cells but not their traits, nor the text view laid over the cell (measured on the simulator).
        let direction: UITraitEnvironmentLayoutDirection =
          effectiveUserInterfaceLayoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        if traits.layoutDirection != direction { drawing = traits.modifyingTraits { $0.layoutDirection = direction } }
      }
      var drawn = NSAttributedString()
      // A token's attachment is an image of its words, drawn in the colours of these traits.
      drawing.performAsCurrent {
        drawn = InlineAttributedText.display(
          words, textStyle: look.textStyle, bold: look.bold, color: look.color, struckThrough: look.struckThrough,
          maxTokenWidth: maxTokenWidth, drawsTokens: drawsTokens, compatibleWith: drawing)
      }
      return drawn
    }

    private func baseAttributes(traits: UITraitCollection) -> [NSAttributedString.Key: Any] {
      display(AttributedString("x"), traits: traits, drawsTokens: false).attributes(at: 0, effectiveRange: nil)
    }

    private func fittedLineHeight() -> CGFloat {
      line.sizeThatFits(CGSize(width: line.bounds.width, height: .greatestFiniteMagnitude)).height
    }
  }
#endif
