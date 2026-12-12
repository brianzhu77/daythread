# Slice 1f.3b: the `@` date list on the simulator

These screenshots come from `ChipsUITests/testTheDateListLooks` (`native/UITests/ChipsUITests.swift`), run on request:

```
TEST_RUNNER_DAYTHREAD_DATE_LIST_LOOKS=1 native/scripts/ui-test.sh -only-testing:DaythreadUITests/ChipsUITests/testTheDateListLooks
```

- **Where they were taken.** iPhone 17 simulator, iOS 26.5, window 402 x 874 points, 2026-12-11 between 13:07 and
  13:12 MST, and the `four-days-below-*` shots between 13:37 and 13:45 MST.
- **The data.** The chips seed on the local server 3751, with seeded data only. Its today is Fri, Dec 11, 2026. Each
  launch's change was put back before the next launch, and the class's restore put the seed back at the end.
- **The code.** Every shot but `four-days-below-*` was taken at `a0dbc1ad` with this test added before it was
  committed. `a0dbc1ad` is the slice's branch at Task 8's second commit; it is not on main. The test was committed in
  `3a35e161`. The `four-days-below-*` shots were taken in fix round 1, at `3a35e161` with that round's test change
  added before it was committed. No app code was changed for either.
- **How they were captured.** Each picture is an XCUITest attachment (`XCUIScreen.main.screenshot()`) copied out of the
  result bundle with `xcrun xcresulttool export attachments`.
- **Text size and appearance.** "Default" is the default text size. "Largest" is AX5, set by the app's launch argument
  `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`. Light and dark were set with
  `XCUIDevice.shared.appearance`, and the appearance was put back to light afterwards.
- **Not shown.** iPad and the Mac (there is one simulator), the badges (they appear only from 900 points wide), and
  VoiceOver.

Frames are in points, given as (x, y, width, height). The keyboard's top was 583 in every shot. For each shot the test
asserted that:

- the panel is inside the window, at least 10 points inside its sides, and at least 10 points clear of the keyboard and
  of the `@`'s line;
- the rows wholly inside the panel are the expected titles, in order;
- the first row is highlighted;
- each shown title is whole inside its row;
- no badge is shown.

## Default size (light and dark: the same frames)

- `four-days-after-review-default-light.png`, `four-days-after-review-default-dark.png`. The caret was put at the end
  of `Review the notes`, Return was typed, then `@`. The new line sits just above the keyboard, at (57, 537, 329 x
  20.33). The panel opens above it at (57, 318, 280 x 208) and holds four rows of 52 points: `Fri, Dec 11` (highlighted
  in grey), `Sat, Dec 12`, `Sun, Dec 13` and `Mon, Dec 14`. There is no badge. The panel's bottom is 11 points above the
  line and 57 above the keyboard. It covers the `Good Stuffs` and `Notes` headings and the lines above.
- `four-days-below-default-light.png`, `four-days-below-default-dark.png`. This is a third launch. The caret was put at
  the end of `Review the notes` and Return was typed, which brought the keyboard up and scrolled the page to its end.
  Then a tap put the caret in the seed's empty bullet line under `Events` (below `Standup`), and `@` was typed there.
  That line stands high on the screen, at (57, 268.33, 329 x 20.33). The panel opens below it at (57, 299.33, 280 x
  208), with its top 10.67 points below the line's bottom and its bottom 75.67 above the keyboard. It holds the four
  days, 52 points each: `Fri, Dec 11` (highlighted), `Sat, Dec 12`, `Sun, Dec 13` and `Mon, Dec 14`. It covers the
  `Good Stuffs` and `Notes` headings. Asserted: the panel's top is below the line's bottom.
- `tomorrow-3pm-default-light.png`, `tomorrow-3pm-default-dark.png`. The same line now reads `@tomorrow 3pm`. The panel
  has one row, `Sat, Dec 12`, highlighted, at (57, 474, 280 x 52), 11 points above the line. It has no badge (no
  `3:00 PM`).
- `chip-made-default-light.png`, `chip-made-default-dark.png`. Return was typed at the list. The line is now the pill
  `Tomorrow · 3 PM` (the calendar symbol on a quiet fill), with the caret right after the pill and its space. The list
  is gone and the keyboard is kept (lower case now). The server held exactly the chip of tomorrow at 15:00, a new event
  id and a plain space.
- `four-days-above-the-keyboard-default-light.png`, `four-days-above-the-keyboard-default-dark.png`. This is a second
  launch. The caret was put at the end of the page's last line (`Pack the tent … and leave early`), Return was typed,
  then `@`. The new line is the page's last, just over the keyboard, at (57, 537, 329 x 20.33). The panel holds the
  same four days, `Fri, Dec 11` highlighted, above the line at (57, 318, 280 x 208), covering `Standup`, the `Trip`
  heading and the long line. Asserted: the panel's bottom is above the line's top.
- `nov-hint-default-light.png`, `nov-hint-default-dark.png`. The same line now reads `@Nov`. The panel holds the hint
  alone at (57, 457.67, 280 x 68.33): `Keep typing a date` with `Nov 20 · Fri · 3pm` under it, both in the quiet,
  disabled grey of the system's subtitle cell. The hint is not highlighted, and there is no date row. Its value read
  `Nov 20 · Fri · 3pm`.

## Largest size, AX5 (light and dark: the same frames)

- `four-days-after-review-largest-light.png`, `four-days-after-review-largest-dark.png`. The new line after `Review the
  notes` is at (109, 494, 277 x 63.33). The panel is 360 points wide, at (32, 126, 360 x 357), above the line, 11
  points clear of it and 100 clear of the keyboard. Its height is bounded by the room above the line. Each date title
  fits one line in a 93.33-point row. Three rows are whole (`Fri, Dec 11` highlighted, `Sat, Dec 12`, `Sun, Dec 13`),
  and `Mon, Dec 14` is a fourth row cut by the panel's bottom edge, as the system draws a part-shown row. The list
  scrolls. There is no blank band under the rows. The fourth row's title is clipped: that is the system's scrolling
  list showing that more follows, and every row the test asserts is whole.
- `tomorrow-3pm-largest-light.png`, `tomorrow-3pm-largest-dark.png`. `@tomorrow 3pm` wraps to two lines at (109, 432,
  277 x 125.33). The panel has one row, `Sat, Dec 12`, highlighted, at (32, 327.67, 360 x 93.33). It is 11 points above
  the line and covers the second line of `Review the notes`.
- `chip-made-largest-light.png`, `chip-made-largest-dark.png`. The new line is the pill, cut to `Tomorr…` at the line's
  width, at (109, 432.33, 277 x 63.33). The caret stands after it at the line's trailing end, beside the line's grip,
  and the list is gone.
- `four-days-above-the-keyboard-largest-light.png`, `four-days-above-the-keyboard-largest-dark.png`. The new last line
  is at (109, 494, 277 x 63.33). The panel is at (32, 126, 360 x 357), above it, with the same rows as after `Review
  the notes`: three whole and the fourth cut at the edge.
- `four-days-below-largest-light.png`, `four-days-below-largest-dark.png`. Reached as at the default size. The empty
  line under `Events` is at (109, 215, 277 x 63.33), just under `Standup` and its `in Notes`. The panel opens below it
  too, at (32, 289, 360 x 267), 10.67 points below the line and 27 above the keyboard. Its height is bounded by the
  room below the line. Two rows are whole (`Fri, Dec 11` highlighted, `Sat, Dec 12`), and `Sun, Dec 13` is a third row
  cut by the panel's bottom edge: its title shows whole, the row's lower part does not. The list scrolls to
  `Mon, Dec 14`. The two whole rows are what the test asserts. Asserted: the panel's top is below the line's bottom.
- `nov-hint-largest-light.png`, `nov-hint-largest-dark.png`. The hint alone is at (32, 211, 360 x 272): `Keep typing a
  date` on two lines and `Nov 20 · Fri · 3pm` on two lines, all whole. It sits 11 points above `@Nov`'s line.

## What differs from the plan's expectation

- **The panel's position.** The brief asked for the four days below an `@`. On this seeded page the new line after
  `Review the notes` sits just over the keyboard, because the page ends three lines later. So the placement puts the
  panel above it, as Task 5 measured; that is the first look, and the page's last line is the second. A line higher up
  opens the panel below it: the seed's empty line under `Events`, reached with the keyboard already up, shown in
  `four-days-below-*` at both sizes.
- **How many rows show at AX5.** Ruling P23 expected about 2.4 two-line rows at the largest size, from a 390-point
  window where the panel is 350 wide. On the iPhone 17's 402-point window the panel is 360 wide. There every title fits
  on one line, and the panel shows three whole rows and part of a fourth.
