import Synchronization
import XCTest

/// What the class that runs on the chips server (`native/scripts/ui-test.sh`, port 3751) shares: one seed, so one mark
/// of its change. A tap on a pill writes nothing; a line moved by its pill is put back when its test ends.
enum ChipsSeed {
  /// The first test whose restore could not put today's page back, and why: every later test of the class stops in
  /// `setUp`, naming it. Set once. Also written to the seeded server (`SeededServer.markSeedChanged`): the test runner
  /// is restarted after a failure in an async test, which forgets this.
  static let changedBy = Mutex<String?>(nil)

  /// The page that marks a change of the chips seed.
  static let markPage = "chips-seed-changed"
}

protocol ChipsSeedTests: XCTestCase {}

extension ChipsSeedTests {
  func chipsServer() throws -> SeededServer {
    SeededServer(base: try Wrapper.value("DAYTHREAD_CHIPS_SERVER_URL"))
  }

  /// Today's page's stored document as the chips server holds it now: in `setUp`, the seed's.
  func chipsSeedDocument() async throws -> String {
    try await chipsServer().document(of: try Self.chipsPage)
  }

  /// Stops the test in `setUp` when an earlier restore did not land (here or on the server).
  func stopIfTheChipsSeedChanged() async throws {
    if let first = ChipsSeed.changedBy.withLock({ $0 }) { throw SeedChanged(first: first) }
    if let first = try await chipsServer().seedChangedMark(page: ChipsSeed.markPage) {
      throw SeedChanged(first: first)
    }
  }

  /// Ends the app and then, when the server's page is not `seed` byte for byte, saves `seed` back and waits until the
  /// server holds it; a restore that does not land marks the seed changed (here and on the server) and fails. As
  /// `LinesSeedTests.restoreTheSeedWhenDone`, on the chips server: the app is ended in a teardown block of its own,
  /// added after the restore's, so it runs first and cannot save over the restore.
  func restoreTheChipsSeedWhenDone(_ seed: String) {
    let testName = name
    let server = try? chipsServer()
    let page = try? Self.chipsPage
    addTeardownBlock {
      do {
        guard let server, let page else { throw RestoreFailed("the chips server or its day is not known") }
        if try await !server.document(of: page).utf8.elementsEqual(seed.utf8) {
          try await server.requireSave(pageId: page, document: seed)
        }
        try await server.requireSoon("today's chips page as the seed wrote it") {
          try await server.document(of: page).utf8.elementsEqual(seed.utf8)
        }
      } catch {
        let said = "\(testName) could not put today's chips page back (\(error))"
        ChipsSeed.changedBy.withLock { if $0 == nil { $0 = said } }
        var marked = (try? await server?.markSeedChanged(said, page: ChipsSeed.markPage)) != nil
        if !marked { marked = (try? await server?.markSeedChanged(said, page: ChipsSeed.markPage)) != nil }
        XCTFail("\(said); the seed is changed for the rest of this run\(marked ? "" : " (the server was not told)")")
      }
    }
    addTeardownBlock { XCUIApplication().terminate() }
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
