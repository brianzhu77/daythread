#if canImport(UIKit)
  import UIKit

  /// Where the parts of a to-do row's marks line lie, read from a copy of the label's layout: the list content view
  /// draws the marks as one secondary label, whose layout cannot be asked.
  struct MarksReplica {
    struct Rects: Equatable {
      /// The first paragraph's lines (the marks before "\n"); nil when it is empty.
      var marks: CGRect?
      /// The attachment's glyph.
      var repeatMark: CGRect?
      /// The `Blocked by` paragraph, all its lines.
      var blockedBy: CGRect?
    }

    /// The words the `Blocked by` paragraph begins with (`Blockers.words`): it is the marks line's last paragraph, and
    /// its only one when the row has no other mark.
    private static let blockedByWords = "Blocked by"

    /// The label's layout replayed in TextKit 2: one container `width` wide, no line fragment padding; a truncating
    /// mode with `numberOfLines` 0 laid out `.byWordWrapping`, `lineBreakStrategy` `.standard` (as UILabel applies);
    /// rects in the text's own space (origin at the first line's top-left).
    static func rects(
      of marks: NSAttributedString, width: CGFloat, lineBreakMode: NSLineBreakMode, numberOfLines: Int
    ) -> Rects {
      guard marks.length > 0, width > 0 else { return Rects() }
      let layout = Layout(of: marks, width: width, lineBreakMode: lineBreakMode, numberOfLines: numberOfLines)
      let storage = layout.storage
      let manager = layout.manager
      let whole = NSRange(location: 0, length: marks.length)

      // The paragraphs as `TodoBlockCell.marksText` builds them: the marks, then "\n" and `Blocked by`. A blocker's
      // title is the server's as typed and may hold a line break, so a line that begins with `Blocked by` is the
      // paragraph whole; otherwise the first line break ends the marks (no mark's own words hold one).
      let string = marks.string as NSString
      let blockedStart: Int?
      let marksEnd: Int
      if string.hasPrefix(blockedByWords) {
        (blockedStart, marksEnd) = (0, 0)
      } else {
        let newline = string.range(of: "\n")
        blockedStart = newline.location != NSNotFound ? newline.location + 1 : nil
        marksEnd = newline.location != NSNotFound ? newline.location : string.length
      }
      var attachment: Int?
      marks.enumerateAttribute(.attachment, in: whole) { value, range, stop in
        guard value != nil else { return }
        attachment = range.location
        stop.pointee = true
      }

      var rects = Rects()
      manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) {
        fragment in
        guard let paragraph = fragment.textElement?.elementRange else { return true }
        let start = storage.offset(from: storage.documentRange.location, to: paragraph.location)
        let origin = fragment.layoutFragmentFrame.origin
        for line in fragment.textLineFragments {
          let first = start + line.characterRange.location
          let range = NSRange(location: first, length: line.characterRange.length)
          // A line of nothing but spaces draws nothing; it adds nothing to a rect.
          guard let words = wordsBounds(of: line) else { continue }
          let bounds = words.offsetBy(dx: origin.x, dy: origin.y)
          if first < marksEnd { rects.marks = rects.marks.map { $0.union(bounds) } ?? bounds }
          if let blockedStart, first >= blockedStart {
            rects.blockedBy = rects.blockedBy.map { $0.union(bounds) } ?? bounds
          }
          if let attachment, NSLocationInRange(attachment, range),
            let location = storage.location(storage.documentRange.location, offsetBy: attachment)
          {
            let frame = fragment.frameForTextAttachment(at: location)
            if !frame.isEmpty { rects.repeatMark = frame.offsetBy(dx: origin.x, dy: origin.y) }
          }
        }
        return true
      }
      return rects
    }

    /// A line's typographic box without the spaces that end it: a wrapped line keeps the space it broke at, which
    /// draws nothing (and TextKit counts it in the line's width, up to the container's). The box ends at the
    /// rightmost caret position among the line's other characters, so a right-to-left word anywhere in it (its
    /// visual right edge is where it begins) is still covered. The marks' paragraphs run left to right: each begins
    /// with a mark's words or `Blocked by`. Nil for a line of nothing but spaces (or none at all).
    ///
    /// Down, the box runs from the line's top to its descent, ascent to descent of the line's font: TextKit sets the
    /// leading below a line, inside its typographic bounds, and a control ends where the words do. Between lines the
    /// leading stays inside a paragraph's union; below the last it is not the paragraph's. With a negative leading
    /// (axXXXLarge) the box is still ascent to descent, a little taller than the line's pitch.
    private static func wordsBounds(of line: NSTextLineFragment) -> CGRect? {
      let range = line.characterRange
      var bounds = line.typographicBounds
      if range.length > 0, let font = line.attributedString.attribute(.font, at: range.location, effectiveRange: nil) as? UIFont {
        bounds.size.height = font.ascender - font.descender
      }
      let string = line.attributedString.string as NSString
      var end = NSMaxRange(range)
      while end > range.location, let scalar = Unicode.Scalar(string.character(at: end - 1)),
        CharacterSet.whitespacesAndNewlines.contains(scalar)
      {
        end -= 1
      }
      guard end > range.location else { return nil }
      guard end < NSMaxRange(range) else { return bounds }
      var right = bounds.minX
      for index in range.location...end { right = max(right, line.locationForCharacter(at: index).x) }
      return CGRect(x: bounds.minX, y: bounds.minY, width: min(bounds.width, right - bounds.minX), height: bounds.height)
    }

    /// The marks laid out as `rects` lays them out, made and let go with each call.
    struct Layout {
      let storage = NSTextContentStorage()
      let manager = NSTextLayoutManager()

      /// Only the configuration measured (M1) is replayed: the marks label as `UIListContentConfiguration` sets it,
      /// `numberOfLines` 0 and `.byTruncatingTail`. A label limited in lines cuts its last line where TextKit's
      /// `maximumNumberOfLines` drops it, and that was never measured against the ink.
      init(of marks: NSAttributedString, width: CGFloat, lineBreakMode: NSLineBreakMode, numberOfLines: Int) {
        if numberOfLines != 0 || lineBreakMode != .byTruncatingTail {
          assertionFailure(
            "MarksReplica replays only the measured label (numberOfLines 0, .byTruncatingTail), not numberOfLines"
              + " \(numberOfLines) and line break mode \(lineBreakMode.rawValue)")
        }
        let text = NSMutableAttributedString(attributedString: marks)
        let whole = NSRange(location: 0, length: text.length)
        // A label wraps by word whatever its truncating mode when it may take any number of lines, and cuts only a
        // last line that does not fit; TextKit would lay a truncating paragraph on one line.
        let mode = numberOfLines == 0 && MarksReplica.truncates(lineBreakMode) ? NSLineBreakMode.byWordWrapping : lineBreakMode
        text.enumerateAttribute(.paragraphStyle, in: whole) { value, range, _ in
          let style =
            (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
          style.lineBreakMode = mode
          style.lineBreakStrategy = .standard
          text.addAttribute(.paragraphStyle, value: style, range: range)
        }
        let container = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = numberOfLines
        manager.textContainer = container
        storage.addTextLayoutManager(manager)
        storage.attributedString = text
        manager.ensureLayout(for: manager.documentRange)
      }
    }

    /// The width available to the label: from the secondary guide's leading edge to the content view's trailing
    /// layout margin (as `pinWords` takes the words' width).
    @MainActor
    static func availableWidth(in content: UIListContentView) -> CGFloat? {
      guard let guide = content.secondaryTextLayoutGuide else { return nil }
      let text = guide.layoutFrame
      let margins = content.layoutMarginsGuide.layoutFrame
      return content.effectiveUserInterfaceLayoutDirection == .rightToLeft
        ? text.maxX - margins.minX : margins.maxX - text.minX
    }

    private static func truncates(_ mode: NSLineBreakMode) -> Bool {
      switch mode {
      case .byTruncatingHead, .byTruncatingMiddle, .byTruncatingTail: true
      default: false
      }
    }
  }
#endif
