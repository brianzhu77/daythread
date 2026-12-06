import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

/// What every screen's notice does the same way (`native-phase-1.md` §15.6): an offer shown and followed while the
/// server's Undo slot holds it, the slot held and let go, an `Undo` taken, and where the notice sits.
@MainActor
@Suite struct ScreenNoticeTests {
  /// Wednesday, the day the harness's clock reads.
  private static let wednesday = LocalDate("2026-11-25")!

  /// What the screen tells the notice and hears from it.
  @MainActor
  final class ScreenSide {
    var actionIsOut = false
    var withdrawn: [String] = []
  }

  /// A model whose copy's Undo slot is `op1`, and a notice over a screen in a navigation controller in a window.
  @MainActor
  struct Hosted {
    let h: Harness
    let screen = ScreenSide()
    let host = UIViewController()
    let navigation: UINavigationController
    let window: UIWindow
    let screenNotice: ScreenNotice

    init() async throws {
      h = try await Harness(
        copy: try copy(
          pages: [page(ScreenNoticeTests.wednesday, [line("a", "Morning")])], tasks: [], undo: marker("op1", 1)),
        sleep: neverEnding)
      screenNotice = Self.notice(over: h.model, for: screen)
      navigation = UINavigationController(rootViewController: host)
      window = try testWindow(width: 402)
      try await Self.show(navigation, in: window, until: host)
      screenNotice.attach(to: host.view)
      screenNotice.place(in: host)
    }

    /// `root` in `window`, once `shown`'s view is in the window: where a screen's notice is placed as it appears.
    static func show(_ root: UIViewController, in window: UIWindow, until shown: UIViewController) async throws {
      window.rootViewController = root
      window.makeKeyAndVisible()
      try await soon {
        window.layoutIfNeeded()
        return shown.view.window === window
      }
    }

    static func notice(over model: AppModel, for screen: ScreenSide) -> ScreenNotice {
      ScreenNotice(
        model: model, sleep: neverEnding, voiceOverRunning: { false }, announce: { _ in },
        actionIsOut: { screen.actionIsOut }, onWithdrawn: { screen.withdrawn.append($0) })
    }

    /// The server's next workspace, whose slot is `op2`'s, arrives.
    func moveTheSlot() async throws {
      await h.server.add([
        .workspace(
          .full(
            try copy(
              revision: 2, pages: [page(ScreenNoticeTests.wednesday, [line("a", "Morning")])], tasks: [],
              undo: marker("op2", 2)),
            owner: "one"))
      ])
      await h.model.refresh()
    }

    func close() {
      window.isHidden = true
    }
  }

  private static let onToday = Notice(text: "On today", kind: .done, undoing: "op1")

  @Test func an_offer_that_uses_the_slot_is_withdrawn_when_the_slot_moves() async throws {
    let hosted = try await Hosted()
    let shown = hosted.screenNotice
    #expect(hosted.h.model.offersUndo("op1"))
    shown.show(Self.onToday, offering: ScreenNotice.Offer(operationId: "op1", usesSlot: true))
    #expect(shown.holdsSlot)
    #expect(hosted.h.model.holdsUndoSlot)

    try await hosted.moveTheSlot()
    try await soon { shown.notice.shown?.undoing == nil }
    #expect(shown.offer == nil)
    #expect(hosted.screen.withdrawn == ["op1"])
    #expect(!hosted.h.model.holdsUndoSlot)
    #expect(!shown.holdsSlot)
    #expect(shown.notice.shown?.text == "On today", "the words stay")
    hosted.close()
  }

  @Test func an_offer_that_does_not_use_the_slot_stays_when_the_slot_moves() async throws {
    let hosted = try await Hosted()
    let shown = hosted.screenNotice
    shown.show(Self.onToday, offering: ScreenNotice.Offer(operationId: "op1", usesSlot: false))
    #expect(!shown.holdsSlot)
    #expect(!hosted.h.model.holdsUndoSlot)

    try await hosted.moveTheSlot()
    try await soon { hosted.h.model.state.undoSlot?.operationId == "op2" }
    try await turns()
    #expect(shown.notice.shown?.undoing == "op1")
    #expect(shown.offer == ScreenNotice.Offer(operationId: "op1", usesSlot: false))
    #expect(hosted.screen.withdrawn.isEmpty)
    #expect(!shown.holdsSlot)
    #expect(!hosted.h.model.holdsUndoSlot)
    hosted.close()
  }

  @Test func the_slot_is_held_while_an_action_is_out() async throws {
    let hosted = try await Hosted()
    let shown = hosted.screenNotice
    hosted.screen.actionIsOut = true
    shown.noteSlot()
    #expect(shown.holdsSlot)
    #expect(hosted.h.model.holdsUndoSlot)

    hosted.screen.actionIsOut = false
    shown.noteSlot()
    #expect(!shown.holdsSlot)
    #expect(!hosted.h.model.holdsUndoSlot)
    hosted.close()
  }

  @Test func a_screen_notice_gone_lets_go_of_the_slot() async throws {
    let hosted = try await Hosted()
    var held: ScreenNotice? = Hosted.notice(over: hosted.h.model, for: hosted.screen)
    held?.show(Self.onToday, offering: ScreenNotice.Offer(operationId: "op1", usesSlot: true))
    #expect(held?.holdsSlot == true)
    #expect(hosted.h.model.holdsUndoSlot)

    held = nil
    try await soon { !hosted.h.model.holdsUndoSlot }
    hosted.close()
  }

  @Test func take_is_false_for_another_operation_and_after_a_withdrawal() async throws {
    let hosted = try await Hosted()
    let shown = hosted.screenNotice
    shown.show(Self.onToday, offering: ScreenNotice.Offer(operationId: "op1", usesSlot: true))
    #expect(!shown.take("op9"))
    #expect(shown.offer == ScreenNotice.Offer(operationId: "op1", usesSlot: true), "another's tap forgets nothing")

    try await hosted.moveTheSlot()
    try await soon { shown.notice.shown?.undoing == nil }
    #expect(!shown.take("op1"))
    hosted.close()
  }

  @Test func take_commits_before_it_reads_the_slot() async throws {
    let hosted = try await Hosted()
    let shown = hosted.screenNotice
    shown.show(Self.onToday, offering: ScreenNotice.Offer(operationId: "op1", usesSlot: true))
    var committed = false
    let taken = shown.take("op1") {
      committed = true
      // His words, ahead of the state: the slot would be taken by them before the Undo reached it.
      hosted.h.model.wrote(
        pageId: "day:2026-11-25", document: "[\(line("a", "Morning!"))]", singleDeleteIds: [],
        startedFrom: "[\(line("a", "Morning"))]", owner: "one")
    }
    #expect(committed)
    #expect(!taken)
    #expect(shown.notice.shown?.undoing == nil, "the Undo withdrawn")
    #expect(shown.offer == nil)
    hosted.close()
  }

  @Test func say_a_failure_shows_not_done_with_no_offer() async throws {
    let hosted = try await Hosted()
    let shown = hosted.screenNotice
    #expect(shown.say(.notDone) == nil)
    #expect(shown.notice.shown == Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil))
    #expect(shown.offer == nil)
    hosted.close()
  }

  @Test func show_with_no_offer_clears_the_offer_kept() async throws {
    let hosted = try await Hosted()
    let shown = hosted.screenNotice
    shown.show(Self.onToday, offering: ScreenNotice.Offer(operationId: "op1", usesSlot: true))
    #expect(shown.holdsSlot)

    shown.show(Notice(text: "Couldn't find that line", kind: .notFound, undoing: nil), offering: nil)
    #expect(shown.offer == nil)
    #expect(!shown.holdsSlot)
    #expect(!hosted.h.model.holdsUndoSlot)
    hosted.close()
  }

  @Test func placed_over_the_navigation_view_under_its_bar() async throws {
    let h = try await Harness(
      copy: try copy(pages: [page(Self.wednesday, [line("a", "Morning")])], tasks: []), sleep: neverEnding)
    let screen = ScreenSide()

    // In a navigation controller.
    let placed = Hosted.notice(over: h.model, for: screen)
    let host = UIViewController()
    let navigation = UINavigationController(rootViewController: host)
    let window = try testWindow(width: 402)
    try await Hosted.show(navigation, in: window, until: host)
    placed.attach(to: host.view)
    #expect(placed.notice.superview === host.view)
    #expect(placed.notice.frame == host.view.bounds)

    placed.place(in: host)
    #expect(placed.notice.superview === navigation.view)
    #expect(placed.notice.frame == navigation.view.bounds)
    #expect(placed.notice.barGuide === host.view.safeAreaLayoutGuide)
    #expect(navigation.view.subviews.last === placed.notice)

    navigation.view.addSubview(UIView())
    placed.place(in: host)
    #expect(navigation.view.subviews.last === placed.notice, "brought to the front again")
    #expect(placed.notice.superview === navigation.view)
    window.isHidden = true

    // Alone.
    let alone = Hosted.notice(over: h.model, for: screen)
    let bare = UIViewController()
    let bareWindow = try testWindow(width: 402)
    try await Hosted.show(bare, in: bareWindow, until: bare)
    alone.attach(to: bare.view)
    alone.place(in: bare)
    #expect(alone.notice.superview === bare.view)
    #expect(alone.notice.barGuide == nil)
    bareWindow.isHidden = true

    // Out of its navigation controller and shown alone: the notice comes back over the controller's own view and
    // leaves the bar's guide.
    let moved = Hosted.notice(over: h.model, for: screen)
    let leaving = UIViewController()
    let leavingNavigation = UINavigationController(rootViewController: leaving)
    let leavingWindow = try testWindow(width: 402)
    try await Hosted.show(leavingNavigation, in: leavingWindow, until: leaving)
    moved.attach(to: leaving.view)
    moved.place(in: leaving)
    #expect(moved.notice.barGuide === leaving.view.safeAreaLayoutGuide)
    leavingWindow.rootViewController = nil
    leavingNavigation.setViewControllers([], animated: false)
    #expect(leaving.navigationController == nil)
    try await Hosted.show(leaving, in: leavingWindow, until: leaving)
    moved.place(in: leaving)
    #expect(moved.notice.superview === leaving.view)
    #expect(moved.notice.frame == leaving.view.bounds)
    #expect(moved.notice.barGuide == nil)
    leavingWindow.isHidden = true
  }

  @Test func the_day_screens_notice_sits_over_its_navigation_view() async throws {
    let h = try await Harness(
      copy: try copy(pages: [page(Self.wednesday, [line("a", "Morning")])], tasks: []), sleep: neverEnding)
    let day = try RowScreen(h.model)
    try await soon {
      day.screen.notice.superview != nil && day.screen.notice.superview === day.screen.navigationController?.view
    }
    #expect(day.screen.notice.barGuide === day.screen.view.safeAreaLayoutGuide)
    day.close()
  }
}
