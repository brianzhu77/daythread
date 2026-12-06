import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadEditor
@testable import DaythreadUI

/// Wednesday, the day the harness's clock shows.
private let today = LocalDate("2026-11-25")!

private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

/// Leaving the Today tab saves what he wrote there at once (`native-phase-1.md` §15.7, D9): the web flushes a page's
/// save on leaving it, and a to-do just typed must be in Tasks when he gets there. The engine's own wait after a
/// change never runs out in these tests, so only the leaving can send.
@MainActor
@Suite struct LeavingTodayTests {
  private let typed = page(today, [line("l1", "Buy milk and more")])

  private func harness() async throws -> Harness {
    try await Harness(
      copy: try copy(pages: [page(today, [line("l1", "Buy milk")])], tasks: []), sleep: neverEnding)
  }

  /// The signed-in app's tab bar in a phone-sized window, its day screen drawn.
  private func hosted(_ h: Harness) throws -> (tabs: AppTabBarController, window: UIWindow) {
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    let tabs = try #require(root.children.first as? AppTabBarController)
    tabs.dayScreen.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    return (tabs, window)
  }

  /// The line that reads `words`, with the caret at its end; the keyboard's own path types from there.
  private func lineView(_ words: String, in screen: DayViewController) throws -> UITextView {
    let list = try #require(screen.list)
    let found = try #require(list.visibleCells.lazy.compactMap { Self.textView(in: $0) }.first { $0.text == words })
    #expect(found.becomeFirstResponder())
    found.selectedRange = NSRange(location: (found.text as NSString).length, length: 0)
    return found
  }

  private static func textView(in view: UIView) -> UITextView? {
    if let view = view as? UITextView { return view }
    return view.subviews.lazy.compactMap { textView(in: $0) }.first
  }

  /// The documents of every `save-editor` sent so far.
  private func savedDocuments(_ h: Harness) async -> [String?] {
    await h.server.sent.filter { type(of: $0) == "save-editor" }.map { $0.objectValue?["document"]?.stringValue }
  }

  @Test func leaving_the_today_tab_sends_his_words_at_once() async throws {
    let h = try await harness()
    let (tabs, window) = try hosted(h)
    await h.server.add([savedAs(try changes(from: 1, to: 2, pages: [typed]))])
    try lineView("Buy milk", in: tabs.dayScreen).insertText(" and more")
    await h.engine.settled()
    #expect(await h.server.sent.isEmpty, "the engine's wait has not run out: nothing is sent while he is on Today")

    tabs.selectedTab = tabs.tabs[1]

    try await eventually { await savedDocuments(h).contains { words(of: $0) == ["Buy milk and more"] } }
    let saved = await h.server.sent.filter { type(of: $0) == "save-editor" }
    #expect(saved.count == 1)
    #expect(saved.first?.objectValue?["pageId"]?.stringValue == "day:2026-11-25")
    window.isHidden = true
  }

  @Test func leaving_the_today_tab_commits_his_composition_first() async throws {
    let h = try await harness()
    let (tabs, window) = try hosted(h)
    await h.server.add([savedAs(try changes(from: 1, to: 2, pages: [page(today, [line("l1", "Buy milk今")])]))])
    let text = try lineView("Buy milk", in: tabs.dayScreen)
    text.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    #expect(text.markedTextRange != nil)

    tabs.selectedTab = tabs.tabs[1]

    // Observed: with the save in place, a check made right after the selection still found the line composing, and
    // one made by waiting passed; the screen is told it is going some turns after the selection, not inside it.
    try await soon { text.markedTextRange == nil }
    try await eventually { await savedDocuments(h).contains { words(of: $0) == ["Buy milk今"] } }
    window.isHidden = true
  }

  /// Flips to the Tasks tab and waits until the day screen is off the window, which is after the screen has been told.
  private func leave(_ tabs: AppTabBarController) async throws {
    tabs.selectedTab = tabs.tabs[1]
    try await soon { tabs.dayScreen.viewIfLoaded?.window == nil }
  }

  @Test func leaving_again_with_nothing_new_sends_nothing_more() async throws {
    let h = try await harness()
    let (tabs, window) = try hosted(h)
    await h.server.add([savedAs(try changes(from: 1, to: 2, pages: [typed]))])
    try lineView("Buy milk", in: tabs.dayScreen).insertText(" and more")
    try await leave(tabs)
    try await eventually { await savedDocuments(h).count == 1 }
    await h.engine.settled()

    tabs.selectedTab = tabs.tabs[0]
    try await soon { tabs.dayScreen.viewIfLoaded?.window != nil }
    try await leave(tabs)
    try await turns()

    #expect(await h.server.sent.count == 1, "one save, for the one thing he wrote")
    window.isHidden = true
  }

  @Test func leaving_with_nothing_written_sends_nothing() async throws {
    let h = try await harness()
    let (tabs, window) = try hosted(h)
    // On the window first: otherwise the wait for it to be off would hold before any leaving.
    try await soon { tabs.dayScreen.viewIfLoaded?.window != nil }
    await h.engine.settled()
    let before = await h.server.sent.count

    try await leave(tabs)
    try await turns()

    #expect(await h.server.sent.count == before)
    window.isHidden = true
  }

  @Test func a_sheet_over_the_day_screen_neither_commits_nor_saves() async throws {
    let h = try await harness()
    let (tabs, window) = try hosted(h)
    let text = try lineView("Buy milk", in: tabs.dayScreen)
    text.insertText(" and more")
    text.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    let sheet = UIViewController()
    sheet.modalPresentationStyle = .pageSheet

    tabs.dayScreen.present(sheet, animated: false)
    try await soon { sheet.viewIfLoaded?.window != nil && !sheet.isBeingPresented }
    try await turns()

    #expect(text.markedTextRange != nil, "a sheet is not leaving the screen: his composition goes on")
    #expect(await h.server.sent.isEmpty, "and nothing of his is sent")
    sheet.dismiss(animated: false)
    window.isHidden = true
  }
}
