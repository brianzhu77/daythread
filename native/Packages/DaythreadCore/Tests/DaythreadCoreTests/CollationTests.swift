import Foundation
import Testing

@testable import DaythreadCore

/// `String.prototype.localeCompare` as `getUpcomingByDate` orders ids, against `tasks/collation.json`.
@Suite struct CollationTests {
  private static func sign(_ result: ComparisonResult) -> Int {
    switch result {
    case .orderedAscending: -1
    case .orderedSame: 0
    case .orderedDescending: 1
    }
  }

  @Test func the_order_is_the_webs() throws {
    let file = try Fixtures.object("tasks/collation.json")
    let order = (file["order"]?.arrayValue ?? []).compactMap(\.stringValue)
    #expect(order.count == 95)
    let sorted = order.sorted { JavaScriptCollation.compare($0, $1) == .orderedAscending }
    #expect(sorted == order)

    let pairs = file["pairs"]?.arrayValue ?? []
    #expect(!pairs.isEmpty)
    for pair in pairs {
      let parts = try #require(pair.arrayValue)
      let first = try #require(parts[0].stringValue)
      let second = try #require(parts[1].stringValue)
      let wanted = try #require(parts[2].intValue)
      #expect(Self.sign(JavaScriptCollation.compare(first, second)) == wanted, "\(first) against \(second)")
    }
  }

  @Test func a_character_outside_ascii_falls_back_to_code_units() {
    #expect(JavaScriptCollation.compare("a\u{E9}", "az") == .orderedDescending)
    #expect(JavaScriptCollation.compare("\u{E9}", "\u{E9}") == .orderedSame)
  }
}
