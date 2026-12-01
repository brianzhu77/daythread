#if canImport(UIKit)
  import CoreText
  import UIKit

  /// A guest row: laid out as his row of its kind would be, in quiet ink. The system's list content view lays the row
  /// out from words in no colour, with the mark of his row's kind (unseen) in its image slot, so the words take that
  /// row's column at every text size; the words, the mark and the buttons are drawn on the cell, over that layout, as
  /// `LineBlockCell` lays its text view over it. The small text under the words is the content's own, as a to-do's
  /// marks line is. One element for VoiceOver, its actions the row's custom actions; with a tap, a button, which a press
  /// anywhere on the row but its buttons uses (the list's own selection, `ListTouches`), a disclosure's chevron at its
  /// trailing end.
  ///
  /// A timed guest draws its leading text in a column of its own where a to-do's words start; the content's words are
  /// moved past that column, so the words and the small text take the column after it and wrap under themselves. A
  /// label guest is footnote words in a to-do's words column, a header to VoiceOver.
  final class GuestRowCell: BlockCell {
    /// The words, over the content view's own (unseen) label.
    let wordsLabel = UILabel()
    /// A timed guest's leading text, in its column before the words; hidden for every other kind.
    let timeLabel = UILabel()
    /// The leading mark, level with the words' first line.
    private let mark = UIImageView()
    /// Where in the mark's image its dot or circle is centred.
    private var markCentreInImage = CGPoint.zero
    private let buttons = UIStackView()
    /// The system's disclosure chevron, level with the words' first line, after the buttons.
    private let disclosure = UIImageView()
    /// Keeps the row at least a touch target tall while it has a tap; made for the content view it is on.
    private var minimumHeight: NSLayoutConstraint?

    private var guest: GuestRow?
    private var dimmed = false
    /// Every row's actions are held (one is out): the buttons are disabled, their symbols in the dimmed ink.
    private var held = false
    /// What a button or a custom action reports to, set on every configure so a reused cell never reports an old
    /// guest. False when nothing was reported (an action is out).
    private var onAction: ((String) -> Bool)?
    /// The actions the buttons were made for.
    private var shownActions: [GuestRow.Action] = []
    /// Each button's size constraints, set from the symbol's size at the text size.
    private var buttonSizes: [(width: NSLayoutConstraint, height: NSLayoutConstraint)] = []
    /// The view each button draws its symbol in, in the buttons' order.
    private var symbolViews: [UIImageView] = []

    /// The touch target is larger than the glyph, never the other way round.
    private static let minimumTouchTarget: CGFloat = 44
    private static let symbolRoom: CGFloat = 4

    override init(frame: CGRect) {
      super.init(frame: frame)
      wordsLabel.numberOfLines = 0
      wordsLabel.adjustsFontForContentSizeCategory = false
      wordsLabel.translatesAutoresizingMaskIntoConstraints = false
      timeLabel.numberOfLines = 1
      timeLabel.adjustsFontForContentSizeCategory = false
      timeLabel.translatesAutoresizingMaskIntoConstraints = false
      timeLabel.isHidden = true
      mark.translatesAutoresizingMaskIntoConstraints = false
      buttons.axis = .horizontal
      buttons.spacing = 0
      buttons.translatesAutoresizingMaskIntoConstraints = false
      // On the cell, not in its content view: a content configuration replaces the content view, and a button inside
      // it gets no touch.
      disclosure.translatesAutoresizingMaskIntoConstraints = false
      disclosure.contentMode = .center
      disclosure.isHidden = true
      for view in [wordsLabel, timeLabel, mark, buttons, disclosure] as [UIView] { addSubview(view) }
      // Placed by frame in `layoutSubviews`, over the place its small text keeps for it.
      menuButton.isHidden = true
      menuButton.showsMenuAsPrimaryAction = true
      menuButton.contentHorizontalAlignment = .leading
      menuButton.contentVerticalAlignment = .top
      addSubview(menuButton)
      isAccessibilityElement = true
      accessibilityTraits = []
      // Pressed, a row tapped as a whole draws the list's own highlight, in the system's colour and timing.
      backgroundConfiguration = .listCell()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The buttons, in the order of the guest's actions (tests read them).
    var actionButtons: [UIButton] { buttons.arrangedSubviews.compactMap { $0 as? UIButton } }

    /// The button of the action with that symbol (tests read it).
    func button(symbol: String) -> UIButton? {
      shownActions.firstIndex { $0.symbol == symbol }.flatMap { actionButtons.indices.contains($0) ? actionButtons[$0] : nil }
    }

    /// The middle of the drawn circle or dot, in the cell; nil for a guest drawn with no mark.
    var markCentre: CGPoint? {
      guard !mark.isHidden else { return nil }
      layoutIfNeeded()
      return CGPoint(x: mark.frame.minX + markCentreInImage.x, y: mark.frame.minY + markCentreInImage.y)
    }

    func configure(_ guest: GuestRow, dimmed: Bool, held: Bool, onAction: @escaping (String) -> Bool) {
      self.guest = guest
      self.dimmed = dimmed
      self.held = held
      self.onAction = onAction
      setDepth(guest.depth)
      if guest.actions != shownActions { makeButtons(guest.actions) }
      for button in actionButtons where button.isEnabled == held { button.isEnabled = !held }
      configureMenu(guest)
      accessibilityLabel = guest.spokenLabel
      let guestID = guest.id
      accessibilityCustomActions =
        guest.actions.map { action in
          UIAccessibilityCustomAction(name: action.spokenName) { [weak self] _ in self?.report(action.id) ?? false }
        }
        + (guest.menu?.items ?? []).map { item in
          UIAccessibilityCustomAction(name: item.spokenName) { [weak self] _ in self?.chose(item.id, of: guestID) ?? false }
        }
      assert(
        guest.kind != .label || (guest.tap == nil && guest.actions.isEmpty),
        "a label guest has no tap and no actions (\(guest.id))")
      assert(guest.tap == nil || guest.menu == nil, "a guest tapped whole has no menu (\(guest.id))")
      configureTap(guest.tap)
      // A label heads the guests after it; it has no tap, so it is no button.
      if guest.kind == .label { accessibilityTraits = .header }
      setNeedsUpdateConfiguration()
    }

    private func report(_ actionID: String) -> Bool {
      onAction?(actionID) ?? false
    }

    // MARK: the tap

    /// A row with a tap is a button, held as its buttons are: while held it says it is not enabled (the system's
    /// trait) and the list takes no press on it. The chevron says whether the fold is open, to VoiceOver as the
    /// expanded status.
    private func configureTap(_ tap: GuestRow.Tap?) {
      accessibilityTraits = tap == nil ? [] : held ? [.button, .notEnabled] : .button
      accessibilityExpandedStatus =
        switch tap?.disclosure {
        case .folded: .collapsed
        case .open: .expanded
        case nil: .unsupported
        }
    }

    /// Whether the row holds itself a touch target tall: only while its guest has a tap (tests read it).
    var holdsTouchTargetHeight: Bool { minimumHeight?.isActive == true }

    /// The chevron, while the guest has a disclosure (tests read it).
    var chevron: UIImageView? { disclosure.isHidden ? nil : disclosure }

    /// The row's tap, as the list reports it once a press on the row ends selecting it.
    func rowWasTapped() {
      guard let tap = guest?.tap else { return }
      _ = report(tap.id)
    }

    override func accessibilityActivate() -> Bool {
      // A row with no tap has nothing to activate; its actions are its custom actions.
      guard let tap = guest?.tap else { return false }
      return report(tap.id)
    }

    /// The mark's ink.
    private var ink: UIColor { dimmed ? .tertiaryLabel : .secondaryLabel }

    /// A guest's ink as the host describes it; a dimmed guest draws everything tertiary.
    private func color(_ ink: GuestRow.Ink) -> UIColor {
      if dimmed { return .tertiaryLabel }
      return switch ink {
      case .primary: .label
      case .secondary: .secondaryLabel
      case .tertiary: .tertiaryLabel
      }
    }

    /// A held button's symbol takes the dimmed ink too: a disabled button draws in its own image view, which the
    /// system does not grey.
    private var buttonInk: UIColor { dimmed || held ? .tertiaryLabel : .secondaryLabel }

    // MARK: the buttons

    private func makeButtons(_ actions: [GuestRow.Action]) {
      for view in buttons.arrangedSubviews { view.removeFromSuperview() }
      buttonSizes = []
      symbolViews = []
      for action in actions {
        let button = UIButton(
          configuration: .plain(), primaryAction: UIAction { [weak self] _ in _ = self?.report(action.id) })
        button.accessibilityLabel = action.label
        button.translatesAutoresizingMaskIntoConstraints = false
        // The symbol is drawn in an image view of the cell's own, centred in the button, not as the configuration's
        // image: at the largest text size the configuration set it by its baseline, about 4 points low, and the
        // checkmark's ink left the bottom of its 44-point target.
        let symbol = UIImageView()
        symbol.translatesAutoresizingMaskIntoConstraints = false
        symbol.contentMode = .center
        symbol.isUserInteractionEnabled = false
        button.addSubview(symbol)
        NSLayoutConstraint.activate([
          symbol.centerXAnchor.constraint(equalTo: button.centerXAnchor),
          symbol.centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
        // Pressed, it dims as a plain button's image does.
        button.configurationUpdateHandler = { button in
          symbol.alpha = button.isHighlighted ? 0.4 : 1
        }
        let size = (
          width: button.widthAnchor.constraint(equalToConstant: Self.minimumTouchTarget),
          height: button.heightAnchor.constraint(equalToConstant: Self.minimumTouchTarget)
        )
        NSLayoutConstraint.activate([size.width, size.height])
        buttonSizes.append(size)
        symbolViews.append(symbol)
        buttons.addArrangedSubview(button)
      }
      shownActions = actions
      madeButtonsFor = nil
    }

    /// The text size, weight and ink the buttons were last drawn for, so a configure that changes none of them makes
    /// nothing again.
    private var madeButtonsFor: (contentSize: UIContentSizeCategory, legibilityWeight: UILegibilityWeight, ink: UIColor)?

    /// Each button's symbol at the body's text style, so it is no larger than the words, in their quiet ink (dimmed while
    /// held); its target 44 points or the glyph's size, whichever is larger, so the symbol is never cut.
    private func drawButtons(traits: UITraitCollection) {
      let madeFor = (traits.preferredContentSizeCategory, traits.legibilityWeight, buttonInk)
      if let made = madeButtonsFor, made.contentSize == madeFor.0, made.legibilityWeight == madeFor.1, made.ink == madeFor.2 {
        return
      }
      let symbolConfiguration = UIImage.SymbolConfiguration(textStyle: .body)
      for (index, action) in shownActions.enumerated() where symbolViews.indices.contains(index) {
        let symbol = UIImage(systemName: action.symbol, withConfiguration: symbolConfiguration.withTraitCollection(traits))
        symbolViews[index].image = symbol
        symbolViews[index].tintColor = buttonInk
        let glyph = symbol?.size ?? .zero
        // A little room round the glyph: a symbol whose ink meets its frame's edge is drawn cut at that edge.
        buttonSizes[index].width.constant = max(Self.minimumTouchTarget, ceil(glyph.width) + Self.symbolRoom)
        buttonSizes[index].height.constant = max(Self.minimumTouchTarget, ceil(glyph.height) + Self.symbolRoom)
      }
      // One row of buttons, as tall as its tallest symbol needs: the stack gives them all one height.
      let height = buttonSizes.map(\.height.constant).max() ?? Self.minimumTouchTarget
      for size in buttonSizes { size.height.constant = height }
      madeButtonsFor = madeFor
    }

    /// The view that draws a button's symbol (tests read it).
    func symbolView(of button: UIButton) -> UIImageView? {
      actionButtons.firstIndex { $0 === button }.flatMap { symbolViews.indices.contains($0) ? symbolViews[$0] : nil }
    }

    /// What the words give up for the buttons: across beside them on the first line, down under them from the
    /// accessibility text sizes (as `Plan for today` does on a to-do row); nothing without actions. The chevron's room is
    /// across at every text size, after the buttons beside.
    private struct ButtonRoom: Equatable {
      var trailing: CGFloat = 0
      var bottom: CGFloat = 0
      var disclosure: CGFloat = 0
    }

    /// From the accessibility text sizes what sits beside the words goes on a line of its own (the buttons under them,
    /// a timed guest's leading text above them): beside, it would leave the words a letter or two wide.
    private static func stacks(_ traits: UITraitCollection) -> Bool {
      traits.preferredContentSizeCategory.isAccessibilityCategory
    }

    private func buttonRoom(traits: UITraitCollection, disclosure: CGFloat) -> ButtonRoom {
      guard !buttonSizes.isEmpty else { return ButtonRoom(disclosure: disclosure) }
      if Self.stacks(traits) {
        return ButtonRoom(bottom: buttonSizes.map(\.height.constant).max() ?? 0, disclosure: disclosure)
      }
      return ButtonRoom(trailing: buttonSizes.map(\.width.constant).reduce(0, +), disclosure: disclosure)
    }

    override func layoutMarginsDidChange() {
      super.layoutMarginsDidChange()
      // The buttons' room is counted from the cell's own margin, which the list may set after the row was configured.
      if !buttonSizes.isEmpty || guest?.tap?.disclosure != nil { setNeedsUpdateConfiguration() }
    }

    // MARK: the chevron

    /// Space between the words (or the buttons) and the chevron.
    private static let disclosureSpacing: CGFloat = 8
    private lazy var disclosureWidth = disclosure.widthAnchor.constraint(equalToConstant: 0)

    /// The system's disclosure chevron at the footnote's size, in the buttons' ink (dimmed as they are while held),
    /// turned a quarter to point down when the fold is open. The room it takes across; 0 without a disclosure.
    private func drawDisclosure(_ state: GuestRow.Disclosure?, traits: UITraitCollection) -> CGFloat {
      guard let state else {
        disclosure.isHidden = true
        return 0
      }
      let configuration = UIImage.SymbolConfiguration(textStyle: .footnote).withTraitCollection(traits)
      let image = UIImage(systemName: "chevron.right", withConfiguration: configuration)?
        .imageFlippedForRightToLeftLayoutDirection()
      if disclosure.image != image { disclosure.image = image }
      disclosure.tintColor = buttonInk
      disclosure.isHidden = false
      // Down from the way it points, which is the other way round when the row reads right to left.
      let turn: CGFloat = effectiveUserInterfaceLayoutDirection == .rightToLeft ? -.pi / 2 : .pi / 2
      disclosure.transform = state == .open ? CGAffineTransform(rotationAngle: turn) : .identity
      // Square, so turned it takes the same room.
      let size = image?.size ?? .zero
      let side = ceil(max(size.width, size.height))
      if abs(disclosureWidth.constant - side) > 0.01 { disclosureWidth.constant = side }
      disclosureWidth.isActive = true
      return side + Self.disclosureSpacing
    }

    // MARK: configure

    override func updateConfiguration(using state: UICellConfigurationState) {
      guard let guest else { return }
      let traits = state.traitCollection
      let font = UIFont.preferredFont(forTextStyle: guest.kind == .label ? .footnote : .body, compatibleWith: traits)
      drawButtons(traits: traits)
      let room = buttonRoom(traits: traits, disclosure: drawDisclosure(guest.tap?.disclosure, traits: traits))

      var content = defaultContentConfiguration()
      if room.trailing + room.disclosure > 0 {
        // As on a to-do row with `Plan for today`: the content view keeps the larger of its configuration's margin and
        // the cell's own (which counts the safe area it adds again), and the room goes on that.
        let safeArea = effectiveUserInterfaceLayoutDirection == .rightToLeft ? safeAreaInsets.left : safeAreaInsets.right
        content.directionalLayoutMargins.trailing =
          max(content.directionalLayoutMargins.trailing, directionalLayoutMargins.trailing - safeArea) + room.trailing
          + room.disclosure
      }
      content.directionalLayoutMargins.bottom += room.bottom
      // The words in no colour lay the row out; the label over them draws them.
      content.attributedText = NSAttributedString(
        string: guest.words.isEmpty ? "\u{200B}" : guest.words, attributes: [.font: font, .foregroundColor: UIColor.clear])
      content.textProperties.adjustsFontForContentSizeCategory = false
      let detail = Self.smallText(guest.detail, symbol: guest.detailSymbol, ink: color(guest.detailInk), traits: traits)
      if let menu = guest.menu {
        drawMenuButton(menu, traits: traits)
        content.secondaryAttributedText = reserveMenu(after: detail, traits: traits)
      } else {
        content.secondaryAttributedText = detail
        shownSmallText = nil
      }
      let column = drawLeadingText(guest.kind, traits: traits)
      let timeAbove = column > 0 && Self.stacks(traits)
      if timeAbove {
        // The words (and the small text under them) start a line of the leading text lower: the system lays the row
        // out with that line above them, and the leading text is drawn there.
        content.directionalLayoutMargins.top += ceil(timeLabel.font.lineHeight)
      } else if column > 0 {
        // The words (and the small text, in their column) start past the leading column: the system lays the row out
        // with them there, and the words drawn over them follow.
        content.imageToTextPadding += column + Self.leadingTextSpacing
      }
      let marks = Self.marks(for: guest.kind, traits: traits)
      // The slot holds the mark his row of this kind has, so the system places the words where it places his; it is
      // not seen: the mark is drawn on the cell, on the first line.
      content.image = marks?.slot
      content.imageProperties.tintColor = .clear
      if let configuration = marks?.slotConfiguration {
        content.imageProperties.preferredSymbolConfiguration = configuration
      }
      if let reserved = marks?.slotReserved { content.imageProperties.reservedLayoutSize = reserved }
      contentConfiguration = content

      wordsLabel.font = font
      wordsLabel.textColor = color(guest.wordsInk)
      wordsLabel.text = guest.words
      mark.isHidden = marks?.drawn == nil
      mark.image = marks?.drawn
      mark.tintColor = ink
      markCentreInImage = marks?.centre ?? .zero
      pin(firstLineMiddle: font.lineHeight / 2, room: room, leadingColumn: column, timeAbove: timeAbove)
    }

    // MARK: the leading text

    /// Between the leading column and the words: the web's `column-gap`.
    private static let leadingTextSpacing: CGFloat = 8

    /// A timed guest's leading text in its label, body with tabular figures, in the secondary ink (tertiary when quiet
    /// or dimmed). The column's width: the widest of `widest` and the text at the text size, so the rows' words line
    /// up and the text is never cut; 0 for every other kind.
    private func drawLeadingText(_ kind: GuestRow.Kind, traits: UITraitCollection) -> CGFloat {
      guard case .timed(let leading) = kind else {
        timeLabel.isHidden = true
        return 0
      }
      let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
      let tabular = body.fontDescriptor.addingAttributes([
        .featureSettings: [
          [UIFontDescriptor.FeatureKey.type: kNumberSpacingType, UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]
        ]
      ])
      let font = UIFont(descriptor: tabular, size: 0)
      timeLabel.font = font
      timeLabel.text = leading.text
      timeLabel.textColor = color(leading.quiet ? .tertiary : .secondary)
      timeLabel.isHidden = false
      return ceil(
        (leading.widest + [leading.text]).map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0)
    }

    // MARK: the small text

    /// The small text: ONE attributed string, led by the symbol (a text attachment at the footnote's size) and a space,
    /// all in its ink; nil for none. Its end is left free: a menu's place is appended there (`reserveMenu`).
    private static func smallText(_ detail: String, symbol: String?, ink: UIColor, traits: UITraitCollection)
      -> NSAttributedString?
    {
      guard !detail.isEmpty else { return nil }
      let text = NSMutableAttributedString()
      if let symbol,
        let image = UIImage(
          systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote).withTraitCollection(traits))
      {
        text.append(NSAttributedString(attachment: NSTextAttachment(image: image)))
        text.append(NSAttributedString(string: " "))
      }
      text.append(NSAttributedString(string: detail))
      // The attachment's symbol is a template image: the text draws it in the run's colour.
      text.addAttributes(
        [.font: UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traits), .foregroundColor: ink],
        range: NSRange(location: 0, length: text.length))
      return text
    }

    override func layoutSubviews() {
      super.layoutSubviews()
      // The list cell keeps its content view on top; what is drawn and touched is the cell's own.
      bringSubviewToFront(wordsLabel)
      bringSubviewToFront(timeLabel)
      bringSubviewToFront(mark)
      bringSubviewToFront(buttons)
      bringSubviewToFront(disclosure)
      if guest?.menu != nil {
        bringSubviewToFront(menuButton)
        placeMenu()
      }
    }

    // MARK: the menu button

    /// The guest's menu button, on the cell over the place its small text keeps for it; hidden without a menu.
    let menuButton = UIButton(configuration: .plain())
    /// Where the button's title is drawn, in the cell (tests read it).
    private(set) var menuTitleRect = CGRect.null
    /// The TextKit copies of the small text made to place the button (tests read it).
    private(set) var menuTextLayouts = 0
    /// The line count of the copy at its last layout; 0 before any (tests read it).
    private(set) var menuCopyLines = 0

    /// Where the menu button's title is drawn, in the cell, while it is drawn (laid out first).
    var shownMenuTitle: CGRect? {
      guard guest?.menu != nil else { return nil }
      layoutIfNeeded()
      return menuButton.isHidden ? nil : menuTitleRect
    }

    /// What each item of the menu calls: reported only while this cell is configured for `guestID` and the item is its
    /// menu's (an open menu keeps the items it was made with after the cell is reused).
    func chose(_ itemID: String, of guestID: String) -> Bool {
      guard let guest, guest.id == guestID, guest.menu?.items.contains(where: { $0.id == itemID }) == true else {
        return false
      }
      return report(itemID)
    }

    /// How the button's place follows the small text's words.
    enum MenuJoin: Equatable {
      /// ` ·` and a no-break space, then the place: on the words' last line.
      case inline
      /// A line break, then the place: the place would start a line, and no dot leads a line.
      case ownLine
      /// A line break, then `lines` places `width` wide, one a line: the title is wider than the column, and wraps.
      case wrapped(lines: Int, width: CGFloat)
    }

    /// The join the small text is built with: decided for the guest configured at the column last laid out (`after`
    /// the words until a column is known), never carried from another guest (tests read it).
    private(set) var menuJoin = MenuJoin.inline
    /// The column's width the small text last had, from the content's trailing margin to where the text starts.
    private var menuColumn: CGFloat?

    /// What a join was decided from, and the join: a decision is made once for its inputs.
    private struct JoinInputs: Equatable {
      var detail: String
      var title: String
      var titleWidth: CGFloat
      var column: CGFloat
      var contentSize: UIContentSizeCategory
    }

    private var joinDecided: (inputs: JoinInputs, join: MenuJoin)?
    /// The small text as last configured with the menu's place, its join, where its words end and where the place
    /// starts; nil without a menu.
    private var shownSmallText: ShownSmallText?

    private struct ShownSmallText {
      var text: NSAttributedString
      /// The small text before the menu's place.
      var detail: NSAttributedString?
      var join: MenuJoin
      /// Where the words end, and where the place starts.
      var detailEnd: Int
      var placeAt: Int
    }
    /// Bumped when the small text's string changes, so a layout compares a number, not the text.
    private var smallTextVersion = 0

    private struct MenuMadeFor: Equatable {
      var guestID: String
      var menu: GuestRow.Menu
    }

    private var menuMadeFor: MenuMadeFor?
    /// How many times the cell asked an open menu to close (tests read it: a menu that is not open ignores the call).
    private(set) var menuCloses = 0

    /// The menu, one action per item, each calling `chose` for this guest; disabled while the actions are held. A menu
    /// open when its menu changes (made again for a new today, another guest's in a reused cell) or goes is closed: its
    /// items would report nothing. One left as it was stays open through a redraw.
    private func configureMenu(_ guest: GuestRow) {
      guard let menu = guest.menu else {
        if menuMadeFor != nil {
          closeMenu()
          menuButton.menu = nil
          menuMadeFor = nil
        }
        menuButton.isHidden = true
        return
      }
      let madeFor = MenuMadeFor(guestID: guest.id, menu: menu)
      if madeFor != menuMadeFor {
        if menuMadeFor != nil { closeMenu() }
        let guestID = guest.id
        menuButton.menu = UIMenu(
          title: menu.menuTitle,
          children: menu.items.map { item in
            UIAction(title: item.title) { [weak self] _ in _ = self?.chose(item.id, of: guestID) }
          })
        menuButton.accessibilityLabel = menu.label
        menuMadeFor = madeFor
      }
      if menuButton.isEnabled == held { menuButton.isEnabled = !held }
    }

    private func closeMenu() {
      menuCloses += 1
      menuButton.contextMenuInteraction?.dismissMenu()
    }

    private struct MenuLook: Equatable {
      var title: String
      var contentSize: UIContentSizeCategory
      var legibilityWeight: UILegibilityWeight
      var ink: UIColor
    }

    private var menuLook: MenuLook?
    /// The title and its indicator at the text size, on one line.
    private var menuTitleSize = CGSize.zero

    /// The title in the footnote at the text size, in the small text's ink, with the pop-up indicator; wrapping by word
    /// only when it is wider than the column.
    private func drawMenuButton(_ menu: GuestRow.Menu, traits: UITraitCollection) {
      let look = MenuLook(
        title: menu.title, contentSize: traits.preferredContentSizeCategory, legibilityWeight: traits.legibilityWeight,
        ink: color(guest?.detailInk ?? .secondary))
      guard look != menuLook else { return }
      var configuration = UIButton.Configuration.plain()
      var title = AttributedString(menu.title)
      title.font = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traits)
      configuration.attributedTitle = title
      configuration.baseForegroundColor = look.ink
      configuration.indicator = .popup
      configuration.contentInsets = .zero
      // The plain style draws no background, but its dynamic corner (half the height, at the largest sizes) still
      // rounds the view that clips the title: where the touch area is the title itself, it cut the first glyph.
      configuration.cornerStyle = .fixed
      configuration.background.cornerRadius = 0
      configuration.titleLineBreakMode = .byClipping
      // Wrapped, its lines start where the small text's do.
      configuration.titleAlignment = .leading
      menuButton.configuration = configuration
      // Measured on one line, so the place kept for it is the same whether it wraps.
      menuTitleSize = menuButton.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
      menuLook = look
      menuPlacedFor = nil
    }

    /// An empty image for the place's attachments: drawn as it is (never tinted by the text's ink), so nothing shows.
    private static let clearImage = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
      .withRenderingMode(.alwaysOriginal)

    /// The small text with the menu's place at its end, all of it breaking lines by word with no strategy of the
    /// system's, so the label and the cell's copy break alike.
    private func reserveMenu(after detail: NSAttributedString?, traits: UITraitCollection) -> NSAttributedString {
      menuJoin = menuColumn.map { join(after: detail, column: $0, traits: traits) } ?? .inline
      // Wrapped, the title wraps by word in its frame; on one line it never wraps.
      let lineBreak: NSLineBreakMode = if case .wrapped = menuJoin { .byWordWrapping } else { .byClipping }
      if menuButton.configuration?.titleLineBreakMode != lineBreak {
        menuButton.configuration?.titleLineBreakMode = lineBreak
      }
      let built = Self.withMenuPlace(after: detail, join: menuJoin, titleWidth: menuTitleSize.width, traits: traits)
      if built.text.string != shownSmallText?.text.string { smallTextVersion += 1 }
      shownSmallText = ShownSmallText(
        text: built.text, detail: detail, join: menuJoin, detailEnd: built.detailEnd, placeAt: built.placeAt)
      return built.text
    }

    private static func withMenuPlace(
      after detail: NSAttributedString?, join: MenuJoin, titleWidth: CGFloat, traits: UITraitCollection
    ) -> (text: NSAttributedString, detailEnd: Int, placeAt: Int) {
      let font = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traits)
      let text = NSMutableAttributedString(attributedString: detail ?? NSAttributedString())
      let detailEnd = text.length
      let attributes = text.length > 0 ? text.attributes(at: 0, effectiveRange: nil) : [.font: font]
      func place(width: CGFloat) -> NSAttributedString {
        let attachment = NSTextAttachment()
        attachment.image = clearImage
        // Cap-height tall on the baseline: it never makes its line taller than the words'.
        attachment.bounds = CGRect(x: 0, y: 0, width: width, height: font.capHeight)
        return NSAttributedString(attachment: attachment)
      }
      let places: [NSAttributedString]
      switch join {
      case .inline:
        if detailEnd > 0 { text.append(NSAttributedString(string: " \u{00B7}\u{00A0}")) }
        places = [place(width: ceil(titleWidth))]
      case .ownLine:
        if detailEnd > 0 { text.append(NSAttributedString(string: "\n")) }
        places = [place(width: ceil(titleWidth))]
      case .wrapped(let lines, let width):
        if detailEnd > 0 { text.append(NSAttributedString(string: "\n")) }
        places = Array(repeating: place(width: width), count: max(1, lines))
      }
      let placeAt = text.length
      for (index, place) in places.enumerated() {
        if index > 0 { text.append(NSAttributedString(string: "\n")) }
        text.append(place)
      }
      let whole = NSRange(location: 0, length: text.length)
      text.addAttributes(attributes.filter { $0.key == .font || $0.key == .foregroundColor }, range: whole)
      let style = NSMutableParagraphStyle()
      style.lineBreakMode = .byWordWrapping
      style.lineBreakStrategy = []
      text.addAttribute(.paragraphStyle, value: style, range: whole)
      return (text, detailEnd, placeAt)
    }

    /// What the last placing was made for: the small text's string, its frame, the cell's size, the text size, and what
    /// else moves the title or its target (the buttons, the content's margins, the layout direction). Never the cell's
    /// place in the list, which a key that wraps a line above it changes.
    private struct MenuPlacedFor: Equatable {
      var text: Int
      var guide: CGRect
      var size: CGSize
      var contentSize: UIContentSizeCategory
      var buttons: CGRect
      var margins: UIEdgeInsets
      var rightToLeft: Bool
    }

    private var menuPlacedFor: MenuPlacedFor?

    /// Puts the button over its place: across from a TextKit 1 copy of the small text at its frame's width, down from
    /// the frame's bottom (the place's lines are the last; TextKit 1's line heights differ from the label's). Its touch
    /// area is the title grown to 44 by 44 where the cell has room, kept in the cell and off the guest's buttons. Done
    /// again only when what it was made for changed; a join the copy finds wrong is set, and the row configured once more.
    private func placeMenu() {
      guard let shown = shownSmallText, let content = contentView as? UIListContentView else {
        menuButton.isHidden = true
        return
      }
      content.layoutIfNeeded()
      guard let guide = content.secondaryTextLayoutGuide?.layoutFrame, guide.width > 0 else {
        menuButton.isHidden = true
        return
      }
      let rightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
      let key = MenuPlacedFor(
        text: smallTextVersion, guide: guide, size: bounds.size, contentSize: traitCollection.preferredContentSizeCategory,
        buttons: buttons.frame, margins: content.layoutMargins, rightToLeft: rightToLeft)
      guard key != menuPlacedFor else { return }
      menuPlacedFor = key
      let copy = Self.copy(of: shown.text, width: guide.width, detailEnd: shown.detailEnd, placeAt: shown.placeAt)
      menuTextLayouts += 1
      menuCopyLines = copy.lines

      let margins = content.layoutMarginsGuide.layoutFrame
      let column = rightToLeft ? guide.maxX - margins.minX : margins.maxX - guide.minX
      menuColumn = column
      if join(after: shown.detail, column: column, traits: traitCollection) != shown.join {
        setNeedsUpdateConfiguration()
      }

      let font = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traitCollection)
      let titleInContent: CGRect
      if case .wrapped(let lines, _) = shown.join {
        let height = min(guide.height, CGFloat(lines) * font.lineHeight)
        titleInContent = CGRect(x: guide.minX, y: guide.maxY - height, width: guide.width, height: height)
      } else {
        let height = min(guide.height, font.lineHeight)
        titleInContent = CGRect(
          x: guide.minX + copy.placeX, y: guide.maxY - height, width: ceil(menuTitleSize.width), height: height)
      }
      let title = content.convert(titleInContent, to: self)
      menuTitleRect = title
      let target = touchArea(of: title)
      menuButton.frame = target
      let insets = NSDirectionalEdgeInsets(
        top: title.minY - target.minY,
        leading: rightToLeft ? target.maxX - title.maxX : title.minX - target.minX,
        bottom: max(0, target.maxY - title.maxY),
        trailing: max(0, rightToLeft ? title.minX - target.minX : target.maxX - title.maxX))
      if menuButton.configuration?.contentInsets != insets { menuButton.configuration?.contentInsets = insets }
      menuButton.isHidden = false
    }

    /// The join for this guest's words in a column `column` wide, decided once for its inputs (a decision after the
    /// words lays the text out: it counts as a copy).
    private func join(after detail: NSAttributedString?, column: CGFloat, traits: UITraitCollection) -> MenuJoin {
      let title = guest?.menu?.title ?? ""
      let inputs = JoinInputs(
        detail: detail?.string ?? "", title: title, titleWidth: menuTitleSize.width, column: column,
        contentSize: traits.preferredContentSizeCategory)
      if let decided = joinDecided, decided.inputs == inputs { return decided.join }
      let decided = Self.decideJoin(
        after: detail, title: title, titleWidth: menuTitleSize.width, column: column, traits: traits)
      if detail != nil, ceil(menuTitleSize.width) <= column + 0.5 { menuTextLayouts += 1 }
      joinDecided = (inputs, decided)
      return decided
    }

    /// The join a menu's place needs, from the words, the title (`titleWidth` wide with its indicator), the column's
    /// width and the text size alone, never from where the label drew the text last: wrapped when the title is wider
    /// than the column (each place the column less a point wide, as many as the title's lines); else after the words
    /// when the words with the place after them, laid out at the column's width as the label lays them, end on one
    /// line; else on a line of its own.
    static func decideJoin(
      after detail: NSAttributedString?, title: String, titleWidth: CGFloat, column: CGFloat, traits: UITraitCollection
    ) -> MenuJoin {
      let font = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traits)
      if ceil(titleWidth) > column + 0.5 {
        let width = floor(column) - 1
        return .wrapped(lines: titleLines(title, titleWidth: titleWidth, in: width, font: font), width: width)
      }
      guard let detail, detail.length > 0 else { return .inline }
      let inline = withMenuPlace(after: detail, join: .inline, titleWidth: titleWidth, traits: traits)
      let tried = copy(of: inline.text, width: column, detailEnd: inline.detailEnd, placeAt: inline.placeAt)
      return tried.placeOnWordsLine ? .inline : .ownLine
    }

    /// The lines the title needs wrapped in `width`, beside its indicator (what `titleWidth` holds past the words).
    private static func titleLines(_ title: String, titleWidth: CGFloat, in width: CGFloat, font: UIFont) -> Int {
      let words = (title as NSString).size(withAttributes: [.font: font]).width
      let indicator = max(0, titleWidth - words)
      let style = NSMutableParagraphStyle()
      style.lineBreakMode = .byWordWrapping
      let text = NSAttributedString(string: title, attributes: [.font: font, .paragraphStyle: style])
      // Counted as lines, not by height: TextKit's lines are taller than the label's.
      let storage = NSTextStorage(attributedString: text)
      let manager = NSLayoutManager()
      storage.addLayoutManager(manager)
      let container = NSTextContainer(
        size: CGSize(width: max(1, width - indicator - 1), height: .greatestFiniteMagnitude))
      container.lineFragmentPadding = 0
      manager.addTextContainer(container)
      var lines = 0
      manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { _, _, _, _, _ in lines += 1 }
      return max(1, lines)
    }

    private struct TextCopy {
      var lines: Int
      /// Where the place starts across, from the copy's leading edge.
      var placeX: CGFloat
      /// The place is on the line the words end on.
      var placeOnWordsLine: Bool
    }

    /// The text laid out by TextKit 1 at `width`, with no padding, as the label lays it.
    private static func copy(of text: NSAttributedString, width: CGFloat, detailEnd: Int, placeAt: Int) -> TextCopy {
      let storage = NSTextStorage(attributedString: text)
      let manager = NSLayoutManager()
      storage.addLayoutManager(manager)
      let container = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
      container.lineFragmentPadding = 0
      manager.addTextContainer(container)
      let glyphs = manager.glyphRange(for: container)
      var lines = 0
      manager.enumerateLineFragments(forGlyphRange: glyphs) { _, _, _, _, _ in lines += 1 }
      let place = manager.glyphIndexForCharacter(at: placeAt)
      let placeX = manager.boundingRect(forGlyphRange: NSRange(location: place, length: 1), in: container).minX
      var onWordsLine = false
      if detailEnd > 0 {
        let wordsEnd = manager.glyphIndexForCharacter(at: detailEnd - 1)
        let wordsLine = manager.lineFragmentRect(forGlyphAt: wordsEnd, effectiveRange: nil)
        let placeLine = manager.lineFragmentRect(forGlyphAt: place, effectiveRange: nil)
        onWordsLine = abs(wordsLine.minY - placeLine.minY) < 0.5
      }
      return TextCopy(lines: lines, placeX: placeX, placeOnWordsLine: onWordsLine)
    }

    /// The title grown to a touch target where the cell has room, inside the cell, and cut back at any of the guest's
    /// buttons it would reach (grown again the other way where that leaves room).
    private func touchArea(of title: CGRect) -> CGRect {
      let side = Self.minimumTouchTarget
      var area = title.insetBy(dx: min(0, (title.width - side) / 2), dy: min(0, (title.height - side) / 2))
      // Moved, not cut, at the cell's edges, so it stays a target tall while the cell is.
      if area.maxY > bounds.maxY { area.origin.y = max(bounds.minY, min(title.minY, bounds.maxY - area.height)) }
      if area.minY < bounds.minY { area.origin.y = bounds.minY }
      area = area.intersection(bounds)
      for button in actionButtons {
        let other = button.convert(button.bounds, to: self)
        guard other.intersects(area) else { continue }
        if other.minY >= title.maxY - 0.5 {
          let bottom = other.minY
          area.origin.y = max(bounds.minY, min(title.minY, bottom - side))
          area.size.height = bottom - area.minY
        } else if other.maxY <= title.minY + 0.5 {
          let top = other.maxY
          area.size.height = min(bounds.maxY, max(title.maxY, top + side)) - top
          area.origin.y = top
        } else if other.minX >= title.maxX - 0.5 {
          area.size.width = other.minX - area.minX
        } else if other.maxX <= title.minX + 0.5 {
          area.size.width = area.maxX - other.maxX
          area.origin.x = other.maxX
        }
      }
      return area
    }

    // MARK: placing

    private var wordConstraints: [NSLayoutConstraint] = []
    private weak var wordGuide: UILayoutGuide?
    private var markConstraints: [NSLayoutConstraint] = []
    private weak var markSlot: UILayoutGuide?
    private lazy var markOnFirstLine = mark.centerYAnchor.constraint(equalTo: wordsLabel.topAnchor)
    private lazy var buttonsOnFirstLine = buttons.centerYAnchor.constraint(equalTo: wordsLabel.topAnchor)
    private var buttonsBeside: [NSLayoutConstraint] = []
    private var buttonsUnder: [NSLayoutConstraint] = []
    private weak var buttonMargins: UILayoutGuide?
    private lazy var disclosureOnFirstLine = disclosure.centerYAnchor.constraint(equalTo: wordsLabel.topAnchor)
    private var disclosureAtEnd: NSLayoutConstraint?
    private lazy var timeLeading = timeLabel.leadingAnchor.constraint(equalTo: wordsLabel.leadingAnchor)
    private lazy var timeWidth = timeLabel.widthAnchor.constraint(equalToConstant: 0)
    private lazy var timeOnFirstLine = timeLabel.firstBaselineAnchor.constraint(equalTo: wordsLabel.firstBaselineAnchor)
    private lazy var timeOverWords = timeLabel.bottomAnchor.constraint(equalTo: wordsLabel.topAnchor)

    /// The words over the content's label, across to its trailing margin so they wrap where it does (as
    /// `LineBlockCell.pinWords`); a timed guest's leading text in the column before them, on their first line (from the
    /// accessibility sizes on the line above them, where they start); the mark centred across on the slot and down on
    /// the words' first line; the buttons in their room. Each remade when the content view gives a new guide.
    private func pin(firstLineMiddle: CGFloat, room: ButtonRoom, leadingColumn: CGFloat, timeAbove: Bool) {
      guard let content = contentView as? UIListContentView, let words = content.textLayoutGuide else { return }
      if words !== wordGuide {
        NSLayoutConstraint.deactivate(wordConstraints)
        wordConstraints = [
          wordsLabel.leadingAnchor.constraint(equalTo: words.leadingAnchor),
          wordsLabel.trailingAnchor.constraint(equalTo: content.layoutMarginsGuide.trailingAnchor),
          wordsLabel.topAnchor.constraint(equalTo: words.topAnchor),
        ]
        NSLayoutConstraint.activate(wordConstraints)
        wordGuide = words
      }
      let timeOffset = timeAbove ? 0 : -(leadingColumn + Self.leadingTextSpacing)
      if abs(timeLeading.constant - timeOffset) > 0.01 { timeLeading.constant = timeOffset }
      if abs(timeWidth.constant - leadingColumn) > 0.01 { timeWidth.constant = leadingColumn }
      NSLayoutConstraint.deactivate(timeAbove ? [timeOnFirstLine] : [timeOverWords])
      NSLayoutConstraint.activate([timeLeading, timeWidth, timeAbove ? timeOverWords : timeOnFirstLine])
      if let slot = content.imageLayoutGuide, slot !== markSlot {
        NSLayoutConstraint.deactivate(markConstraints)
        markConstraints = [mark.centerXAnchor.constraint(equalTo: slot.centerXAnchor), markOnFirstLine]
        NSLayoutConstraint.activate(markConstraints)
        markSlot = slot
      }
      // The mark's image is centred on the line's middle: its dot or circle is where the image has it.
      let imageMiddle = (mark.image?.size.height ?? 0) / 2
      let markOffset = firstLineMiddle + imageMiddle - markCentreInImage.y
      if abs(markOnFirstLine.constant - markOffset) > 0.01 { markOnFirstLine.constant = markOffset }
      if abs(buttonsOnFirstLine.constant - firstLineMiddle) > 0.01 { buttonsOnFirstLine.constant = firstLineMiddle }

      let margins = content.layoutMarginsGuide
      if margins !== buttonMargins {
        NSLayoutConstraint.deactivate(buttonsBeside + buttonsUnder)
        buttonsBeside = [buttons.trailingAnchor.constraint(equalTo: margins.trailingAnchor), buttonsOnFirstLine]
        buttonsUnder = [
          buttons.leadingAnchor.constraint(equalTo: wordsLabel.leadingAnchor),
          buttons.topAnchor.constraint(equalTo: margins.bottomAnchor),
        ]
        buttonMargins = margins
      }
      // Beside, the buttons end where the other rows' words end, or before the chevron, which ends there: the room was
      // added to the margin.
      if let trailing = buttonsBeside.first, abs(trailing.constant - room.trailing) > 0.01 { trailing.constant = room.trailing }
      let under = room.bottom > 0
      NSLayoutConstraint.deactivate(under ? buttonsBeside : buttonsUnder)
      NSLayoutConstraint.activate(under ? buttonsUnder : buttonsBeside)

      if disclosureAtEnd?.secondItem !== margins {
        disclosureAtEnd?.isActive = false
        disclosureAtEnd = disclosure.trailingAnchor.constraint(equalTo: margins.trailingAnchor)
        disclosureAtEnd?.isActive = true
        disclosureOnFirstLine.isActive = true
      }
      let end = room.trailing + room.disclosure
      if let atEnd = disclosureAtEnd, abs(atEnd.constant - end) > 0.01 { atEnd.constant = end }
      if abs(disclosureOnFirstLine.constant - firstLineMiddle) > 0.01 { disclosureOnFirstLine.constant = firstLineMiddle }

      // A row with a tap is a touch target, never shorter. Under the list's own height for the cell, so it never
      // fights the height the list gives it while it measures.
      if guest?.tap != nil, minimumHeight?.firstItem !== content {
        minimumHeight?.isActive = false
        let height = content.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.minimumTouchTarget)
        height.priority = .required - 1
        minimumHeight = height
      }
      minimumHeight?.isActive = guest?.tap != nil
    }

    // MARK: the marks

    /// How his to-do's circle is sized in the slot.
    private static let todoSlot = UIImage.SymbolConfiguration(textStyle: .body, scale: .medium)

    /// A kind's marks: the image his row of that kind puts in the slot (so the words take its column), the size
    /// reserved for it when not the system's own choice, the image drawn on the first line (nil: none drawn), and
    /// where its circle or dot is centred in that image; nil for a line, which has none.
    private static func marks(for kind: GuestRow.Kind, traits: UITraitCollection)
      -> (
        slot: UIImage?, slotConfiguration: UIImage.SymbolConfiguration?, slotReserved: CGSize?, drawn: UIImage?,
        centre: CGPoint
      )?
    {
      switch kind {
      case .todo:
        // His to-do's circle is `circle` at the body's style (`TodoBlockCell`); the guest's is the system's dashed one.
        let drawn = UIImage(systemName: "circle.dashed", withConfiguration: todoSlot.withTraitCollection(traits))
        let size = drawn?.size ?? .zero
        return (UIImage(systemName: "circle"), todoSlot, nil, drawn, CGPoint(x: size.width / 2, y: size.height / 2))
      case .bullet:
        let dot = dashedDot(traits: traits)
        return (dot.image, nil, nil, dot.image, dot.centre)
      case .line:
        return nil
      case .timed:
        // A to-do's circle in the slot, unseen, and none drawn: the leading text starts where a to-do's words start.
        return (UIImage(systemName: "circle"), todoSlot, nil, nil, .zero)
      case .label:
        // The circle's width as the system reserves it, but no more height than the footnote words: the body's would
        // make the row taller than its words at the accessibility sizes.
        let words = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traits)
        return (UIImage(systemName: "circle"), todoSlot, CGSize(width: 0, height: ceil(words.lineHeight)), nil, .zero)
      }
    }

    /// A small dashed dot where a bullet has its dot, in an image the size of a bullet's column
    /// (`TextBlockCell.markerImage`): as wide as the widest number, a line of the body's text tall, the bullet drawn at
    /// its trailing edge. The dot is centred where the bullet glyph's ink is.
    private static func dashedDot(traits: UITraitCollection) -> (image: UIImage, centre: CGPoint) {
      let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
      let width = ceil(("99." as NSString).size(withAttributes: [.font: font]).width)
      let size = CGSize(width: width, height: ceil(font.lineHeight))
      let bullet = bulletInk(font: font)
      // The bullet is drawn right-aligned with its baseline at the font's ascender from the image's top.
      let centre = CGPoint(x: width - bullet.advance + bullet.ink.midX, y: font.ascender - bullet.ink.midY)
      let dot = UIImage(
        systemName: "circle.dashed",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: font.pointSize * 0.5, weight: .semibold))
      let image = UIGraphicsImageRenderer(size: size).image { _ in
        guard let dot else { return }
        dot.withTintColor(.black).draw(
          in: CGRect(
            x: centre.x - dot.size.width / 2, y: centre.y - dot.size.height / 2, width: dot.size.width,
            height: dot.size.height))
      }
      return (image.withRenderingMode(.alwaysTemplate), centre)
    }

    /// The bullet glyph's advance, and its ink's bounds above its baseline (y up).
    private static func bulletInk(font: UIFont) -> (advance: CGFloat, ink: CGRect) {
      let ctFont = font as CTFont
      var character: UniChar = 0x2022
      var glyph: CGGlyph = 0
      guard CTFontGetGlyphsForCharacters(ctFont, &character, &glyph, 1) else {
        let advance = ("•" as NSString).size(withAttributes: [.font: font]).width
        return (advance, CGRect(x: 0, y: 0, width: advance, height: font.xHeight))
      }
      var bounds = CGRect.zero
      CTFontGetBoundingRectsForGlyphs(ctFont, .default, &glyph, &bounds, 1)
      var advance = CGSize.zero
      CTFontGetAdvancesForGlyphs(ctFont, .default, &glyph, &advance, 1)
      return (advance.width, bounds)
    }
  }
#endif
