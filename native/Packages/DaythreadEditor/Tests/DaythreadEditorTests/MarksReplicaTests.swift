#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  // M1 and M2 (docs/design/native-phase-1.md §18.2): whether `MarksReplica`'s rects lie where the marks' label
  // draws its ink, and how tall the band under a row's words is at each text size.

  /// The day these tests are drawn on: a Thursday.
  private let today = "2026-11-26"

  // The row fixtures of `RowMarksTests`, which keeps them private to its file.

  private func todo(
    _ id: String, title: String = "A to-do", deadlineOn: String? = nil, attentionOn: String? = nil,
    createdOn: String? = nil
  ) -> JSONValue {
    var object = JSONObject()
    object["id"] = .string(id)
    object["title"] = .string(title)
    object["status"] = .string("open")
    object["paused"] = .bool(false)
    object["deadlineOn"] = deadlineOn.map { .string($0) } ?? .null
    object["attentionOn"] = attentionOn.map { .string($0) } ?? .null
    if let createdOn { object["createdOn"] = .string(createdOn) }
    return .object(object)
  }

  private func row(_ id: String, _ taskId: String, _ words: String, role: String = "plan", planDate: String? = today)
    -> Block
  {
    var props = JSONObject()
    props["taskId"] = .string(taskId)
    props["role"] = .string(role)
    if let planDate { props["planDate"] = .string(planDate) }
    return block(id, "task", props, text: words)
  }

  private func weekly(_ taskId: String) -> JSONValue {
    var object = JSONObject()
    object["id"] = .string("r-\(taskId)")
    object["taskId"] = .string(taskId)
    object["slot"] = .string(today)
    object["start"] = .string(today)
    object["every"] = .string("week")
    object["interval"] = .number("1")
    object["from"] = .string("schedule")
    return .object(object)
  }

  private func draft(carrying taskIds: [String]) throws -> Page {
    let items = taskIds.map { #"{"id":"i-\#($0)","taskId":"\#($0)","state":"applied"}"# }.joined(separator: ",")
    var object = JSONObject()
    object["id"] = .string("draft:day:\(today)")
    object["type"] = .string("draft")
    object["date"] = .null
    object["title"] = .string("")
    object["document"] = .string(#"{"status":"ready","items":[\#(items)],"moreOpen":[]}"#)
    return try #require(Page(.object(object)))
  }

  private func link(blocked: String, blocker: String) -> JSONValue {
    var object = JSONObject()
    object["blockedId"] = .string(blocked)
    object["blockerId"] = .string(blocker)
    return .object(object)
  }

  /// A page of its own holding a row of each blocker (a to-do whose id begins `b-`): a link is in force only while its
  /// blocker has a row on a live page (`TodoIndex.readBlockers`), and today's page shows only the rows measured.
  private func errands(_ tasks: [JSONValue]) throws -> [Page] {
    let ids = tasks.compactMap { $0.objectValue?["id"]?.stringValue }.filter { $0.hasPrefix("b-") }
    guard !ids.isEmpty else { return [] }
    return [try makePage(ids.map { row("e-\($0)", $0, "A blocker", planDate: nil) }, id: "errands")]
  }

  /// A text size the marks are measured at: a content size, with or without the bold-text weight.
  struct MarksTextSize: Sendable, CustomTestStringConvertible {
    let category: UIContentSizeCategory
    var bold = false

    var testDescription: String {
      let name =
        switch category {
        case .large: "large"
        case .extraExtraExtraLarge: "xxxLarge"
        case .accessibilityMedium: "axMedium"
        case .accessibilityExtraExtraExtraLarge: "axXXXLarge"
        default: category.rawValue
        }
      return bold ? name + "+bold" : name
    }

    static let measured: [MarksTextSize] = [
      MarksTextSize(category: .large), MarksTextSize(category: .extraExtraExtraLarge),
      MarksTextSize(category: .accessibilityMedium), MarksTextSize(category: .accessibilityExtraExtraExtraLarge),
      MarksTextSize(category: .large, bold: true),
    ]
  }

  /// A window width the marks are measured at, and its size class.
  enum MarksWidth: Sendable, CaseIterable, CustomTestStringConvertible {
    case compact320, compact390, regular820

    var points: CGFloat {
      switch self {
      case .compact320: 320
      case .compact390: 390
      case .regular820: 820
      }
    }
    var regular: Bool { self == .regular820 }
    var testDescription: String {
      switch self {
      case .compact320: "320"
      case .compact390: "390"
      case .regular820: "820 regular"
      }
    }
  }

  /// The part of the marks a control stands on.
  private enum Part: CustomStringConvertible {
    case repeatMark, blockedBy
    var description: String { self == .repeatMark ? "repeat" : "blockedBy" }
  }

  /// The colour the measured range is drawn in, the rest being clear.
  private let sentinel = UIColor(red: 1, green: 0, blue: 1, alpha: 1)

  extension OnScreen {
    @MainActor
    @Suite struct MarksReplicaTests {
      // MARK: the screen

      /// A day page of `blocks` at `size` and `width`, every row on screen.
      private func showing(
        _ blocks: [Block], tasks: [JSONValue], size: MarksTextSize, width: MarksWidth, safeArea: CGFloat = 0,
        height: CGFloat = 3000, pages: [Page] = [], rest: [(String, JSONValue)] = []
      ) throws -> Screen {
        let screen = try Screen.editing(
          blocks, tasks: tasks, width: width.points, height: height, safeArea: safeArea, category: size.category,
          today: today, pages: pages + (try errands(tasks)), rest: rest)
        if size.bold { screen.window.traitOverrides.legibilityWeight = .bold }
        if width.regular { screen.window.traitOverrides.horizontalSizeClass = .regular }
        screen.window.layoutIfNeeded()
        screen.list.layoutIfNeeded()
        return screen
      }

      private func todoCell(_ screen: Screen, _ item: Int) throws -> TodoBlockCell {
        let cell = try #require(try screen.cell(item) as? TodoBlockCell, "row \(item) is not a to-do")
        #expect(!cell.isHidden, "row \(item)'s cell is one the list keeps hidden")
        return cell
      }

      // MARK: what the cell draws

      /// What the measurement reads off one cell: its configuration, the label it draws the marks with, the guide,
      /// and the replica's answer for them.
      private struct Drawn {
        let content: UIListContentView
        let marks: NSAttributedString
        let label: UILabel
        let guide: UILayoutGuide
        let width: CGFloat
        let lineBreakMode: NSLineBreakMode
        let numberOfLines: Int
        let rects: MarksReplica.Rects
        let font: UIFont
      }

      /// The cell's secondary label, found as the one label of its content view whose string is the marks'; asserted
      /// to hold `string`, so the test says which label it measured.
      private func drawn(_ cell: TodoBlockCell, expecting string: String) throws -> Drawn {
        let content = try #require(cell.contentView as? UIListContentView)
        let configuration = try #require(cell.contentConfiguration as? UIListContentConfiguration)
        let marks = try #require(configuration.secondaryAttributedText, "the row draws no marks")
        #expect(marks.string == string, "the row's marks")
        let labels = allLabels(in: content).filter { $0.attributedText?.string == marks.string }
        #expect(labels.count == 1, "one label draws the marks, not \(labels.count)")
        let label = try #require(labels.first)
        #expect(label.attributedText?.string == string, "the label measured is the marks' label")
        let guide = try #require(content.secondaryTextLayoutGuide)
        let width = try #require(MarksReplica.availableWidth(in: content))
        let properties = configuration.secondaryTextProperties
        let rects = MarksReplica.rects(
          of: marks, width: width, lineBreakMode: properties.lineBreakMode, numberOfLines: properties.numberOfLines)
        let font = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: cell.traitCollection)
        return Drawn(
          content: content, marks: marks, label: label, guide: guide, width: width,
          lineBreakMode: properties.lineBreakMode, numberOfLines: properties.numberOfLines, rects: rects, font: font)
      }

      private func allLabels(in view: UIView) -> [UILabel] {
        view.subviews.flatMap { ($0 as? UILabel).map { [$0] } ?? [] + allLabels(in: $0) }
      }

      /// The label's settings as read back, printed once per screen.
      private func printSettings(_ drawn: Drawn, _ tag: String) {
        let style = drawn.marks.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        let labelFrame = drawn.label.convert(drawn.label.bounds, to: drawn.content)
        print(
          "M1: settings \(tag): configuration lineBreakMode=\(name(drawn.lineBreakMode))"
            + " numberOfLines=\(drawn.numberOfLines); label lineBreakMode=\(name(drawn.label.lineBreakMode))"
            + " numberOfLines=\(drawn.label.numberOfLines) lineBreakStrategy=\(drawn.label.lineBreakStrategy.rawValue)"
            + " (standard=\(NSParagraphStyle.LineBreakStrategy.standard.rawValue))"
            + " preferredMaxLayoutWidth=\(f(drawn.label.preferredMaxLayoutWidth)); marks paragraph style="
            + (style.map { "mode \(name($0.lineBreakMode)) strategy \($0.lineBreakStrategy.rawValue)" } ?? "none")
            + "; label frame \(f(labelFrame)) guide \(f(drawn.guide.layoutFrame)) available \(f(drawn.width));"
            + " footnote \(f(drawn.font.pointSize)) ascender \(f(drawn.font.ascender)) descender"
            + " \(f(drawn.font.descender)) leading \(f(drawn.font.leading)) lineHeight \(f(drawn.font.lineHeight))")
      }

      private func name(_ mode: NSLineBreakMode) -> String {
        switch mode {
        case .byWordWrapping: "byWordWrapping"
        case .byCharWrapping: "byCharWrapping"
        case .byClipping: "byClipping"
        case .byTruncatingHead: "byTruncatingHead"
        case .byTruncatingTail: "byTruncatingTail"
        case .byTruncatingMiddle: "byTruncatingMiddle"
        @unknown default: "unknown"
        }
      }

      // MARK: the ink

      /// The bounding box, in the guide's space, of what the label draws of `range` when only that range has a colour:
      /// the label re-given the marks with `range` in the sentinel colour and the rest clear, drawn as the screen draws
      /// its layer at the screen's scale, then put back.
      ///
      /// `colour`: also every opaque pixel of another colour, for a colour emoji, which is drawn in its own colours
      /// whatever the text's colour (the rest of the marks being clear, only the target range's emoji can draw).
      private func ink(of drawn: Drawn, range: NSRange, colour: Bool = false) throws -> CGRect? {
        let label = drawn.label
        let original = try #require(label.attributedText)
        label.attributedText = painted(original, range)
        defer { label.attributedText = original }
        #expect(label.attributedText?.string == original.string)
        label.setNeedsDisplay()
        label.layer.displayIfNeeded()

        let scale = try #require(label.window?.screen.scale)
        let image = rendered(bounds: label.bounds, scale: scale) { label.layer.render(in: $0) }
        guard let inLabel = try inkBounds(image, scale: scale, colour: colour) else { return nil }
        let inContent = label.convert(inLabel, to: drawn.content)
        return inContent.offsetBy(dx: -drawn.guide.layoutFrame.minX, dy: -drawn.guide.layoutFrame.minY)
      }

      /// The same, drawn by the replica's own TextKit 2 layout instead of the label, in the text's space: where it
      /// agrees with the label's ink, the two laid the range out alike, and what is left between the ink and the rect
      /// is the glyphs' own margins, not the layout.
      private func replicaInk(of drawn: Drawn, range: NSRange, colour: Bool = false) throws -> CGRect? {
        let layout = MarksReplica.Layout(
          of: painted(drawn.marks, range), width: drawn.width, lineBreakMode: drawn.lineBreakMode,
          numberOfLines: drawn.numberOfLines)
        let scale = try #require(drawn.label.window?.screen.scale)
        let height = ceil(layout.manager.usageBoundsForTextContainer.maxY) + 2
        // The image starts left of the container so ink drawn before its origin (a glyph's bearing) is seen.
        let bounds = CGRect(x: -2, y: 0, width: ceil(drawn.width) + 4, height: height)
        let image = rendered(bounds: bounds, scale: scale) { context in
          layout.manager.enumerateTextLayoutFragments(
            from: layout.manager.documentRange.location, options: [.ensuresLayout]
          ) { fragment in
            fragment.draw(at: fragment.layoutFragmentFrame.origin, in: context)
            return true
          }
        }
        return try inkBounds(image, scale: scale, colour: colour)?.offsetBy(dx: bounds.minX, dy: bounds.minY)
      }

      private func painted(_ marks: NSAttributedString, _ range: NSRange) -> NSAttributedString {
        let painted = NSMutableAttributedString(attributedString: marks)
        painted.addAttribute(.foregroundColor, value: UIColor.clear, range: NSRange(location: 0, length: painted.length))
        painted.addAttribute(.foregroundColor, value: sentinel, range: range)
        return painted
      }

      private func rendered(bounds: CGRect, scale: CGFloat, _ draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(bounds: bounds, format: format).image { draw($0.cgContext) }
      }

      /// The bounding box, in points, of the image's pixels within 0.1 of the sentinel colour with alpha over 0.5
      /// (with `colour`, of every pixel with alpha over 0.5).
      private func inkBounds(_ image: UIImage, scale: CGFloat, colour: Bool) throws -> CGRect? {
        let picture = try #require(image.cgImage)
        let (width, height) = (picture.width, picture.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let bitmap = try #require(
          CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))

        var (minX, minY, maxX, maxY) = (Int.max, Int.max, Int.min, Int.min)
        for y in 0..<height {
          for x in 0..<width {
            let at = (y * width + x) * 4
            let alpha = CGFloat(bytes[at + 3]) / 255
            guard alpha > 0.5 else { continue }
            let red = CGFloat(bytes[at]) / 255 / alpha
            let green = CGFloat(bytes[at + 1]) / 255 / alpha
            let blue = CGFloat(bytes[at + 2]) / 255 / alpha
            guard colour || (abs(red - 1) <= 0.1 && green <= 0.1 && abs(blue - 1) <= 0.1) else { continue }
            // The bitmap's rows run from the image's top (the context draws the image upright into memory order).
            (minX, minY, maxX, maxY) = (min(minX, x), min(minY, y), max(maxX, x), max(maxY, y))
          }
        }
        guard minX <= maxX else { return nil }
        return CGRect(
          x: CGFloat(minX) / scale, y: CGFloat(minY) / scale, width: CGFloat(maxX - minX + 1) / scale,
          height: CGFloat(maxY - minY + 1) / scale)
      }

      // MARK: M1's rule

      /// One measurement by M1's rule as the controller restated it (a control's frame is the mark's typographic box,
      /// not its ink): the replica's own drawing of the range within a point of the label's ink on every edge (the
      /// layout is the label's); the label's ink inside the rect grown by a point, its top and bottom inside the
      /// typographic box (ascent to descent of the footnote font) of the lines the ink spans, and the rect inside that
      /// box grown by a point up and down; the rect beyond the ink by at most `excessLimit` on either side.
      private struct Measured {
        let ink: CGRect
        let rect: CGRect
        let box: CGRect
        /// The largest difference between the replica's drawn ink and the label's; nil when the replica drew none.
        let layout: CGFloat?
        var horizontal: CGFloat { max(abs(ink.minX - rect.minX), abs(ink.maxX - rect.maxX)) }
        /// How far the ink lies outside the lines' typographic box; 0 inside.
        var vertical: CGFloat { max(0, box.minY - ink.minY, ink.maxY - box.maxY) }
        var contained: Bool { rect.insetBy(dx: -1, dy: -1).contains(ink) }
        /// How far the rect reaches above or below the box of the lines the ink spans; 0 inside. The box comes from
        /// the label's ink, not from the rect, so a rect that takes in a line too many shows here.
        var overreach: CGFloat { max(0, box.minY - rect.minY, rect.maxY - box.maxY) }
        var bounded: Bool { overreach <= 1 }
        /// How far the rect reaches past the ink across, on the worse side (a glyph's bearing, a symbol's margin).
        var excess: CGFloat { max(ink.minX - rect.minX, rect.maxX - ink.maxX) }
        var passes: Bool {
          (layout.map { $0 <= 1 } ?? false) && contained && vertical <= 0 && bounded && excess <= Self.excessLimit
        }
        static let excessLimit: CGFloat = 6
      }

      /// Both the label and TextKit set a footnote line `lineHeight + leading` below the last (measured: 18 points at
      /// the default size, where `lineHeight` is 15.51).
      private func lineSpacing(_ font: UIFont) -> CGFloat { font.lineHeight + font.leading }

      /// A line's words, ascent to descent: a one-line paragraph's rect is this tall, without the leading below.
      private func wordsHeight(_ font: UIFont) -> CGFloat { font.ascender - font.descender }

      private func lineBox(of rect: CGRect, font: UIFont) -> CGRect {
        let pitch = lineSpacing(font)
        let first = (rect.minY / pitch + 0.25).rounded(.down)
        let last = max(first, ((rect.maxY - 0.25) / pitch).rounded(.down))
        let top = first * pitch
        let bottom = last * pitch + (font.ascender - font.descender)
        return CGRect(x: rect.minX, y: top, width: rect.width, height: bottom - top)
      }

      /// The range of `part` in `marks`: the attachment's, or the `Blocked by` paragraph's.
      private func range(of part: Part, in marks: NSAttributedString) -> NSRange? {
        let string = marks.string as NSString
        switch part {
        case .repeatMark:
          var found: NSRange?
          marks.enumerateAttribute(.attachment, in: NSRange(location: 0, length: marks.length)) { value, range, stop in
            guard value != nil else { return }
            found = range
            stop.pointee = true
          }
          return found
        case .blockedBy:
          let start = string.range(of: "Blocked by")
          guard start.location != NSNotFound else { return nil }
          return NSRange(location: start.location, length: string.length - start.location)
        }
      }

      /// Measures `part` of the cell's marks by M1's rule, prints the figures under `tag`, and expects it to pass.
      @discardableResult
      private func measure(_ part: Part, of drawn: Drawn, _ tag: String, colour: Bool = false) throws -> Measured {
        let target = try #require(range(of: part, in: drawn.marks), "\(tag): no \(part) in the marks")
        let rect = try #require(
          part == .repeatMark ? drawn.rects.repeatMark : drawn.rects.blockedBy, "\(tag): the replica has no \(part)")
        let inkRect = try #require(
          try ink(of: drawn, range: target, colour: colour), "\(tag): the label drew no ink for \(part)")
        let layoutInk = try replicaInk(of: drawn, range: target, colour: colour)
        let measured = Measured(
          ink: inkRect, rect: rect, box: lineBox(of: inkRect, font: drawn.font),
          layout: layoutInk.map {
            max(
              abs($0.minX - inkRect.minX), abs($0.maxX - inkRect.maxX), abs($0.minY - inkRect.minY),
              abs($0.maxY - inkRect.maxY))
          })
        print(
          "M1: \(tag) \(part): ink \(f(inkRect)) rect \(f(rect)) box \(f(measured.box)) horizontal"
            + " \(f(measured.horizontal)) vertical \(f(measured.vertical)) contained \(measured.contained)"
            + " left \(f(inkRect.minX - rect.minX)) right \(f(rect.maxX - inkRect.maxX))"
            + " top \(f(inkRect.minY - rect.minY)) bottom \(f(rect.maxY - inkRect.maxY))"
            + " replica-drawn ink \(layoutInk.map { f($0) } ?? "none") layout \(measured.layout.map { f($0) } ?? "-")"
            + " overreach \(f(measured.overreach)) excess \(f(measured.excess)) \(measured.passes ? "PASS" : "FAIL")")
        let layout = try #require(measured.layout, "\(tag) \(part): the replica drew no ink")
        #expect(layout <= 1, "\(tag) \(part): the replica's drawing lies \(layout) from the label's ink")
        #expect(measured.contained, "\(tag) \(part): the ink \(inkRect) lies outside the rect \(rect) grown by 1")
        #expect(measured.vertical <= 0, "\(tag) \(part): the ink lies \(measured.vertical) outside the lines' box")
        #expect(
          measured.bounded,
          "\(tag) \(part): the rect \(rect) reaches \(measured.overreach) past the ink's lines \(measured.box)")
        #expect(
          measured.excess <= Measured.excessLimit, "\(tag) \(part): the rect reaches \(measured.excess) past the ink")
        return measured
      }

      // MARK: M1, the repeat mark

      @Test(arguments: MarksTextSize.measured, MarksWidth.allCases)
      func the_repeat_control_covers_the_marks_attachment(size: MarksTextSize, width: MarksWidth) throws {
        let screen = try showing(
          [row("three", "k-three", "Book the flights"), row("dated", "k-dated", "Paint the hall")],
          tasks: [
            todo("k-three", deadlineOn: "2026-11-27", createdOn: "2026-11-03"),
            todo("k-dated", deadlineOn: "2026-12-06", attentionOn: "2026-11-30"),
          ],
          size: size, width: width, pages: [try draft(carrying: ["k-three"])],
          rest: [("todoRepeats", .array([weekly("k-three"), weekly("k-dated")]))])
        let tag = "\(size.testDescription) \(width.testDescription)"

        let three = try drawn(try todoCell(screen, 0), expecting: "Due tomorrow · Since Nov 3 · \u{FFFC}")
        printSettings(three, tag)
        try measure(.repeatMark, of: three, "\(tag) three-marks")

        let dated = try drawn(try todoCell(screen, 1), expecting: "Start Mon · Due Sun 12/6 · \u{FFFC}")
        try measure(.repeatMark, of: dated, "\(tag) date-tag")
        let tagInk = try #require(try ink(of: dated, range: NSRange(location: 0, length: 24)))
        let wraps = tagInk.height > dated.font.lineHeight
        print("M1: \(tag) date-tag: the date tag wraps: \(wraps) (ink \(f(tagInk)))")
        if width == .compact320 && size.category == .accessibilityExtraExtraExtraLarge && !size.bold {
          #expect(wraps, "the date tag wraps at 320 at the largest size")
        }

        // The attachment alone on its last line: the window's sides narrowed until the label puts it there.
        let alone = "Due tomorrow · Since Nov 3 · \u{FFFC}"
        let available = three.width
        let wanted = try #require(
          widthLeaving(available: available, drawn: three) { rects in
            guard let mark = rects.repeatMark else { return false }
            return mark.minX < 0.5 && mark.minY > 0.5
          }, "\(tag): no width puts the attachment alone on its last line")
        let narrowed = try showing(
          [row("three", "k-three", "Book the flights")],
          tasks: [todo("k-three", deadlineOn: "2026-11-27", createdOn: "2026-11-03")], size: size, width: width,
          safeArea: (available - wanted) / 2, pages: [try draft(carrying: ["k-three"])],
          rest: [("todoRepeats", .array([weekly("k-three")]))])
        let lone = try drawn(try todoCell(narrowed, 0), expecting: alone)
        let mark = try measure(.repeatMark, of: lone, "\(tag) alone(available \(f(lone.width)))")
        let before = try #require(try ink(of: lone, range: NSRange(location: 0, length: (alone as NSString).length - 1)))
        #expect(
          before.maxY <= mark.ink.midY, "\(tag): the label drew the attachment alone on its last line (\(before))")
      }

      /// The middle of the widths under `available`, a half point apart, at which the replica's rects satisfy `holds`:
      /// the label is then narrowed to it, and the ink says whether the label laid the marks so too.
      private func widthLeaving(available: CGFloat, drawn: Drawn, _ holds: (MarksReplica.Rects) -> Bool) -> CGFloat? {
        var found: [CGFloat] = []
        var width = available
        while width > 60 {
          let rects = MarksReplica.rects(
            of: drawn.marks, width: width, lineBreakMode: drawn.lineBreakMode, numberOfLines: drawn.numberOfLines)
          if holds(rects) {
            found.append(width)
          } else if !found.isEmpty {
            break
          }
          width -= 0.5
        }
        guard let widest = found.first, let narrowest = found.last else { return nil }
        return ((widest + narrowest) / 2 * 2).rounded() / 2
      }

      // MARK: M1, the `Blocked by` line

      @Test(arguments: MarksTextSize.measured, MarksWidth.allCases)
      func the_blocked_control_covers_its_paragraph(size: MarksTextSize, width: MarksWidth) throws {
        let long = "Buy paint, brushes and tape for the hallway, the kitchen and the stairs"
        let chinese = "\u{4E70}\u{6CB9}\u{6F06}"
        let emoji = "\u{1F3A8} Buy paint"
        let hebrew = "\u{05E9}\u{05DC}\u{05D5}\u{05DD}"
        let tomorrow = try makePage(
          [row("later", "k-moved", "Clean the oven", planDate: "2026-11-27")], id: "day:2026-11-27",
          date: "2026-11-27", type: "daily")
        let blocked = ["k-one", "k-long", "k-zh", "k-emoji", "k-he", "k-ref", "k-moved"]
        let blockers = ["b-paint", "b-long", "b-zh", "b-emoji", "b-he", "b-paint", "b-paint"]
        let screen = try showing(
          [
            row("one", "k-one", "Paint the hall"), row("long", "k-long", "Paint the hall"),
            row("zh", "k-zh", "Paint the hall"), row("emoji", "k-emoji", "Paint the hall"),
            row("he", "k-he", "Paint the hall"),
            row("ref", "k-ref", "Read the lease", role: "reference", planDate: nil),
            row("moved", "k-moved", "Clean the oven"),
          ],
          tasks: blocked.map { todo($0) } + [
            todo("b-paint", title: "Buy paint"), todo("b-long", title: long), todo("b-zh", title: chinese),
            todo("b-emoji", title: emoji), todo("b-he", title: hebrew),
          ],
          size: size, width: width, pages: [tomorrow],
          rest: [("links", .array(zip(blocked, blockers).map { link(blocked: $0, blocker: $1) }))])
        let tag = "\(size.testDescription) \(width.testDescription)"

        let one = try drawn(try todoCell(screen, 0), expecting: "Blocked by Buy paint")
        printSettings(one, tag)
        try measure(.blockedBy, of: one, "\(tag) one")
        let two = try drawn(try todoCell(screen, 1), expecting: "Blocked by " + long)
        let twoLines = try measure(.blockedBy, of: two, "\(tag) two-lines")
        // At the regular width the title is one line: the case is a compact one.
        if !width.regular { #expect(twoLines.ink.height > lineSpacing(two.font), "\(tag): the long line wraps") }
        try measure(.blockedBy, of: try drawn(try todoCell(screen, 2), expecting: "Blocked by " + chinese), "\(tag) zh")
        try measure(.blockedBy, of: try drawn(try todoCell(screen, 3), expecting: "Blocked by " + emoji), "\(tag) emoji",
          colour: true)
        try measure(.blockedBy, of: try drawn(try todoCell(screen, 4), expecting: "Blocked by " + hebrew), "\(tag) rtl")
        let reference = width.regular ? "Reference\nBlocked by Buy paint" : "Blocked by Buy paint"
        try measure(.blockedBy, of: try drawn(try todoCell(screen, 5), expecting: reference), "\(tag) reference")
        let moved = width.regular ? "Moved to Fri 11/27\nBlocked by Buy paint" : "Blocked by Buy paint"
        try measure(.blockedBy, of: try drawn(try todoCell(screen, 6), expecting: moved), "\(tag) moved-to")

        // A wrap that leaves one word on the last line: the window's sides narrowed until the label puts it there.
        let words = "Blocked by Buy paint and brushes for the hall"
        func wordsRow(safeArea: CGFloat) throws -> Drawn {
          let shown = try showing(
            [row("w", "k-w", "Paint the hall")], tasks: [todo("k-w"), todo("b-w", title: "Buy paint and brushes for the hall")],
            size: size, width: width, safeArea: safeArea,
            rest: [("links", .array([link(blocked: "k-w", blocker: "b-w")]))])
          return try drawn(try todoCell(shown, 0), expecting: words)
        }
        let full = try wordsRow(safeArea: 0)
        let lastWord = (words as NSString).range(of: " hall")
        // The label avoids a last line of one word where it can (its line-break strategy is `.standard`, which pushes
        // a word down to keep it company), so the width is looked for in the replica's own lines, and the ink says
        // whether the label laid it so too.
        guard let wanted = oneWordWidth(full) else {
          Issue.record("\(tag): no width leaves one word on the last line")
          return
        }
        let lone = try wordsRow(safeArea: (full.width - wanted) / 2)
        let measured = try measure(.blockedBy, of: lone, "\(tag) one-word(available \(f(lone.width)))")
        let last = try #require(try ink(of: lone, range: NSRange(location: lastWord.location + 1, length: 4)))
        let rest = try #require(try ink(of: lone, range: NSRange(location: 0, length: lastWord.location)))
        #expect(rest.maxY <= last.midY, "\(tag): the label drew one word on the last line (\(rest), \(last))")
        // Where the word begins is typographic (the ink's left bearing is the excess check's): the replica's last line
        // starts at the line's start.
        let start = try #require(lastLineStart(lone), "\(tag): the replica has no last line")
        print("M1: \(tag) one-word last line: origin \(f(start.origin)) caret \(f(start.caret))")
        #expect(abs(start.origin) <= 1, "\(tag): the last line's origin is at \(start.origin), not the line's start")
        #expect(abs(start.caret) <= 1, "\(tag): the caret before the last word is at \(start.caret), not the line's start")
        #expect(last.maxY <= measured.ink.maxY + 0.01)
      }

      /// Where the replica's last line with characters begins across, in the text's space: its typographic origin, and
      /// the caret before its first character.
      private func lastLineStart(_ drawn: Drawn) -> (origin: CGFloat, caret: CGFloat)? {
        let layout = MarksReplica.Layout(
          of: drawn.marks, width: drawn.width, lineBreakMode: drawn.lineBreakMode, numberOfLines: drawn.numberOfLines)
        var start: (origin: CGFloat, caret: CGFloat)?
        layout.manager.enumerateTextLayoutFragments(
          from: layout.manager.documentRange.location, options: [.ensuresLayout]
        ) { fragment in
          let x = fragment.layoutFragmentFrame.minX
          for line in fragment.textLineFragments where line.characterRange.length > 0 {
            start = (x + line.typographicBounds.minX, x + line.locationForCharacter(at: line.characterRange.location).x)
          }
          return true
        }
        return start
      }

      /// The middle of the widths under the row's own at which the replica's layout puts the paragraph's last word
      /// alone on its last line.
      private func oneWordWidth(_ drawn: Drawn) -> CGFloat? {
        func lastLine(_ width: CGFloat) -> String? {
          let layout = MarksReplica.Layout(
            of: drawn.marks, width: width, lineBreakMode: drawn.lineBreakMode, numberOfLines: drawn.numberOfLines)
          var last: String?
          layout.manager.enumerateTextLayoutFragments(
            from: layout.manager.documentRange.location, options: [.ensuresLayout]
          ) { fragment in
            for line in fragment.textLineFragments where line.characterRange.length > 0 {
              last = (line.attributedString.string as NSString).substring(with: line.characterRange)
            }
            return true
          }
          return last?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var found: [CGFloat] = []
        var width = drawn.width
        while width > 60 {
          if lastLine(width) == "hall" {
            found.append(width)
          } else if !found.isEmpty {
            break
          }
          width -= 0.5
        }
        guard let widest = found.first, let narrowest = found.last else { return nil }
        return ((widest + narrowest) / 2 * 2).rounded() / 2
      }

      // MARK: M1 after a rotation and a reuse

      /// A row with both parts: a Due date and the repeat mark, then `Blocked by Buy paint`.
      private func bothMarks() -> (
        blocks: [Block], tasks: [JSONValue], rest: [(String, JSONValue)]
      ) {
        (
          [row("both", "k-both", "Paint the hall")],
          [todo("k-both", deadlineOn: "2026-11-27"), todo("b-paint", title: "Buy paint")],
          [
            ("todoRepeats", .array([weekly("k-both")])),
            ("links", .array([link(blocked: "k-both", blocker: "b-paint")])),
          ]
        )
      }

      @Test func the_replica_holds_after_a_rotation() throws {
        let both = bothMarks()
        let screen = try showing(
          both.blocks, tasks: both.tasks, size: MarksTextSize(category: .large), width: .compact390, height: 844,
          rest: both.rest)
        let expected = "Due tomorrow · \u{FFFC}\nBlocked by Buy paint"
        let portrait = try drawn(try todoCell(screen, 0), expecting: expected)
        printSettings(portrait, "rotation 390x844")
        try measure(.repeatMark, of: portrait, "rotation 390x844")
        try measure(.blockedBy, of: portrait, "rotation 390x844")

        screen.window.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        screen.window.layoutIfNeeded()
        screen.list.layoutIfNeeded()
        let cell = try todoCell(screen, 0)
        #expect(abs(cell.bounds.width - 844) < 0.5, "the row is as wide as the turned window")
        let landscape = try drawn(cell, expecting: expected)
        #expect(landscape.width > portrait.width + 400, "the label has the turned window's width")
        try measure(.repeatMark, of: landscape, "rotation 844x390")
        try measure(.blockedBy, of: landscape, "rotation 844x390")
      }

      @Test func the_replica_holds_after_a_reuse() throws {
        let both = bothMarks()
        let fillers = (0..<60).map { row("f\($0)", "k-f\($0)", "Errand \($0)") }
        let screen = try showing(
          both.blocks + fillers,
          tasks: both.tasks + (0..<60).map { $0 % 2 == 0 ? todo("k-f\($0)", deadlineOn: "2026-11-30") : todo("k-f\($0)") },
          size: MarksTextSize(category: .large), width: .compact390, height: 844, rest: both.rest)
        let expected = "Due tomorrow · \u{FFFC}\nBlocked by Buy paint"
        _ = try drawn(try todoCell(screen, 0), expecting: expected)

        // Down the list and back a row at a time, noting every cell given another row on the way.
        var gaveOtherRows = Set<ObjectIdentifier>()
        for item in Array(1...60) + Array((0..<60).reversed()) {
          screen.list.scrollToItem(at: IndexPath(item: item, section: 0), at: .centeredVertically, animated: false)
          screen.list.layoutIfNeeded()
          for case let shown as TodoBlockCell in screen.list.visibleCells where shown.line.rowID != "both" {
            gaveOtherRows.insert(ObjectIdentifier(shown))
          }
        }
        screen.list.scrollToItem(at: IndexPath(item: 0, section: 0), at: .top, animated: false)
        screen.list.layoutIfNeeded()
        let reused = try todoCell(screen, 0)
        #expect(reused.line.rowID == "both")
        #expect(gaveOtherRows.contains(ObjectIdentifier(reused)), "the row came back in a cell that showed another row")
        let back = try drawn(reused, expecting: expected)
        try measure(.repeatMark, of: back, "reuse reused-cell")
        try measure(.blockedBy, of: back, "reuse reused-cell")

        let fresh = try showing(
          both.blocks, tasks: both.tasks, size: MarksTextSize(category: .large), width: .compact390, height: 844,
          rest: both.rest)
        let first = try drawn(try todoCell(fresh, 0), expecting: expected)
        try measure(.repeatMark, of: first, "reuse fresh-cell")
        try measure(.blockedBy, of: first, "reuse fresh-cell")
        #expect(abs(back.width - first.width) < 0.5, "the same width: \(back.width), \(first.width)")
        for (reusedRect, freshRect) in [
          (back.rects.repeatMark, first.rects.repeatMark), (back.rects.blockedBy, first.rects.blockedBy),
          (back.rects.marks, first.rects.marks),
        ] {
          let a = try #require(reusedRect)
          let b = try #require(freshRect)
          #expect(
            abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5 && abs(a.maxX - b.maxX) < 0.5
              && abs(a.maxY - b.maxY) < 0.5, "reused \(a) against fresh \(b)")
        }
      }

      // MARK: the paragraphs

      @Test func the_marks_rect_is_the_first_paragraph() throws {
        let page = try makePage([row("due", "k-due", "Move the sofa")], id: "day:\(today)", date: today, type: "daily")
        let tasks = [todo("k-due", deadlineOn: "2026-11-27"), todo("b-paint", title: "Buy paint")]
        let rest: [(String, JSONValue)] = [("links", .array([link(blocked: "k-due", blocker: "b-paint")]))]
        let screen = try showing(
          [row("due", "k-due", "Move the sofa")], tasks: tasks, size: MarksTextSize(category: .large),
          width: .compact390, rest: rest)
        let cell = try todoCell(screen, 0)
        let shown = try drawn(cell, expecting: "Due tomorrow\nBlocked by Buy paint")

        // The marks the cell was configured with are the cell's own `marksText` of the row's facts.
        let day = try #require(LocalDate(today))
        let rows = BlockRows.rows(for: page, in: try makeWorkspace(pages: [page] + (try errands(tasks)), tasks: tasks, rest: rest), today: day)
        guard case .todo(_, _, _, let facts?) = rows.first?.kind else {
          Issue.record("the row has no facts")
          return
        }
        let made = TodoBlockCell.marksText(facts, regularWidth: false, dimmed: false, traits: cell.traitCollection)
        #expect(made?.isEqual(to: shown.marks) == true, "the configured marks are marksText's")

        let marksRect = try #require(shown.rects.marks)
        let blockedRect = try #require(shown.rects.blockedBy)
        let spacing = lineSpacing(shown.font)
        let words = wordsHeight(shown.font)
        print("M1: paragraphs: marks \(f(marksRect)) blockedBy \(f(blockedRect)) lineHeight \(f(spacing))")
        #expect(abs(marksRect.minY) < 0.5, "the marks begin on the first line")
        #expect(abs(marksRect.height - words) < 0.5, "the marks span the first line only, to its descent: \(marksRect)")
        #expect(abs(blockedRect.minY - spacing) < 0.5, "Blocked by begins on the second line: \(blockedRect)")
        #expect(abs(blockedRect.height - words) < 0.5, "Blocked by spans the second line, to its descent: \(blockedRect)")
        #expect(shown.rects.repeatMark == nil)
        let marksInk = try #require(try ink(of: shown, range: NSRange(location: 0, length: 12)))
        #expect(marksRect.insetBy(dx: -1, dy: -1).contains(marksInk), "the marks' ink \(marksInk) is in \(marksRect)")
        try measure(.blockedBy, of: shown, "paragraphs")
      }

      /// A space that ends a wrapped line draws nothing, so it is no part of the line's rect: the paragraph's rect is as
      /// wide as its widest line's words.
      @Test(arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
      func a_wrapped_line_s_rect_ends_at_its_last_word(category: UIContentSizeCategory) throws {
        let font = UIFont.preferredFont(
          forTextStyle: .footnote, compatibleWith: UITraitCollection(preferredContentSizeCategory: category))
        let words = NSAttributedString(
          string: "Blocked by Buy paint, brushes and tape for the hallway, the kitchen and the stairs",
          attributes: [.font: font])
        let width: CGFloat = 240
        var lines: [String] = []
        let layout = MarksReplica.Layout(of: words, width: width, lineBreakMode: .byTruncatingTail, numberOfLines: 0)
        layout.manager.enumerateTextLayoutFragments(
          from: layout.manager.documentRange.location, options: [.ensuresLayout]
        ) { fragment in
          for line in fragment.textLineFragments where line.characterRange.length > 0 {
            lines.append((line.attributedString.string as NSString).substring(with: line.characterRange))
          }
          return true
        }
        #expect(lines.count >= 2, "the paragraph wraps: \(lines)")
        #expect(lines.dropLast().allSatisfy { $0.hasSuffix(" ") }, "each wrapped line ends in its space: \(lines)")
        let widest = lines.map {
          NSAttributedString(string: $0.trimmingCharacters(in: .whitespaces), attributes: [.font: font]).size().width
        }.max() ?? 0
        let rects = MarksReplica.rects(of: words, width: width, lineBreakMode: .byTruncatingTail, numberOfLines: 0)
        let blockedRect = try #require(rects.blockedBy)
        print("M1: trailing space \(category.rawValue): lines \(lines) widest words \(f(widest)) rect \(f(blockedRect))")
        #expect(abs(blockedRect.width - widest) < 0.5, "the rect \(blockedRect) is as wide as the words \(widest)")
      }

      /// A line of nothing but spaces draws nothing, so it adds nothing to a paragraph's rect.
      @Test func a_blank_line_adds_nothing() throws {
        let font = UIFont.preferredFont(
          forTextStyle: .footnote, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large))
        let words = NSAttributedString(string: "Due tomorrow\nBlocked by Buy paint\n   ", attributes: [.font: font])
        let rects = MarksReplica.rects(of: words, width: 300, lineBreakMode: .byTruncatingTail, numberOfLines: 0)
        let blockedRect = try #require(rects.blockedBy)
        let spacing = lineSpacing(font)
        print("M1: blank line: blockedBy \(f(blockedRect))")
        #expect(abs(blockedRect.minY - spacing) < 0.5, "the rect begins on the second line: \(blockedRect)")
        #expect(abs(blockedRect.height - wordsHeight(font)) < 0.5, "the rect spans the words' line only: \(blockedRect)")
      }

      /// A blocker's title is the server's as it was typed and may hold a line break; the `Blocked by` paragraph is
      /// still the whole of it, and with no other mark there are no marks before it.
      @Test func a_blocker_title_holding_a_line_break() throws {
        let tasks = [todo("k-nl"), todo("b-nl", title: "Buy\npaint")]
        let screen = try showing(
          [row("nl", "k-nl", "Paint the hall")], tasks: tasks, size: MarksTextSize(category: .large),
          width: .compact390, rest: [("links", .array([link(blocked: "k-nl", blocker: "b-nl")]))])
        let shown = try drawn(try todoCell(screen, 0), expecting: "Blocked by Buy\npaint")
        print("M1: title with a line break: marks \(shown.rects.marks.map { f($0) } ?? "nil") blockedBy"
          + " \(shown.rects.blockedBy.map { f($0) } ?? "nil")")
        #expect(shown.rects.marks == nil, "no mark comes before Blocked by: \(String(describing: shown.rects.marks))")
        let measured = try measure(.blockedBy, of: shown, "title-with-a-line-break")
        #expect(measured.ink.height > lineSpacing(shown.font), "the title's break makes two lines")
      }

      // MARK: the cost (Task 8)

      /// One cell's replica layout (an uncached `MarksReplica.rects`, a TextKit 2 stack made and let go) at the largest
      /// text size, for `Book the flights` (three marks and the repeat mark, as M1 draws it): the median of 50 under
      /// 1 ms. On request only (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`), as the app's typing budget: a time holds only
      /// on the machine it was measured on.
      @Test(
        .enabled(
          if: ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_BUDGET"] == "1",
          "only when asked: TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1"))
      func the_replica_layout_costs_under_a_millisecond_at_the_largest_size() throws {
        let screen = try showing(
          [row("three", "k-three", "Book the flights")],
          tasks: [todo("k-three", deadlineOn: "2026-11-27", createdOn: "2026-11-03")],
          size: MarksTextSize(category: .accessibilityExtraExtraExtraLarge), width: .compact390,
          pages: [try draft(carrying: ["k-three"])], rest: [("todoRepeats", .array([weekly("k-three")]))])
        let shown = try drawn(try todoCell(screen, 0), expecting: "Due tomorrow · Since Nov 3 · \u{FFFC}")
        #expect(shown.rects.repeatMark != nil, "the replica places the repeat mark it measures")
        let clock = ContinuousClock()
        let runs = (0..<50).map { _ in
          clock.measure {
            _ = MarksReplica.rects(
              of: shown.marks, width: shown.width, lineBreakMode: shown.lineBreakMode,
              numberOfLines: shown.numberOfLines)
          } / .milliseconds(1)
        }
        let median = runs.sorted()[runs.count / 2]
        print(
          "Rects: Book the flights at axXXXLarge 390, available \(f(shown.width)), replica layout runs"
            + " \(runs.map { String(format: "%.3f", $0) }.joined(separator: " ")), median \(String(format: "%.3f", median)) ms"
            + " (bar 1 ms)")
        #expect(median < 1, "ms, one replica layout at the largest size")
      }

      // MARK: M2, the bands

      @Test(arguments: [
        UIContentSizeCategory.large, .extraExtraExtraLarge, .accessibilityMedium, .accessibilityExtraExtraExtraLarge,
      ])
      func the_bands_per_size(category: UIContentSizeCategory) throws {
        let size = MarksTextSize(category: category)
        let screen = try showing(
          [
            row("mark", "k-mark", "Water the plants"), row("line", "k-line", "Paint the hall"),
            row("both", "k-both", "Hang the pictures"),
            row("plan", "k-plan", "Read the lease", role: "reference", planDate: nil),
          ],
          tasks: [
            todo("k-mark"), todo("k-line"), todo("k-both"), todo("k-plan"), todo("b-paint", title: "Buy paint"),
          ],
          size: size, width: .compact390,
          rest: [
            ("todoRepeats", .array([weekly("k-mark"), weekly("k-both"), weekly("k-plan")])),
            (
              "links",
              .array([
                link(blocked: "k-line", blocker: "b-paint"), link(blocked: "k-both", blocker: "b-paint"),
                link(blocked: "k-plan", blocker: "b-paint"),
              ])
            ),
          ])
        let tag = "M2: \(size.testDescription) 390"
        let expected = ["\u{FFFC}", "Blocked by Buy paint", "\u{FFFC}\nBlocked by Buy paint", "\u{FFFC}\nBlocked by Buy paint"]
        for (item, name) in ["mark", "line", "both", "plan"].enumerated() {
          let cell = try todoCell(screen, item)
          let shown = try drawn(cell, expecting: expected[item])
          let words = cell.line.convert(cell.line.bounds, to: cell)
          let guide = shown.content.convert(shown.guide.layoutFrame, to: cell)
          let plan = cell.planButton.isHidden ? nil : cell.planButton.frame
          let planUnder = plan.map { $0.minY >= words.maxY - 0.5 } ?? false
          let bottom = planUnder ? plan!.minY : cell.bounds.maxY
          let band = bottom - words.maxY
          #expect(band >= 0, "\(tag) \(name): the band is \(band)")
          #expect(cell.bounds.maxY - words.maxY >= 0)
          func inCell(_ rect: CGRect?) -> CGRect? { rect?.offsetBy(dx: guide.minX, dy: guide.minY) }
          let repeatRect = inCell(shown.rects.repeatMark)
          let blockedRect = inCell(shown.rects.blockedBy)
          var line =
            "\(tag) \(name): cell \(f(cell.bounds)) words \(f(words)) band \(f(band)) (words' bottom to"
            + " \(planUnder ? "the plan button's top" : "the cell's bottom")) guide \(f(guide)) circle"
            + " \(f(cell.circle.frame))"
          if let plan { line += " plan \(f(plan)) \(planUnder ? "under" : "beside")" }
          if planUnder, let plan { line += " below-plan \(f(cell.bounds.maxY - plan.maxY))" }
          if let repeatRect { line += " repeat \(f(repeatRect))" }
          if let blockedRect { line += " blockedBy \(f(blockedRect))" }
          // Positive: the line's rect reaches below the plan button's top (Task 5 clips its area to the band).
          if planUnder, let plan, let blockedRect { line += " line-past-plan-top \(f(blockedRect.maxY - plan.minY))" }
          print(line)

          // D53's areas: each part grown toward 44 by 44, centred, clipped to the band and the cell, off the circle
          // and the plan button; with both, the two meet at the midpoint between the mark and the line.
          let split = (repeatRect != nil && blockedRect != nil) ? (repeatRect!.maxY + blockedRect!.minY) / 2 : nil
          func area(_ part: CGRect, top: CGFloat, bottom: CGFloat) -> CGRect {
            let grown = part.insetBy(dx: min(0, (part.width - 44) / 2), dy: min(0, (part.height - 44) / 2))
            var minX = max(grown.minX, cell.bounds.minX)
            var maxX = min(grown.maxX, cell.bounds.maxX)
            let minY = max(grown.minY, top)
            let maxY = min(grown.maxY, bottom)
            let circle = cell.circle.frame
            if circle.maxY > minY, circle.minY < maxY, circle.maxX > minX { minX = max(minX, circle.maxX) }
            if let plan, !planUnder, plan.maxY > minY, plan.minY < maxY, plan.minX < maxX { maxX = min(maxX, plan.minX) }
            return CGRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
          }
          var areas = "\(tag) \(name) D53:"
          if let repeatRect {
            let a = area(repeatRect, top: words.maxY, bottom: split ?? bottom)
            #expect(a.height >= 0)
            areas += " repeat area \(f(a)) (\(f(a.width)) by \(f(a.height)))"
          }
          if let blockedRect {
            let a = area(blockedRect, top: split ?? words.maxY, bottom: bottom)
            #expect(a.height >= 0)
            areas += " blockedBy area \(f(a)) (\(f(a.width)) by \(f(a.height)))"
          }
          print(areas)
        }
      }
    }
  }

  /// A figure to two decimal places, for the printed lines.
  private func f(_ value: CGFloat) -> String { String(format: "%.2f", Double(value)) }
  private func f(_ rect: CGRect) -> String { "(\(f(rect.minX)), \(f(rect.minY)), \(f(rect.width)) by \(f(rect.height)))" }
#endif
