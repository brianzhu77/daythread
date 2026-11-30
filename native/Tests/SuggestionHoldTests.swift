import Foundation
import Testing

@testable import DaythreadCore
@testable import DaythreadUI

/// Thursday, the day these tests run on.
private let today = LocalDate("2026-11-26")!
/// Noon UTC on Thursday, Nov 26 2026: `at(0)`.
private let thursdayNoon = Date(timeIntervalSince1970: 1_795_694_400)
private let thursdayVisit = SuggestionHold.Visit(day: today, owner: "one")

private func at(_ seconds: TimeInterval) -> Date { thursdayNoon.addingTimeInterval(seconds) }

extension SuggestionHold {
  /// A draw of Thursday's visit at `seconds`; by default with suggestions ready and placed.
  fileprivate mutating func draw(
    at seconds: TimeInterval, ready: Bool = true, placesSuggestions: Bool = true, moreOpenOnScreen: Bool = false
  ) -> (answer: Answer, began: Bool) {
    draw(
      ready: ready, placesSuggestions: placesSuggestions, moreOpenOnScreen: moreOpenOnScreen, visit: thursdayVisit,
      now: at(seconds))
  }

  /// Held at 0: a draw with nothing ready opened the visit, he typed at 0, and the suggestions came at 0.
  fileprivate static func held(moreOpenOnScreen: Bool = false) -> SuggestionHold {
    var hold = SuggestionHold()
    _ = hold.draw(at: -1, ready: false, placesSuggestions: false)
    hold.typed(at: at(0))
    _ = hold.draw(at: 0, moreOpenOnScreen: moreOpenOnScreen)
    return hold
  }
}

/// §13.6: suggestions that come while he types wait 3 seconds after his last key, decided when a state is drawn.
@Suite struct SuggestionHoldTests {
  @Test func nothing_ready_forgets_the_hold() {
    var hold = SuggestionHold.held()
    #expect(hold.held)
    let drawn = hold.draw(at: 1, ready: false, placesSuggestions: false)
    #expect(drawn.answer == .everything)
    #expect(!hold.held)
    #expect(!hold.revealed)
  }

  @Test func the_first_draw_of_a_visit_shows_at_once() {
    var hold = SuggestionHold()
    hold.typed(at: at(-1))
    let drawn = hold.draw(at: 0)
    #expect(drawn.answer == .everything)
    #expect(!drawn.began)
    #expect(hold.revealed)
  }

  @Test func suggestions_after_a_draw_with_none_within_three_seconds_are_held() {
    var hold = SuggestionHold()
    _ = hold.draw(at: -2, ready: false, placesSuggestions: false)
    hold.typed(at: at(-1))
    let drawn = hold.draw(at: 0)
    #expect(drawn.answer == .held(keepingMoreOpen: false))
    #expect(drawn.began)
  }

  @Test func a_fold_on_screen_as_the_hold_begins_stays() {
    var hold = SuggestionHold()
    _ = hold.draw(at: -2, ready: false, placesSuggestions: false)
    hold.typed(at: at(-1))
    let began = hold.draw(at: 0, moreOpenOnScreen: true)
    #expect(began.answer == .held(keepingMoreOpen: true))
    let later = hold.draw(at: 1, moreOpenOnScreen: false)
    #expect(later.answer == .held(keepingMoreOpen: true))
  }

  @Test func three_seconds_exactly_is_not_held() {
    var hold = SuggestionHold()
    _ = hold.draw(at: -4, ready: false, placesSuggestions: false)
    hold.typed(at: at(-3.0))
    let drawn = hold.draw(at: 0)
    #expect(drawn.answer == .everything)
  }

  @Test func two_point_nine_seconds_is_held() {
    var hold = SuggestionHold()
    _ = hold.draw(at: -4, ready: false, placesSuggestions: false)
    hold.typed(at: at(-2.9))
    let drawn = hold.draw(at: 0)
    #expect(drawn.answer == .held(keepingMoreOpen: false))
  }

  @Test func a_hold_ends_at_the_first_draw_after_its_time() {
    var hold = SuggestionHold.held()
    let drawn = hold.draw(at: 3)
    #expect(drawn.answer == .everything)
    #expect(hold.revealed)
  }

  @Test func a_release_while_the_list_cannot_draw_is_due_at_the_next_draw() {
    var hold = SuggestionHold.held()
    let drawsNow = hold.release(listCanDrawNow: false)
    #expect(!drawsNow)
    #expect(hold.held)
    #expect(hold.releaseDue)
    let drawn = hold.draw(at: 1)
    #expect(drawn.answer == .everything)
  }

  @Test func a_release_the_list_can_draw_draws_now() {
    var hold = SuggestionHold.held()
    let drawsNow = hold.release(listCanDrawNow: true)
    #expect(drawsNow)
    #expect(!hold.held)
  }

  @Test func a_release_when_not_held_does_nothing() {
    var hold = SuggestionHold()
    _ = hold.draw(at: 0)
    let drawsNow = hold.release(listCanDrawNow: true)
    #expect(!drawsNow)
  }

  @Test func left_counts_from_the_last_key_and_a_clock_gone_back_is_now() {
    var hold = SuggestionHold()
    hold.typed(at: at(0))
    let left = hold.left(now: at(-5))
    #expect(left == 3)
    #expect(hold.lastTyped == at(-5))
  }

  @Test func came_back_after_its_time_releases() {
    var hold = SuggestionHold.held()
    let afterItsTime = hold.cameBack(now: at(5), today: today)
    #expect(afterItsTime)
    let withinIt = hold.cameBack(now: at(1), today: today)
    #expect(!withinIt)
    let onAnotherToday = hold.cameBack(now: at(5), today: LocalDate("2026-11-27")!)
    #expect(!onAnotherToday)
  }

  @Test func the_visit_ends_when_he_leaves_today_today_moves_or_the_account_changes() {
    let ends: [(drawing: LocalDate?, today: LocalDate, owner: String?)] = [
      (LocalDate("2026-11-25")!, today, "one"),
      (nil, today, "one"),
      (LocalDate("2026-11-27")!, LocalDate("2026-11-27")!, "one"),
      (today, today, "two"),
    ]
    for end in ends {
      var hold = SuggestionHold.held()
      let ended = hold.visitEnded(drawing: end.drawing, today: end.today, owner: end.owner)
      #expect(ended, "\(end)")
      #expect(hold.visit == nil, "\(end)")
      #expect(!hold.held, "\(end)")
    }
    var hold = SuggestionHold.held()
    let ended = hold.visitEnded(drawing: today, today: today, owner: "one")
    #expect(!ended)
    #expect(hold.held)
  }

  @Test func revealed_stays_while_suggestions_stand() {
    var hold = SuggestionHold()
    _ = hold.draw(at: -2)
    hold.typed(at: at(-1))
    let drawn = hold.draw(at: 0)
    #expect(drawn.answer == .everything)
  }

  @Test func while_held_suggestions_that_cannot_be_placed_keep_the_answer() {
    var held = SuggestionHold.held()
    let whileHeld = held.draw(at: 1, placesSuggestions: false)
    #expect(whileHeld.answer == .held(keepingMoreOpen: false))
    var shown = SuggestionHold()
    let notHeld = shown.draw(at: 0, placesSuggestions: false)
    #expect(notHeld.answer == .everything)
  }
}
