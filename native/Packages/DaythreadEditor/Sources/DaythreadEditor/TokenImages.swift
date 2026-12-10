#if canImport(UIKit)
  import UIKit

  /// The pictures a line's tokens are drawn with, kept by everything that changes them, so a configure or a keystroke
  /// that draws the same pill draws no image (M6). Main actor. Kept up to 16 MB of pixels (width × height × scale² × 4);
  /// emptied whole when a new image would pass that, and on a memory warning.
  @MainActor
  enum TokenImages {
    /// The most bytes of pixels kept at once.
    static let limit = 16 * 1024 * 1024
    /// Images drawn since launch, of every kind (tests read it).
    private(set) static var drawn = 0
    /// The bytes of pixels kept now (tests read it).
    private(set) static var keptBytes = 0

    private static var kept: [Key: UIImage] = [:]
    private static var memoryWarnings: NSObjectProtocol?

    /// What makes two pictures the same: everything that changes a pixel of it (Correction 8).
    private struct Key: Hashable {
      enum Kind: Hashable { case pill, words, blank }
      let kind: Kind
      let text: String
      let fontName: String
      let pointSize: CGFloat
      /// The words' colour resolved in the traits, RGBA.
      let color: [CGFloat]
      let struck: Bool
      let underlined: Bool
      /// The picture's size in pixels.
      let width: Int
      let height: Int
      let scale: CGFloat
      let style: UIUserInterfaceStyle
      let contrast: UIAccessibilityContrast
      let direction: UITraitEnvironmentLayoutDirection
    }

    /// What a run's attributes say of how its words are drawn, its colour resolved in `traits`.
    private struct Look {
      let font: UIFont
      let color: UIColor
      let struck: Bool
      let underlined: Bool

      init(_ attributes: [NSAttributedString.Key: Any], traits: UITraitCollection) {
        font =
          attributes[.font] as? UIFont ?? UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
        color = (attributes[.foregroundColor] as? UIColor ?? .label).resolvedColor(with: traits)
        struck = (attributes[.strikethroughStyle] as? Int ?? 0) != 0
        underlined = (attributes[.underlineStyle] as? Int ?? 0) != 0
      }

      var rgba: [CGFloat] {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
          return color.cgColor.components ?? []
        }
        return [red, green, blue, alpha]
      }
    }

    /// A date chip's pill (Ruling 3): `label` in `attributes` (the run's font, colour, strike), the `calendar` symbol on
    /// the leading side of `direction`, at most `maxWidth` wide, as tall as the words' line.
    static func pill(
      _ label: String, attributes: [NSAttributedString.Key: Any], maxWidth: CGFloat, traits: UITraitCollection
    ) -> UIImage {
      let look = Look(attributes, traits: traits)
      var wordsAttributes: [NSAttributedString.Key: Any] = [.font: look.font, .foregroundColor: look.color]
      if look.struck { wordsAttributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
      let labelWords = NSAttributedString(string: label, attributes: wordsAttributes)
      let symbol = UIImage(
        systemName: "calendar", withConfiguration: UIImage.SymbolConfiguration(font: look.font, scale: .small))
      let symbolSize = symbol?.size ?? .zero
      let natural = pillPadding + symbolSize.width + symbolGap + ceil(labelWords.size().width) + pillPadding
      // As tall as the words' line, to the pixel below: a renderer rounds an image's size up to its pixels, and a pill
      // taller than the line by that fraction made a line holding only the pill taller than a line of words (measured
      // at the largest size: 63.33 points against 62).
      let pixelScale = displayScale(of: traits)
      let lineHeight = floor((look.font.ascender - look.font.descender) * pixelScale) / pixelScale
      let size = CGSize(width: max(min(ceil(natural), floor(maxWidth)), 1), height: lineHeight)
      let key = makeKey(.pill, label, look, size: size, traits: traits)
      if let image = kept[key] { return image }
      let rightToLeft = traits.layoutDirection == .rightToLeft
      let fill = UIColor.tertiarySystemFill.resolvedColor(with: traits)
      let ink = UIColor.secondaryLabel.resolvedColor(with: traits)
      // The line's baseline in the image: its bottom is at the font's descender (`InlineTextStorage.pill`).
      let baseline = size.height + look.font.descender
      let image = render(size, traits: traits) {
        fill.setFill()
        UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: pillRadius).fill()
        let symbolX = rightToLeft ? size.width - pillPadding - symbolSize.width : pillPadding
        if let symbol {
          // On the words' baseline, as the web's icon sits in its line; centred when the symbol says no baseline.
          let symbolY =
            symbol.baselineOffsetFromBottom.map { baseline - (symbolSize.height - $0) }
            ?? (size.height - symbolSize.height) / 2
          symbol.withTintColor(ink, renderingMode: .alwaysOriginal).draw(
            in: CGRect(origin: CGPoint(x: symbolX, y: symbolY), size: symbolSize))
        }
        let wordsWidth = max(size.width - 2 * pillPadding - symbolSize.width - symbolGap, 0)
        let wordsX = rightToLeft ? pillPadding : pillPadding + symbolSize.width + symbolGap
        let wordsY = baseline - look.font.ascender
        drawCut(labelWords, in: CGRect(x: wordsX, y: wordsY, width: wordsWidth, height: size.height - wordsY))
      }
      keep(image, for: key)
      return image
    }

    /// Another token's picture of its words (as before 1f.3a), kept the same way.
    static func words(_ words: NSAttributedString, maxWidth: CGFloat, traits: UITraitCollection) -> UIImage {
      let attributes = words.length > 0 ? words.attributes(at: 0, effectiveRange: nil) : [:]
      let look = Look(attributes, traits: traits)
      let measured = words.size()
      let size = CGSize(width: max(min(ceil(measured.width), floor(maxWidth)), 1), height: ceil(measured.height))
      let key = makeKey(.words, words.string, look, size: size, traits: traits)
      if let image = kept[key] { return image }
      let image = render(size, traits: traits) {
        drawCut(words, in: CGRect(origin: .zero, size: size))
      }
      keep(image, for: key)
      return image
    }

    /// A clear image of `size`, for `InlineTextStorage.measure`.
    static func blank(_ size: CGSize, traits: UITraitCollection) -> UIImage {
      let scale = displayScale(of: traits)
      let key = Key(
        kind: .blank, text: "", fontName: "", pointSize: 0, color: [], struck: false, underlined: false,
        width: pixels(size.width, scale), height: pixels(size.height, scale), scale: scale, style: .unspecified,
        contrast: .unspecified, direction: .unspecified)
      if let image = kept[key] { return image }
      let image = render(size, traits: traits) {}
      keep(image, for: key)
      return image
    }

    /// Forgets every kept image (tests, and M5's cold draws).
    static func forgetAll() {
      kept.removeAll()
      keptBytes = 0
    }

    // MARK: drawing

    /// The web's `padding: 1px 4px` across, and `margin-right: 3px` after its icon (`styles.css:916-918`).
    private static let pillPadding: CGFloat = 4
    private static let symbolGap: CGFloat = 3
    /// `--radius-tight`.
    private static let pillRadius: CGFloat = 4

    private static func makeKey(
      _ kind: Key.Kind, _ text: String, _ look: Look, size: CGSize, traits: UITraitCollection
    ) -> Key {
      let scale = displayScale(of: traits)
      return Key(
        kind: kind, text: text, fontName: look.font.fontName, pointSize: look.font.pointSize, color: look.rgba,
        struck: look.struck, underlined: look.underlined, width: pixels(size.width, scale),
        height: pixels(size.height, scale), scale: scale, style: traits.userInterfaceStyle,
        contrast: traits.accessibilityContrast, direction: traits.layoutDirection)
    }

    private static func displayScale(of traits: UITraitCollection) -> CGFloat {
      traits.displayScale > 0 ? traits.displayScale : UIGraphicsImageRendererFormat.preferred().scale
    }

    private static func pixels(_ points: CGFloat, _ scale: CGFloat) -> Int { Int((points * scale).rounded(.up)) }

    /// Words cut at the end with `…` when they are wider than `rect`.
    private static func drawCut(_ words: NSAttributedString, in rect: CGRect) {
      let shown = NSMutableAttributedString(attributedString: words)
      let paragraph = NSMutableParagraphStyle()
      paragraph.lineBreakMode = .byTruncatingTail
      shown.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: shown.length))
      shown.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
    }

    /// Draws one image in `traits` (its scale, and the colours its words resolve to), and counts it.
    private static func render(_ size: CGSize, traits: UITraitCollection, _ body: () -> Void) -> UIImage {
      drawn += 1
      let format = UIGraphicsImageRendererFormat.preferred()
      format.scale = displayScale(of: traits)
      format.opaque = false
      var image = UIImage()
      traits.performAsCurrent {
        image = UIGraphicsImageRenderer(size: size, format: format).image { _ in body() }
      }
      return image
    }

    private static func keep(_ image: UIImage, for key: Key) {
      watchMemoryWarnings()
      let bytes = key.width * key.height * 4
      guard bytes <= limit else { return }
      if keptBytes + bytes > limit { forgetAll() }
      kept[key] = image
      keptBytes += bytes
    }

    private static func watchMemoryWarnings() {
      guard memoryWarnings == nil else { return }
      memoryWarnings = NotificationCenter.default.addObserver(
        forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
      ) { _ in MainActor.assumeIsolated { forgetAll() } }
    }
  }
#endif
