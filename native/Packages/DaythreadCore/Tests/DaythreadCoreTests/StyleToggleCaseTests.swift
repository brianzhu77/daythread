import Testing

@testable import DaythreadCore

/// A style toggled over a selection, held to what the web's editor writes (`fixtures/core/styles/toggle.json`, made by
/// BlockNote's own `toggleStyles`).
@Suite struct StyleToggleCaseTests {
  @Test(arguments: try Fixtures.toggleCases())
  func the_toggle_writes_what_blocknote_writes(entry: JSONObject) throws {
    let name = try #require(entry["name"]?.stringValue)
    let bounds = (entry["range"]?.arrayValue ?? []).compactMap(\.intValue)
    try #require(bounds.count == 2, "range: \(name)")
    let named = try #require(entry["style"]?.stringValue.flatMap(InlineStyle.init(rawValue:)), "style: \(name)")
    let after = try #require(entry["after"], "after: \(name)")
    var words = InlineContent(entry["content"])

    let changed = words.toggle(named, in: bounds[0]..<bounds[1])

    #expect(changed == (after != .null), "\(name)")
    let wanted = after == .null ? entry["content"] : after
    // `JSONValue`'s `==` keeps the order of an object's keys (`JSONObject.keys`); the bytes written say it twice.
    #expect(words.json == wanted, "\(name)")
    #expect(words.json.map(JSON.write) == wanted.map(JSON.write), "\(name)")
  }
}
