import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadEditor
@testable import DaythreadUI

/// Thursday, the day these tests run on.
private let thursday = LocalDate("2026-11-26")!
private let wednesday = LocalDate("2026-11-25")!
private let tuesday = LocalDate("2026-11-24")!
/// The later day with events and a to-do due.
private let sunday = LocalDate("2026-11-29")!
/// The later day whose one to-do due is done.
private let monday = LocalDate("2026-11-30")!
/// Noon UTC on Thursday, Nov 26 2026.
private let thursdayNoon = Date(timeIntervalSince1970: 1_795_694_400)
/// One second into Sunday, Nov 29 2026, UTC.
private let sundayMorning = Date(timeIntervalSince1970: 1_795_910_401)

private func filler(_ prefix: String, _ range: ClosedRange<Int>) -> [String] {
  range.map { line("\(prefix)\($0)", "Line \($0)") }
}

/// Today's page: twenty lines, `Notes` with `Dentist ` and Sunday's chip at 10:00 (`extraNotes` after it), forty lines.
/// Long enough for a jump to its line to put it a third of the way down.
private func todayLines(extraNotes: [String] = []) -> [String] {
  filler("p", 1...20)
    + [EventFixtures.heading("h-notes", "Notes"), line("dentist", "Dentist ").withChip(chip("e1", on: sunday, at: "10:00"))]
    + extraNotes + filler("n", 1...40)
}

private let trip = EventFixtures.document(
  "trip", "Trip notes", [EventFixtures.event("t1", "Flight to Lisbon ", chip("e2", on: sunday))])

private let tasks = [
  task("ferns", "Water the ferns", due: sunday),
  task("plants", "Water the plants", status: "done", due: monday),
]

/// The page `id` of `date`, holding no line.
private func dayPage(_ id: String, on date: LocalDate) -> JSONValue {
  .object([
    "id": .string(id), "type": .string("daily"), "date": .string(date.value), "title": .string(""),
    "document": .string("[]"),
  ])
}

extension String {
  /// A line's JSON with `chip` after its words.
  fileprivate func withChip(_ chip: String) -> String {
    replacingOccurrences(of: #""styles":{}}]"#, with: #""styles":{}},\#(chip)]"#)
  }
}

/// §16.8: a later day without a page shows its prompt in the header above the strip, `Planned or due this day`, and
/// the day's events rows with no page behind them; its page in Trash is not said; `createPage(on:)` decides from the
/// day's content at the call.
@MainActor
@Suite(.serialized) struct LaterDayTests {
  private let clock: Clock = {
    let clock = Clock()
    clock.date = thursdayNoon
    return clock
  }()

  private func harness(_ pages: [JSONValue]? = nil) async throws -> Harness {
    try await Harness(
      copy: try copy(pages: pages ?? [page(thursday, todayLines()), trip], tasks: tasks), clock: clock,
      sleep: neverEnding)
  }

  /// The screen in its navigation, `402` points wide, on `day`, its header laid out once.
  private func screen(_ h: Harness, on day: LocalDate? = nil) async throws -> RowScreen {
    let shown = try RowScreen(h.model, on: day)
    try await soon { shown.screen.headerLayouts > 0 }
    shown.drawn()
    return shown
  }

  private func shownPrompt(_ ui: RowScreen) -> UIContentUnavailableConfiguration? {
    ui.drawn()
    let prompt = ui.screen.laterDayPromptView
    return prompt.isHidden ? nil : prompt.configuration as? UIContentUnavailableConfiguration
  }

  private func tapCreatePage(_ ui: RowScreen) throws {
    let configuration = try #require(shownPrompt(ui), "the prompt is shown")
    #expect(configuration.button.title == "Create page")
    configuration.buttonProperties.primaryAction?.performWithSender(nil, target: nil)
    ui.drawn()
  }

  /// The guest's frame in the list's content, laid out now.
  private func guestFrame(_ ui: RowScreen, _ id: String) throws -> CGRect {
    ui.drawn()
    let list = try #require(ui.screen.list)
    list.layoutIfNeeded()
    let index = try #require(ui.editor.orderedItems.firstIndex(of: .guest(id)), "no guest \(id)")
    return try #require(list.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame)
  }

  private func headerBottom(_ ui: RowScreen) throws -> CGFloat {
    let list = try #require(ui.screen.list)
    return ui.screen.headerView.convert(ui.screen.headerView.bounds, to: list).maxY
  }

  private var eventsLabel: String { DayGuests.eventsLabelID }

  /// The Events label, the first guest row, at or below the header's bottom.
  private func eventsUnderTheHeader(_ ui: RowScreen) -> Bool {
    guard let label = try? guestFrame(ui, eventsLabel), let bottom = try? headerBottom(ui) else { return false }
    return label.minY >= bottom - 0.5
  }

  // MARK: What shows

  @Test func the_prompt_sits_in_the_header_above_the_strip() async throws {
    let h = try await harness()
    let ui = try await screen(h)
    ui.screen.open(sunday)
    ui.drawn()

    let prompt = ui.screen.laterDayPromptView
    #expect(!prompt.isHidden)
    let empty = try #require(ui.screen.emptyState)
    #expect(prompt.configuration as? UIContentUnavailableConfiguration == empty)
    #expect(empty.text == "\(DayTitle.text(for: sunday)) hasn't happened yet")
    #expect(empty.text == "Sunday, Nov 29 hasn't happened yet")
    #expect(empty.button.title == "Create page")
    let stack = try #require(prompt.superview as? UIStackView, "the prompt is in the header's stack")
    #expect(stack.arrangedSubviews.firstIndex(of: prompt) == 1, "directly after the title's stack")
    let strip = try #require(stack.arrangedSubviews.firstIndex(of: ui.factsView), "the strip is in the same stack")
    #expect(strip > 1, "the strip after the prompt")
    #expect(ui.screen.list?.backgroundView == nil, "nothing in the list's background")
    ui.close()
  }

  @Test func planned_or_due_this_day_lists_the_to_dos_due() async throws {
    let h = try await harness()
    let ui = try await screen(h)

    ui.screen.open(sunday)
    ui.drawn()
    #expect(ui.factsModel.laterDay.map(\.taskId) == ["ferns"])
    #expect(ui.factsModel.laterDay.map(\.spoken) == ["Water the ferns, Due Sun"])
    #expect(!ui.factsView.isHidden, "the strip shows its part")

    ui.screen.open(monday)
    ui.drawn()
    #expect(ui.factsModel.laterDay.isEmpty, "the done to-do is not listed")
    #expect(ui.factsView.isHidden, "nothing else shows: no strip")
    ui.close()
  }

  @Test func the_events_rows_have_no_page() async throws {
    let h = try await harness()
    let ui = try await screen(h)
    ui.screen.open(sunday)
    ui.drawn()

    let guests = ui.screen.handedGuests
    #expect(guests.map(\.id) == [eventsLabel, DayGuests.eventRowID("e2"), DayGuests.eventRowID("e1")])
    #expect(guests.first?.words == "Events")
    func timed(_ guest: GuestRow) -> String? {
      if case .timed(let leading) = guest.kind { leading.text } else { nil }
    }
    #expect(guests.dropFirst().map { [timed($0) ?? "", $0.words, $0.detail] } == [
      ["All day", "Flight to Lisbon", "Trip notes"],
      ["10:00 AM", "Dentist", "Thu, Nov 26 · Notes"],
    ])
    #expect(!guests.contains { $0.detail.hasPrefix("in ") || $0.detail == "on this page" }, "no place is here")
    ui.close()
  }

  @Test func an_events_rows_tap_opens_the_line_on_another_day() async throws {
    let h = try await harness()
    let ui = try await screen(h)
    ui.screen.open(sunday)
    ui.drawn()
    let tripRow = try #require(ui.screen.handedGuests.first { $0.id == DayGuests.eventRowID("e2") })
    #expect(tripRow.tap == nil, "a line on a document page: no tap")
    let dentistRow = try #require(ui.screen.handedGuests.first { $0.id == DayGuests.eventRowID("e1") })
    #expect(dentistRow.tap != nil)

    ui.screen.openEvent("e1")
    try await soon { ui.screen.date == thursday && ui.screen.pendingJump == nil }
    ui.drawn()
    let list = try #require(ui.screen.list)
    list.layoutIfNeeded()
    let index = try #require(ui.editor.orderedItems.firstIndex(of: .line("dentist")))
    let dentistFrame = try #require(list.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame)
    let top = list.adjustedContentInset.top
    let third = top + (list.bounds.height - top - list.safeAreaInsets.bottom) / 3
    #expect(abs(dentistFrame.minY - list.contentOffset.y - third) <= 1, "Dentist a third of the way down")
    let tint = try #require(ui.editor.tintView, "the line is tinted")
    #expect(abs(tint.frame.minY - dentistFrame.minY) <= 1 && abs(tint.frame.height - dentistFrame.height) <= 1)
    #expect(ui.notice == nil)
    ui.close()
  }

  @Test func nothing_of_these_on_any_other_content() async throws {
    let lunch = line("lunch", "Lunch ").withChip(chip("e3", on: wednesday))
    let rent = line("rent", "Rent ").withChip(chip("e4", on: tuesday))
    let h = try await harness([
      page(thursday, todayLines(extraNotes: [lunch, rent])), trip,
      EventFixtures.trashed(dayPage("day:2026-11-24", on: tuesday)),
    ])
    let ui = try await screen(h)
    for (date, content) in [(thursday, "page"), (wednesday, "noPage"), (tuesday, "inTrash")] {
      ui.screen.open(date)
      ui.drawn()
      switch (content, ui.screen.content) {
      case ("page", .page?), ("noPage", .noPage?), ("inTrash", .inTrash?): break
      default: Issue.record("\(date.value) shows \(String(describing: ui.screen.content)), not \(content)")
      }
      #expect(ui.screen.laterDayPromptView.isHidden, "\(content): no prompt in the header")
      #expect(ui.factsModel.laterDay.isEmpty, "\(content): no Planned or due this day")
      if content != "page" {
        #expect(!ui.screen.handedGuests.contains { $0.id == eventsLabel }, "\(content): no Events label")
        #expect(ui.screen.list?.backgroundView != nil, "\(content): the state in the list's background")
      }
    }
    ui.close()
  }

  @Test func with_no_copy_shown_the_prompt_is_hidden() async throws {
    let h = try await harness()
    let ui = try await screen(h, on: sunday)
    #expect(shownPrompt(ui)?.button.title == "Create page")

    await h.server.add([.done])
    #expect(await h.model.signOut(discardingUnsent: true) == .signedOut)
    try await soon { h.model.workspace == nil }
    ui.drawn()
    #expect(ui.screen.laterDayPromptView.isHidden, "no sentence or Create page of the last account's")
    ui.close()
  }

  @Test func a_later_page_in_trash_shows_the_later_day_and_create_page_makes_a_new_one() async throws {
    let h = try await harness([
      page(thursday, todayLines()), trip, EventFixtures.trashed(dayPage("day:2026-11-29", on: sunday)),
    ])
    let ui = try await screen(h)
    ui.screen.open(sunday)
    ui.drawn()
    #expect(ui.screen.content == .notYet)
    let shown = try #require(shownPrompt(ui))
    #expect(shown.text == "Sunday, Nov 29 hasn't happened yet", "not \"The page for … is in Trash.\"")
    #expect(
      ui.screen.handedGuests.map(\.id) == [eventsLabel, DayGuests.eventRowID("e2"), DayGuests.eventRowID("e1")],
      "its events rows, as any later day without a page")

    await h.server.add([applied(try changes(from: 1, to: 2, pages: [dayPage("day:2026-11-29:2", on: sunday)]))])
    try tapCreatePage(ui)
    try await soon {
      ui.drawn()
      return ui.screen.content == h.model.workspace?.page("day:2026-11-29:2").map(DayContent.page)
    }
    if case .page(let made)? = ui.screen.content { #expect(made.id == "day:2026-11-29:2") }
    #expect(await h.server.sent == [Command.ensureDay(sunday)])
    #expect(ui.screen.laterDayPromptView.isHidden)
    ui.close()
  }

  @Test func the_headers_height_follows_the_prompts_failure_line() async throws {
    let h = try await harness()
    let ui = try await screen(h, on: sunday)
    try await soon { eventsUnderTheHeader(ui) }
    let before = ui.screen.laterDayPromptView.bounds.height
    #expect(before > 0)
    let layouts = ui.screen.headerLayouts

    // No answer scripted: the call fails for lack of network.
    try tapCreatePage(ui)
    try await soon {
      ui.drawn()
      return ui.screen.emptyState?.secondaryText == "Couldn't create a page · try again"
    }
    try await soon { ui.screen.headerLayouts > layouts }
    try await soon {
      ui.drawn()
      return ui.screen.laterDayPromptView.bounds.height > before + 1
    }
    #expect(shownPrompt(ui)?.secondaryText == "Couldn't create a page · try again")
    let first = try guestFrame(ui, eventsLabel)
    let bottom = try headerBottom(ui)
    #expect(first.minY >= bottom - 0.5, "the Events label at \(first.minY), the header ends at \(bottom)")
    #expect(await h.server.sent == [Command.ensureDay(sunday)])
    ui.close()
  }

  // MARK: createPage(on:)

  @Test func create_page_on_decides_from_the_content_then() async throws {
    // The screen showing today: opened and asked in the same turn, the later day is decided from the model, not from
    // what was drawn last.
    do {
      let h = try await harness()
      let ui = try await screen(h)
      ui.screen.open(sunday)
      ui.screen.createPage(on: sunday)
      try await soon {
        ui.drawn()
        return ui.screen.emptyState?.secondaryText == "Couldn't create a page · try again"
      }
      #expect(await h.server.sent == [Command.ensureDay(sunday)])
      ui.close()
    }
    // Sunday has a live page: nothing is sent.
    do {
      let h = try await harness([page(thursday, todayLines()), trip, dayPage("day:2026-11-29", on: sunday)])
      let ui = try await screen(h)
      ui.screen.open(sunday)
      ui.screen.createPage(on: sunday)
      try await soon {
        ui.drawn()
        return ui.screen.content == h.model.workspace?.dayPage(sunday).map(DayContent.page)
      }
      try await turns()
      #expect(await h.server.sent == [], "a day with its page")
      ui.close()
    }
    // One out already: the second sends nothing.
    do {
      let h = try await harness()
      let ui = try await screen(h, on: sunday)
      await h.server.holdCommands()
      ui.screen.createPage(on: sunday)
      await h.server.callHeld()
      ui.screen.createPage(on: sunday)
      await h.server.release()
      try await soon {
        ui.drawn()
        return ui.screen.emptyState?.secondaryText == "Couldn't create a page · try again"
      }
      #expect(await h.server.sent == [Command.ensureDay(sunday)], "the first only")
      ui.close()
    }
    // Sunday became today by the clock: the engine asks for today's page, not this.
    do {
      let h = try await harness()
      let ui = try await screen(h)
      ui.screen.open(sunday)
      clock.date = sundayMorning
      h.model.checkToday()
      #expect(h.model.today == sunday)
      ui.screen.createPage(on: sunday)
      try await soon {
        ui.drawn()
        return ui.screen.content == .askingForToday
      }
      try await turns()
      #expect(await h.server.sent == [], "today is asked for by the engine")
      ui.close()
    }
  }

  @Test func create_page_with_the_screen_off_its_window_draws_the_day_as_it_appears() async throws {
    let h = try await harness()
    let tabs = AppTabBarController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = tabs
    tabs.selectedTab = tabs.tabs[1]
    window.makeKeyAndVisible()
    window.layoutIfNeeded()
    let dayScreen = tabs.dayScreen
    #expect(dayScreen.viewIfLoaded?.window == nil, "the day screen is not in the window")

    await h.server.holdCommands()
    dayScreen.open(sunday)
    dayScreen.createPage(on: sunday)
    await h.server.callHeld()
    #expect(await h.server.sent == [Command.ensureDay(sunday)])

    tabs.selectedTab = tabs.tabs[0]
    window.layoutIfNeeded()
    try await soon {
      window.layoutIfNeeded()
      guard dayScreen.viewIfLoaded?.window != nil, !dayScreen.laterDayPromptView.isHidden,
        let shown = dayScreen.laterDayPromptView.configuration as? UIContentUnavailableConfiguration
      else { return false }
      return shown.button.showsActivityIndicator && !shown.buttonProperties.isEnabled
    }
    #expect(dayScreen.date == sunday)

    await h.server.add([applied(try changes(from: 1, to: 2, pages: [dayPage("day:2026-11-29", on: sunday)]))])
    await h.server.release()
    try await soon {
      dayScreen.updatePropertiesIfNeeded()
      return dayScreen.content == h.model.workspace?.dayPage(sunday).map(DayContent.page)
    }
    #expect(dayScreen.laterDayPromptView.isHidden)
    window.isHidden = true
  }
}
