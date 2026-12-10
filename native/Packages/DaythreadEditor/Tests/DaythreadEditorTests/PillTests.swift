#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// A date chip on `date` (at `time`, `""` for none).
  func chipOn(_ date: String, at time: String = "15:00", event: String = "e") -> JSONValue {
    .object([
      "type": .string("dateMention"),
      "props": .object(["eventId": .string(event), "date": .string(date), "time": .string(time)]),
    ])
  }

  /// The first attachment in a line's text, and where it is.
  @MainActor
  func firstAttachment(in line: LineTextView) -> (attachment: NSTextAttachment, location: Int)? {
    var found: (NSTextAttachment, Int)?
    let text = line.attributedText ?? NSAttributedString()
    text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, range, stop in
      guard let attachment = value as? NSTextAttachment else { return }
      found = (attachment, range.location)
      stop.pointee = true
    }
    return found.map { (attachment: $0.0, location: $0.1) }
  }

  /// The width of the first attachment's image in a line, 0 when it has none.
  @MainActor
  func drawnPillWidth(in line: LineTextView) -> CGFloat {
    firstAttachment(in: line)?.attachment.image?.size.width ?? 0
  }

  /// Ruling 3's width of a pill of `label` in `font`: 4 points, the `calendar` symbol, 3 points, the words, 4 points.
  @MainActor
  func expectedPillWidth(_ label: String, font: UIFont) -> CGFloat {
    let configuration = UIImage.SymbolConfiguration(font: font, scale: .small)
    let symbolWidth = UIImage(systemName: "calendar", withConfiguration: configuration)?.size.width ?? 0
    let labelWidth = NSAttributedString(string: label, attributes: [.font: font]).size().width
    return 4 + symbolWidth + 3 + labelWidth + 4
  }

  /// An image's pixels drawn over a colour, in 8-bit sRGB, read by point.
  struct Bitmap {
    let width: Int
    let height: Int
    let scale: CGFloat
    let bytes: [UInt8]

    init(_ image: CGImage, scale: CGFloat, over background: CGColor) {
      width = image.width
      height = image.height
      self.scale = scale
      let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
      bytes = Bitmap.draw(width: image.width, height: image.height) { context in
        context.setFillColor(background)
        context.fill(rect)
        context.draw(image, in: rect)
      }
    }

    /// One pixel of `color` over `background`.
    init(filling color: CGColor, over background: CGColor) {
      width = 1
      height = 1
      scale = 1
      let rect = CGRect(x: 0, y: 0, width: 1, height: 1)
      bytes = Bitmap.draw(width: 1, height: 1) { context in
        context.setFillColor(background)
        context.fill(rect)
        context.setFillColor(color)
        context.fill(rect)
      }
    }

    private static func draw(width: Int, height: Int, _ body: (CGContext) -> Void) -> [UInt8] {
      var bytes = [UInt8](repeating: 0, count: width * height * 4)
      bytes.withUnsafeMutableBytes { raw in
        guard
          let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
            data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return }
        body(context)
      }
      return bytes
    }

    /// RGBA of the pixel at `x`, `y` points from the top left.
    func rgba(_ x: CGFloat, _ y: CGFloat) -> [Int] {
      let column = min(max(Int(x * scale), 0), width - 1)
      let row = min(max(Int(y * scale), 0), height - 1)
      let start = (row * width + column) * 4
      return bytes[start..<(start + 4)].map(Int.init)
    }

    /// Every pixel's RGBA between `from` and `to` points from the left, at every height.
    func band(from: CGFloat, to: CGFloat) -> [[Int]] {
      let first = max(Int(from * scale), 0)
      let last = min(Int(to * scale), width)
      var out: [[Int]] = []
      for row in 0..<height {
        for column in first..<max(last, first) {
          let start = (row * width + column) * 4
          out.append(bytes[start..<(start + 4)].map(Int.init))
        }
      }
      return out
    }
  }

  /// Whether two RGBA colours are the same within `tolerance` per channel.
  func sameColour(_ one: [Int], _ other: [Int], within tolerance: Int) -> Bool {
    one.count == other.count && zip(one, other).allSatisfy { abs($0 - $1) <= tolerance }
  }

  extension OnScreen {
    /// A date chip drawn as the web's pill (Ruling 3), its images kept (`TokenImages`), and a keystroke that draws none
    /// (M6).
    @MainActor
    @Suite struct PillTests {
      private let today = "2026-11-26"

      private func callRow(_ id: String = "a", chip: JSONValue = chipOn("2026-11-27")) -> Block {
        Block(id: id, type: "paragraph", content: .array([run("Call "), chip]))
      }

      private func lineFont(_ line: LineTextView, at offset: Int = 0) throws -> UIFont {
        try #require(line.attributedText.attribute(.font, at: offset, effectiveRange: nil) as? UIFont)
      }

      private func pillImage(_ line: LineTextView) throws -> UIImage {
        try #require(firstAttachment(in: line)?.attachment.image, "the line holds no pill")
      }

      private func pixels(_ image: UIImage, over background: UIColor, traits: UITraitCollection) throws -> Bitmap {
        let cgImage = try #require(image.cgImage)
        return Bitmap(cgImage, scale: image.scale, over: background.resolvedColor(with: traits).cgColor)
      }

      /// The pill's fill over the row's background, in `style`.
      private func fill(_ style: UIUserInterfaceStyle) -> [Int] {
        let traits = UITraitCollection(userInterfaceStyle: style)
        return Bitmap(
          filling: UIColor.tertiarySystemFill.resolvedColor(with: traits).cgColor,
          over: UIColor.systemBackground.resolvedColor(with: traits).cgColor
        ).rgba(0, 0)
      }

      /// A page of `blocks` on today's page, its list right to left when asked, before any row is drawn.
      private func editing(_ blocks: [Block], rightToLeft: Bool) throws -> Screen {
        let controller = DocumentViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.traitOverrides.preferredContentSizeCategory = .large
        window.rootViewController = controller
        window.makeKeyAndVisible()
        if rightToLeft { controller.view.semanticContentAttribute = .forceRightToLeft }
        controller.view.layoutIfNeeded()
        let page = try makePage(blocks, id: "day:\(today)", date: today, type: "daily")
        controller.today = LocalDate(today)
        controller.edit(page: page, in: try makeWorkspace(pages: [page]))
        let screen = Screen(window: window, controller: controller)
        _ = screen.list
        return screen
      }

      @Test func a_chip_is_drawn_as_a_pill_of_its_label() throws {
        let screen = try Screen.editing([callRow()], today: today)
        let callLine = try screen.line(0)
        let font = try lineFont(callLine)
        let image = try pillImage(callLine)
        let width = expectedPillWidth("Tomorrow · 3 PM", font: font)
        #expect(abs(image.size.width - width) <= 1, "the pill is \(image.size.width) wide, Ruling 3's \(width)")
        #expect(abs(image.size.height - font.lineHeight) <= 1, "the pill is \(image.size.height) tall")

        let light = UITraitCollection(userInterfaceStyle: .light)
        let clear = try pixels(image, over: .clear, traits: light)
        #expect(clear.rgba(0, 0)[3] == 0, "its corner is clear")
        let seen = try pixels(image, over: .systemBackground, traits: light)
        let padding = seen.rgba(image.size.width - 2, image.size.height / 2)
        let lightFill = fill(.light)
        #expect(sameColour(padding, lightFill, within: 2), "its trailing padding is \(padding), the fill \(lightFill)")
      }

      /// Some pixel in the band 4 to 16 points from the leading edge is the symbol's: it differs from the fill and
      /// holds no ink of the words (the symbol is secondary, the words the line's ink).
      @Test(arguments: [false, true])
      func the_symbol_stands_on_the_leading_side(rightToLeft: Bool) throws {
        let screen = try editing([callRow()], rightToLeft: rightToLeft)
        let callLine = try screen.line(0)
        let expectedDirection: UIUserInterfaceLayoutDirection = rightToLeft ? .rightToLeft : .leftToRight
        #expect(screen.list.effectiveUserInterfaceLayoutDirection == expectedDirection, "the list")
        #expect(try screen.cell(0).effectiveUserInterfaceLayoutDirection == expectedDirection, "the cell")
        let image = try pillImage(callLine)
        let light = UITraitCollection(userInterfaceStyle: .light)
        let seen = try pixels(image, over: .systemBackground, traits: light)
        let width = image.size.width
        let leading = rightToLeft ? seen.band(from: width - 16, to: width - 4) : seen.band(from: 4, to: 16)
        let trailing = rightToLeft ? seen.band(from: 4, to: 16) : seen.band(from: width - 16, to: width - 4)
        let background = fill(.light)
        #expect(leading.contains { !sameColour($0, background, within: 8) }, "the leading band holds the symbol")
        let leadingDarkest = leading.map { $0[0..<3].min() ?? 255 }.min() ?? 255
        let trailingDarkest = trailing.map { $0[0..<3].min() ?? 255 }.min() ?? 255
        #expect(leadingDarkest > 90, "the leading band is the symbol's grey, its darkest \(leadingDarkest)")
        #expect(trailingDarkest < 60, "the trailing band is the words' ink, its darkest \(trailingDarkest)")
      }

      @Test func a_heading_s_pill_takes_the_heading_s_font() throws {
        let heading = Block(
          id: "h", type: "heading", props: ["level": .number("2")],
          content: .array([run("Call "), chipOn("2026-11-27")]))
        let screen = try Screen.editing([heading, callRow("a")], today: today)
        let headingPill = try pillImage(try screen.line(0))
        let bodyPill = try pillImage(try screen.line(1))
        #expect(headingPill.size.height > bodyPill.size.height)
      }

      @Test func a_finished_to_do_s_pill_takes_its_words_look() throws {
        func todo(_ id: String, _ task: String) -> Block {
          Block(
            id: id, type: "task", props: ["taskId": .string(task)],
            content: .array([run("Call "), chipOn("2026-11-27")]))
        }
        let screen = try Screen.editing(
          [todo("d", "k-d"), todo("o", "k-o")],
          tasks: [taskJSON("k-d", status: "done"), taskJSON("k-o", status: "open")], today: today)
        let doneLine = try screen.line(0)
        let openLine = try screen.line(1)
        let light = UITraitCollection(userInterfaceStyle: .light)
        let donePixels = try pixels(try pillImage(doneLine), over: .systemBackground, traits: light)
        let openPixels = try pixels(try pillImage(openLine), over: .systemBackground, traits: light)
        #expect(donePixels.bytes != openPixels.bytes, "the two pills are drawn alike")
        let struck = doneLine.attributedText.attribute(.strikethroughStyle, at: 0, effectiveRange: nil) as? Int
        #expect(struck == NSUnderlineStyle.single.rawValue, "the done to-do's words are struck")
      }

      /// A line's pixels, drawn as the window draws them, over the row's background in light.
      private func linePixels(_ line: LineTextView) throws -> Bitmap {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let image = UIGraphicsImageRenderer(bounds: line.bounds, format: format).image { context in
          line.layer.render(in: context.cgContext)
        }
        let cgImage = try #require(image.cgImage)
        let light = UITraitCollection(userInterfaceStyle: .light)
        return Bitmap(cgImage, scale: 3, over: UIColor.systemBackground.resolvedColor(with: light).cgColor)
      }

      private func todoRow(_ id: String, _ task: String, words: String = "Call ") -> Block {
        Block(
          id: id, type: "task", props: ["taskId": .string(task)], content: .array([run(words), chipOn("2026-11-27")]))
      }

      /// Ruling 3: a finished to-do's pill strikes its label once and nothing else. The text view draws no strike over
      /// the attachment, so the symbol's band reads as an open to-do's does.
      @Test func a_finished_to_do_s_pill_is_struck_once_in_its_label_only() throws {
        let screen = try Screen.editing(
          [todoRow("d", "k-d"), todoRow("o", "k-o")],
          tasks: [taskJSON("k-d", status: "done"), taskJSON("k-o", status: "open")], today: today)
        let doneLine = try screen.line(0)
        let openLine = try screen.line(1)
        let found = try #require(firstAttachment(in: doneLine))
        let strike = doneLine.attributedText.attribute(.strikethroughStyle, at: found.location, effectiveRange: nil)
        #expect((strike as? Int ?? 0) == 0, "the attachment character is struck: \(String(describing: strike))")

        let start = try #require(doneLine.position(from: doneLine.beginningOfDocument, offset: found.location))
        let pillX = doneLine.caretRect(for: start).minX
        let openStart = try #require(openLine.position(from: openLine.beginningOfDocument, offset: found.location))
        #expect(abs(openLine.caretRect(for: openStart).minX - pillX) < 0.5, "the two pills stand at the same place")
        let pillImageWidth = try #require(found.attachment.image).size.width
        let donePixels = try linePixels(doneLine)
        let openPixels = try linePixels(openLine)
        // The symbol's band, every height of the line: no strike crosses it.
        let doneBand = donePixels.band(from: pillX + 4, to: pillX + 16)
        let openBand = openPixels.band(from: pillX + 4, to: pillX + 16)
        #expect(!doneBand.isEmpty && doneBand.count == openBand.count)
        let differing = zip(doneBand, openBand).filter { !sameColour($0, $1, within: 8) }.count
        #expect(differing == 0, "\(differing) pixels over the symbol differ from an open to-do's")
        // The label is struck once: its band differs from an open to-do's (grey, and the strike).
        let labelBand = donePixels.band(from: pillX + pillImageWidth - 20, to: pillX + pillImageWidth - 8)
        let openLabelBand = openPixels.band(from: pillX + pillImageWidth - 20, to: pillX + pillImageWidth - 8)
        #expect(zip(labelBand, openLabelBand).contains { !sameColour($0, $1, within: 8) }, "the label is struck")
      }

      /// Typing after a chip that ends a finished to-do's line is struck, as the to-do's words are.
      @Test func typing_after_a_finished_to_do_s_chip_is_struck() throws {
        let screen = try Screen.editing(
          [todoRow("d", "k-d")], tasks: [taskJSON("k-d", status: "done")], today: today)
        let doneLine = try screen.focus(0)
        #expect(firstAttachment(in: doneLine)?.location == (doneLine.text as NSString).length - 1, "the chip ends it")
        let typingStrike = doneLine.typingAttributes[.strikethroughStyle] as? Int
        #expect(typingStrike == NSUnderlineStyle.single.rawValue, "the typing attributes are not struck")
        doneLine.insertText("x")
        let typedAt = (doneLine.text as NSString).length - 1
        let typedStrike = doneLine.attributedText.attribute(.strikethroughStyle, at: typedAt, effectiveRange: nil)
        #expect(typedStrike as? Int == NSUnderlineStyle.single.rawValue, "the typed letter is not struck")
        #expect(doneLine.attributedText.attribute(InlineTextStorage.chipDate, at: typedAt, effectiveRange: nil) == nil)
      }

      /// Review Focus 4 at the largest size on a phone: a row whose pill moves to a second line is as tall as a row of
      /// words that wraps to two lines.
      @Test func a_row_its_pill_wraps_is_as_tall_as_two_lines_of_words() throws {
        let screen = try Screen.editing(
          [callRow("a"), block("b", "paragraph", text: "Call someone soon")],
          category: .accessibilityExtraExtraExtraLarge, today: today)
        let chipLine = try screen.line(0)
        let wordsLine = try screen.line(1)
        chipLine.superview?.layoutIfNeeded()
        wordsLine.superview?.layoutIfNeeded()
        _ = screen.list
        try #require(lineRanges(of: chipLine).count == 2, "the chip row's lines: \(lineRanges(of: chipLine))")
        try #require(lineRanges(of: wordsLine).count == 2, "the words row's lines: \(lineRanges(of: wordsLine))")
        let chipCell = try screen.cell(0)
        let wordsCell = try screen.cell(1)
        let gap = chipCell.frame.height - wordsCell.frame.height
        // Measured: a line holding only the pill is as tall as the pill (the font's line, 63 points to the pixel below
        // 63.25), while a wrapped line of words takes the font's negative leading (-1.25 at this size: 62 points). No
        // one pill height matches both a first line of words (63.25) and a later one (62), so the row is 1 point
        // taller; held here so it cannot grow, and known so the day it closes is seen.
        #expect(gap >= 0 && gap <= 1.01, "\(chipCell.frame) and \(wordsCell.frame)")
        withKnownIssue("a line holding only the pill does not take the font's negative leading") {
          #expect(abs(gap) <= 0.5, "\(chipCell.frame) and \(wordsCell.frame)")
        }
      }

      /// Each line fragment's characters in a line, in order.
      private func lineRanges(of line: LineTextView) -> [NSRange] {
        guard let manager = line.textLayoutManager else { return [] }
        var lines: [NSRange] = []
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) {
          fragment in
          let start = manager.offset(from: manager.documentRange.location, to: fragment.rangeInElement.location)
          for lineFragment in fragment.textLineFragments {
            let range = lineFragment.characterRange
            lines.append(NSRange(location: start + range.location, length: range.length))
          }
          return true
        }
        return lines
      }

      /// Review Focus 4. At the largest size the window is wide enough that both rows are one line: this test is the
      /// line's height, `a_pill_moves_to_the_next_line_whole` its wrapping.
      @Test(arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
      func a_pill_keeps_its_row_s_height_and_the_caret_s(category: UIContentSizeCategory) throws {
        let width: CGFloat = category == .large ? 390 : 1100
        let screen = try Screen.editing(
          [callRow("a"), block("b", "paragraph", text: "Call word")], width: width, category: category, today: today)
        _ = screen.list
        let chipCell = try screen.cell(0)
        let wordsCell = try screen.cell(1)
        #expect(abs(chipCell.frame.height - wordsCell.frame.height) <= 0.5, "\(chipCell.frame) and \(wordsCell.frame)")

        let chipLine = try screen.line(0)
        let wordsLine = try screen.line(1)
        let location = try #require(firstAttachment(in: chipLine)?.location)
        let afterPill = try #require(chipLine.position(from: chipLine.beginningOfDocument, offset: location + 1))
        let besidePill = chipLine.caretRect(for: afterPill)
        let endOfWords = wordsLine.caretRect(for: wordsLine.endOfDocument)
        #expect(abs(besidePill.height - endOfWords.height) <= 0.5, "\(besidePill) and \(endOfWords)")

        let heights = (chipCell.frame.height, wordsCell.frame.height)
        screen.list.collectionViewLayout.invalidateLayout()
        _ = screen.list
        #expect(try screen.cell(0).frame.height == heights.0, "laid out again")
        #expect(try screen.cell(1).frame.height == heights.1, "laid out again")
      }

      @Test func a_pill_moves_to_the_next_line_whole() throws {
        let filling = Block(
          id: "a", type: "paragraph",
          content: .array([run("Remember to ring the plumber about "), chipOn("2026-11-27")]))
        let screen = try Screen.editing([filling], today: today)
        let fillingLine = try screen.line(0)
        fillingLine.superview?.layoutIfNeeded()
        _ = screen.list
        let found = try #require(firstAttachment(in: fillingLine))
        let manager = try #require(fillingLine.textLayoutManager)
        var lines: [NSRange] = []
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) {
          fragment in
          let start = manager.offset(from: manager.documentRange.location, to: fragment.rangeInElement.location)
          for lineFragment in fragment.textLineFragments {
            let range = lineFragment.characterRange
            lines.append(NSRange(location: start + range.location, length: range.length))
          }
          return true
        }
        let pillLine = lines.firstIndex { NSLocationInRange(found.location, $0) }
        #expect(lines.count == 2, "the lines are \(lines)")
        #expect(pillLine == 1, "the pill is on line \(String(describing: pillLine)) of \(lines)")
        let font = try lineFont(fillingLine)
        let width = expectedPillWidth("Tomorrow · 3 PM", font: font)
        let image = try pillImage(fillingLine)
        #expect(abs(image.size.width - width) <= 1, "the pill is cut: \(image.size.width) of \(width)")
      }

      @Test func a_pill_wider_than_its_line_is_cut_to_the_line() throws {
        let late = Block(id: "a", type: "paragraph", content: .array([chipOn("2027-01-05", at: "23:59")]))
        let screen = try Screen.editing([late], category: .accessibilityExtraExtraExtraLarge, today: today)
        let lateLine = try screen.line(0)
        lateLine.superview?.layoutIfNeeded()
        _ = screen.list
        let image = try pillImage(lateLine)
        #expect(lateLine.bounds.width > 0)
        #expect(image.size.width == floor(lateLine.bounds.width), "\(image.size.width) in \(lateLine.bounds.width)")
        let font = try lineFont(lateLine)
        #expect(expectedPillWidth("Tue, Jan 5, 2027 · 11:59 PM", font: font) > lateLine.bounds.width)
      }

      /// D96: copy keeps the stored words; VoiceOver reads the label; the tap's day rides on the character.
      @Test func a_pill_copies_its_stored_words_not_its_label() throws {
        let screen = try Screen.editing([callRow()], today: today)
        let callLine = try screen.line(0)
        let whole = NSRange(location: 0, length: callLine.attributedText.length)
        #expect(callLine.pasteboardWords(in: whole) == "Call @Nov 27 3pm")
        #expect(callLine.accessibilityValue == "Call Tomorrow · 3 PM")
        let location = try #require(firstAttachment(in: callLine)?.location)
        let day = callLine.attributedText.attribute(InlineTextStorage.chipDate, at: location, effectiveRange: nil)
        #expect(day as? String == "2026-11-27")
      }

      /// Review Focus 3, M6.
      @Test func typing_in_a_row_of_ten_chips_draws_no_image() throws {
        var items: [JSONValue] = []
        for index in 0..<10 {
          items.append(run("a "))
          items.append(chipOn("2026-11-\(17 + index)", event: "e\(index)"))
        }
        let screen = try Screen.editing(
          [Block(id: "a", type: "paragraph", content: .array(items))], today: today)
        let chipsLine = try screen.focus(0)
        chipsLine.superview?.layoutIfNeeded()
        _ = screen.list
        let before = TokenImages.drawn
        for typed in 1...3 {
          chipsLine.insertText("x")
          #expect(try screen.words()[0].hasSuffix(String(repeating: "x", count: typed)))
          chipsLine.superview?.layoutIfNeeded()
          _ = screen.list
        }
        #expect(TokenImages.drawn == before, "three keystrokes drew \(TokenImages.drawn - before) images")
      }

      @Test func the_same_pill_twice_is_drawn_once() throws {
        TokenImages.forgetAll()
        let before = TokenImages.drawn
        let screen = try Screen.editing([callRow("a"), callRow("b")], today: today)
        try screen.line(0).superview?.layoutIfNeeded()
        try screen.line(1).superview?.layoutIfNeeded()
        _ = screen.list
        #expect(TokenImages.drawn - before == 2, "one pill and its blank")
      }

      @Test func a_change_of_appearance_draws_the_pill_again() throws {
        TokenImages.forgetAll()
        let screen = try Screen.editing([callRow()], today: today)
        let callLine = try screen.line(0)
        let lightPill = try pillImage(callLine)
        let before = TokenImages.drawn
        screen.window.traitOverrides.userInterfaceStyle = .dark
        let redrawn = screen.wait {
          let shownPill = (try? screen.line(0)).flatMap { firstAttachment(in: $0)?.attachment.image }
          return shownPill != nil && shownPill !== lightPill
        }
        #expect(redrawn, "the row is drawn again")
        #expect(TokenImages.drawn > before)
        let darkPill = try pillImage(try screen.line(0))
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        let seen = try pixels(darkPill, over: .systemBackground, traits: dark)
        let padding = seen.rgba(darkPill.size.width - 2, darkPill.size.height / 2)
        let darkFill = fill(.dark)
        #expect(sameColour(padding, darkFill, within: 2), "its trailing padding is \(padding), the fill \(darkFill)")
      }

      @Test func the_kept_images_stay_under_their_limit() throws {
        TokenImages.forgetAll()
        let traits = UITraitCollection {
          $0.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
          $0.displayScale = 3
          $0.userInterfaceStyle = .light
        }
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
        let first = try #require(LocalDate(today))
        let limit = 16 * 1024 * 1024
        var widest = 0
        for offset in 0..<200 {
          let day = try #require(first.adding(days: offset))
          let label = DateLabels.chipLabel(date: day, time: "15:00", today: first, pageDate: first)
          _ = TokenImages.pill(
            label, attributes: [.font: font, .foregroundColor: UIColor.label], maxWidth: 2000, traits: traits)
          widest = max(widest, TokenImages.keptBytes)
        }
        #expect(widest > 0)
        #expect(widest <= limit, "the kept images reached \(widest) bytes")
      }
    }
  }
#endif
