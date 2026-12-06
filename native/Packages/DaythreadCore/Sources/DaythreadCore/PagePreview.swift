/// The first lines written on a page, joined with " · " (`pagePreview`, `page-tree.ts:193-197`).
public enum PagePreview {
  /// The page's blocks depth first, headings and page cards (`pageLink`) left out; each block's words as `inlineText`
  /// reads them against the page's date when it is a day page, every run of JavaScript's white space one space and
  /// trimmed; empty ones left out; the first `lines` joined by " · ". Longer than `max` UTF-16 code units (the web's
  /// `length`): the first `max - 1` units and "…". Where the web's cut falls between a surrogate pair's halves, the app
  /// drops the lone half (a Swift string cannot hold it). A document that does not parse: "".
  ///
  /// Defined for `lines >= 0` and `max >= 1`, which every caller passes (2 and 120, 2 and 160): below them the web's
  /// `slice` counts from the end and this does not.
  public static func of(_ page: Page, lines: Int = 2, max: Int = 120) -> String {
    let pageDate = page.type == "daily" ? page.date : nil
    var texts: [String] = []
    walk: for top in Document.blocks(page.document) {
      for block in top.flattened where block.type != "heading" && block.type != "pageLink" {
        guard texts.count < lines else { break walk }
        let words = InlineText.collapsingJavaScriptSpace(InlineText.plain(block.content, pageDate: pageDate))
        if !words.isEmpty { texts.append(words) }
      }
    }
    let joined = texts.joined(separator: " · ")
    guard joined.utf16.count > max else { return joined }
    return cut(joined, toUnits: max - 1) + "…"
  }

  /// The longest start of `text` of at most `units` UTF-16 code units that ends between two scalars.
  private static func cut(_ text: String, toUnits units: Int) -> String {
    var kept = String.UnicodeScalarView()
    var count = 0
    for scalar in text.unicodeScalars {
      count += scalar.utf16.count
      guard count <= units else { break }
      kept.append(scalar)
    }
    return String(kept)
  }
}
