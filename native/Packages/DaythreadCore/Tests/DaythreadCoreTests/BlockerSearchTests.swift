import Testing

@testable import DaythreadCore

/// The picker's search as the web's `matchOptions` reads it, and the change its commit sends (`blockerChange`).
@Suite struct BlockerSearchTests {
  private static func strings(_ value: JSONValue?) -> [String] {
    (value?.arrayValue ?? []).compactMap(\.stringValue)
  }

  @Test func search_has_fourteen_shared_cases() throws {
    #expect(try Fixtures.cases("blockers/search.json").count == 14)
  }

  @Test func search_matches_every_shared_case() throws {
    for (position, entry) in try Fixtures.cases("blockers/search.json").enumerated() {
      let names = Self.strings(entry["names"])
      let query = try #require(entry["query"]?.stringValue, "query: \(position)")
      let found = BlockerPicker.matching(names.map(BlockerPicker.key), query: query).map { names[$0] }
      // Compared by code units: `Café run` and `Cafe run` must not be taken for each other by canonical equivalence.
      #expect(
        found.map { Array($0.utf16) } == Self.strings(entry["matches"]).map { Array($0.utf16) },
        "case \(position): \(query)")
    }
  }

  /// JavaScript's `toLowerCase` lowers a capital sigma at a word's end to `ς` (Unicode's Final_Sigma); Swift's
  /// `lowercased()` maps each scalar alone and gives `σ`.
  @Test func a_final_sigma_keys_as_javascript_does() {
    #expect(BlockerPicker.key("ΟΔΟΣ") == Array("οδος".utf16))
    #expect(BlockerPicker.key("ΟΔΟΣ ΚΑΙ") == Array("οδος και".utf16))
    #expect(BlockerPicker.key("Σ") == Array("σ".utf16))
    // Trimmed first, so the sigma before trailing space is at the end.
    #expect(BlockerPicker.key(" ΟΔΟΣ ") == Array("οδος".utf16))
    #expect(BlockerPicker.matching([BlockerPicker.key("ΟΔΟΣ")], query: "οδος") == [0])
    // Node's answers away from a plain word's end: a case-ignorable apostrophe looks through to the letter after it,
    // a hyphen does not; a sigma inside a word, or first of two, is not final; a combining mark after it is skipped.
    #expect(BlockerPicker.key("ΣΑΣ.") == Array("σας.".utf16))
    #expect(BlockerPicker.key("ΑΣ'Β") == Array("ασ'β".utf16))
    #expect(BlockerPicker.key("ΑΣ-Β") == Array("ας-β".utf16))
    #expect(BlockerPicker.key("ΟΔΟΣΟΣ") == Array("οδοσος".utf16))
    #expect(BlockerPicker.key("ΣΣ") == Array("σς".utf16))
    #expect(BlockerPicker.key("ΑΣ\u{301}") == Array("ας\u{301}".utf16))
  }

  @Test func change_reads_every_shared_case() throws {
    let cases = try Fixtures.cases("blockers/change.json")
    #expect(cases.count == 7)
    for (position, entry) in cases.enumerated() {
      let add = Self.strings(entry["add"])
      let remove = Self.strings(entry["remove"])
      let made = BlockerPicker.change(linked: Self.strings(entry["linked"]), picked: Self.strings(entry["picked"]))
      if add.isEmpty && remove.isEmpty {
        #expect(made == nil, "case \(position)")
      } else {
        #expect(made == BlockerPicker.Change(add: add, remove: remove), "case \(position)")
      }
    }
  }
}
