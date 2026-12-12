# Slice 1f.4: the phone's formatting bar on the simulator

These screenshots come from `BarUITests/testTheBarLooks` (`native/UITests/BarUITests.swift`), run on request:

```
TEST_RUNNER_DAYTHREAD_BAR_LOOKS=1 native/scripts/ui-test.sh -only-testing:DaythreadUITests/BarUITests/testTheBarLooks
```

- **Where they were taken.** iPhone 17 simulator, iOS 26.5, window 402 x 874 points, 2026-12-12 between 02:41 and
  02:46 MST. The run took 277.6 seconds. In Task 11's fix round 1 the test was run again (03:14 to 03:20 MST, 292.9
  seconds, at `5205b3c4` with the round's test change added), now also checking the bar while Aa's menu is open; the
  pictures were kept from the first run, since that change made no difference to what is on the screen.
- **The data.** The lines seed on the local server 3750, with seeded data only. Nothing was written: each shot is a
  fresh launch with the caret put at the end of the seed's `Long walk` bullet, under `Good Stuffs`.
- **The code.** Taken at `11d5d819` (slice 1f.4's Task 11 branch, after the bar's fit fix `2136af89`; not on main) with
  this test added before it was committed. No app code was changed.
- **How they were captured.** Each picture is an XCUITest attachment (`XCUIScreen.main.screenshot()`) copied out of the
  result bundle with `xcrun xcresulttool export attachments`.
- **Text size and appearance.** "Default" is the default text size. "Largest" is AX5, set by the app's launch argument
  `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`. Light and dark were set with
  `XCUIDevice.shared.appearance`, and the appearance was put back to light afterwards.
- **Not shown.** Phones narrower than 402 points (there is one simulator; the layouts at 320, 347, 375, 390 and 393
  points, five items below 368, are proven by the hosted `BarFitTests` only), landscape, iPad's groups and the Mac's Format menu, and VoiceOver. The
  system's large-content viewer is not in these shots; it was seen at the largest size in Task 11's probe (the plan's
  "Decisions made while building", Task 11).

Frames are in points, given as (x, y, width, height). In every shot the bar's toolbar was at (0, 518, 402 x 48) and the
keyboard's top at 583. For each shot the test asserted that (for the four Aa-menu shots, from fix round 1's run; in the
first run those four were checked for the menu only):

- the seven buttons are `Line style`, `Insert block`, `Outdent`, `Indent`, `Undo`, `Redo`, `Hide keyboard`, in that
  order from the left, as XCUI lists them (with Aa's menu open it still lists all seven, though two are not drawn);
- the toolbar is inside the window and its bottom at or above the keyboard's top;
- for Aa's menu: the style items drawn run from `Body` upwards in the menu's order, `Bullet` is checked where drawn and
  no other item is; at the default size all eight are drawn;
- for the `/` list: its panel is inside the window and its bottom at least 10 points above the bar.

## The bar alone

- `bar-default-light.png`, `bar-default-dark.png`. Four glass capsules just above the keyboard: `[Aa +]`,
  `[outdent indent]`, `[undo redo]`, `[hide keyboard]`, the first starting 6 points from the left and the last ending 6
  from the right. The buttons are at `Line style` (11, 523, 40 x 38), `Insert block` (65), `Outdent` (125, 40 wide),
  `Indent` (179, 40 wide), `Undo` (241), `Redo` (293), `Hide keyboard` (353), each 38 x 38 but where said. Outdent and
  undo and redo are drawn dimmed (nothing to outdent or undo; `Long walk` is a top-level bullet); the rest are full
  colour. The page shows through the glass: the blurred `Notes` heading is under the `[Aa +]` capsule. In dark the
  capsules are dark glass with a light rim.
- `bar-largest-light.png`, `bar-largest-dark.png`. The page's text is at AX5 (`Good Stuffs`, `Slept well` and
  `Long walk` fill the screen's width) but the bar is the default size's bar, with the same frames: the cap
  (`maximumContentSizeCategory = .large`) holds it. Nothing is cut at either side. In the dark shot the caret is not
  drawn (it was between blinks). Under the bar, in the strip between the capsules and the keyboard (about y 550 to
  575), the tops of the page's large `Notes` heading show crisp, not blurred; it reads as clutter under the bar (also
  in `plus-list-largest-light.png`). That strip is the accessory's transparent container (Task 7), not the glass.

## Aa's menu

- `aa-menu-default-light.png`, `aa-menu-default-dark.png`. The menu opens above the bar at the left, over the page,
  with the system's ordering for a menu opened upwards: `Body` nearest the bar (y 458) and `Quote` at the top (y 164),
  each item 42 points tall and 250 wide at x 8. `Bullet` has the check mark and no other item does. The menu covers
  `Long walk`, the line being styled, and the `[Aa +]` capsule, which is not drawn while it is open (XCUI still lists
  Line style and Insert block, at their frames); the other three capsules stay visible to its right.
- `aa-menu-largest-light.png`, `aa-menu-largest-dark.png`. A finding. At AX5 the menu's items are 126 points tall
  (370 wide at x 8): the menu fills the screen's width above the bar and shows three items, `Heading 2` (y 122),
  `Heading 1` (248) and `Body` (374), opened scrolled to `Body`. `Bullet`, the checked item, is not drawn and is not in
  the accessibility tree until the menu is scrolled up by hand: at that size the menu does not show which style the
  line has. The menu is the system's own (`UIMenu` from the bar's button), the items' order and the scroll position
  are its own; a swipe tried on it in this test landed on the keyboard and closed the menu, so the test does not
  scroll it. The menu covers `Long walk` (seen blurred behind it) and, as at the default size, the `[Aa +]` capsule;
  it does not cover the other capsules. Left as the system draws it by the controller's P27.

## The `/` list from `+`

- `plus-list-default-light.png`, `plus-list-default-dark.png`. The `/` list's panel opens above the line at the right,
  from about x 112 to the window's right less 10, its top at about y 126 and its bottom about 39 points above the bar.
  Its rows are `Task` (highlighted in grey), `Bullet List`, `Heading 2`, `Heading 1`, `Heading 3`, `Quote` and, cut by
  the panel's bottom edge as the list scrolls, `Numbered List`. It covers the right half of `Events`, the events' rows
  and `Good Stuffs`; `Long walk` and the caret stay clear below it. The bar is unchanged under it.
- `plus-list-largest-light.png`, `plus-list-largest-dark.png`. At AX5 the panel is wider (from about x 32) and its rows
  are larger: `Task` (highlighted), `Bullet List`, `Heading 2`, and the top of `Heading 1` cut by the panel's bottom
  edge (the list scrolls). Its bottom stands just above `Long walk`'s line, about 80 points above the bar; the panel
  covers `Good Stuffs` but for its first letter. The bar is the default size's bar, as in the shots above.

The panel's frames in this section are read from the pictures (the test asserts them but does not print them).
