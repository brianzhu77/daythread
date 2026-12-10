import XCTest

/// What the class that runs on the chips server (`native/scripts/ui-test.sh`, port 3751) shares. The seed is only read:
/// a tap on a pill opens a day and writes nothing, so there is nothing to put back.
protocol ChipsSeedTests: XCTestCase {}

extension ChipsSeedTests {
  func chipsServer() throws -> SeededServer {
    SeededServer(base: try Wrapper.value("DAYTHREAD_CHIPS_SERVER_URL"))
  }

  /// Today's page's id on the chips server.
  static var chipsPage: String {
    get throws { "day:\(Words.iso(try Wrapper.today()))" }
  }

  /// Where a pill is on the line `line`: 24 points in from its left edge (an offset of a coordinate is physical, so
  /// left-to-right layouts only), at the middle of its frame. Right only for a line one line long at the default size
  /// that starts with its pill: `chips-plumber`, `chips-call` and `chips-review`.
  @MainActor
  func pillPoint(of line: XCUIElement) -> XCUICoordinate {
    let frame = line.frame
    return line.coordinate(withNormalizedOffset: .zero)
      .withOffset(CGVector(dx: 24, dy: frame.height / 2))
  }
}
