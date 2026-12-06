import Testing

@testable import DaythreadCore

/// A page's first written lines (`pagePreview` in `page-tree.ts`), against `calendar/preview.json`.
@Suite struct PagePreviewTests {
  @Test func the_preview_is_the_webs() throws {
    let cases = try Fixtures.cases("calendar/preview.json")
    #expect(cases.count == 15)
    for entry in cases {
      let name = entry["name"]?.stringValue ?? "?"
      let stored = try #require(entry["page"].flatMap(Page.init), "page: \(name)")
      let lines = try #require(entry["lines"]?.intValue, "lines: \(name)")
      let limit = try #require(entry["max"]?.intValue, "max: \(name)")
      let preview = try #require(entry["preview"]?.stringValue, "preview: \(name)")
      let app = entry["app"]?.stringValue
      let made = PagePreview.of(stored, lines: lines, max: limit)
      #expect(made == (app ?? preview), "\(name)")
      // Compared by UTF-16 code units: the web's counts and cuts are in them.
      #expect(Array(made.utf16) == Array((app ?? preview).utf16), "code units: \(name)")
      if let app {
        // The recorded difference: the web cuts between a surrogate pair's halves, the app drops the lone half.
        #expect(preview != app, "\(name)")
        #expect(app.utf16.count == preview.utf16.count - 1, "one unit fewer: \(name)")
      }
    }
  }

  @Test func the_defaults_are_two_lines_and_120_units() throws {
    let entry = try #require(
      try Fixtures.cases("calendar/preview.json").first {
        $0["name"]?.stringValue == "the-defaults-two-lines-max-120"
      })
    let stored = try #require(entry["page"].flatMap(Page.init))
    #expect(PagePreview.of(stored) == entry["preview"]?.stringValue)
  }
}
