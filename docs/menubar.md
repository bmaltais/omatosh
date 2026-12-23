# The menu bar: what was decided, and why

Goal: Omarchy's top bar looks like the recent macOS menu bar, delivered by the look (the themes plus the opt-in extra `menubar`),
without forking Omarchy. The one widget it moves is the clock, to the far right as in macOS; nothing is added or removed.

![The bar in Glassy dark and Glassy light, over a generated backdrop](menubar.jpg)

*The real Omarchy shell's bar in the private test session (`tests/bar.sh`), over a generated plasma backdrop: Glassy dark above, Glassy
light below, with the usual widgets (menu, workspaces, audio, network, Bluetooth) and the clock at the far right; the two icons in the middle are
widgets of the bar's centre sections (indicators, weather), which stay where they were.*

## What ships

| Where | What |
|---|---|
| `themes/glassy*/shell.bar.toml` | The theme's `[bar]` section (Omarchy's `shell.<section>.toml` override, `docs/theming.md`): the theme's own background and text colours, the designed glass as the background alpha, height 24. |
| `lua/glassy.lua` | The blur rule for the shell's bar (`omarchy-bar` layer), loaded with the theme. |
| `./extras on menubar` | What a theme cannot set: bar background `opaque`, position `top`, the clock format `ddd d MMM HH:mm`, and the clock at the far right. Remembered once, put back by `off` and `uninstall.sh`. |
| `./dress` | A dressed theme gets the same bar, rendered from its palette (`colour/dress_files.py: shell_bar_toml`); `--refresh-modules` (`install.sh` runs it) adds it to themes dressed before. |

## Decisions, with their basis

Each of these can be overturned; the basis says what would have to change.

1. **Height 24.** The macOS menu bar is 24 pt on a display without a notch; Omarchy's own is 26. `size-horizontal` is the height at
   Omarchy's font base of 12 and scales with the font, so the bar keeps the proportion. The usual widgets fit (`menubar.jpg`).
2. **The glass is the designed glass of the windows (0.62 dark, 0.73 light), not Omarchy's `glassy` bar.** Omarchy's `glassy`
   background caps the bar's alpha at 0.35 (`Bar.qml`: `glassBackground`), and its text is one fixed colour. The look's contract
   (`scripts/check-colors.py`, the same one the terminals keep) is text at 4.5:1 over both a black and a white backdrop, the white one dimmed by
   the theme's blur brightness (0.8 dark, 1.0 light). Measured on the theme's colours:

   | Text over the bar | black backdrop | white backdrop |
   |---|---|---|
   | Glassy dark, designed glass 0.62 | 16.4 | **5.7** |
   | Glassy dark, Omarchy `glassy` 0.35 | 17.2 | **2.9** |
   | Glassy light, designed glass 0.73 | 8.1 | 15.9 |
   | Glassy light, Omarchy `glassy` 0.35 | **2.3** | 16.4 |

   The `glassy` background fails the contract on the wallpaper that is the opposite of the theme, and no fixed text colour can pass
   both. The designed glass passes, and `tests/bar.sh` reads it back from screenshots of the real bar (dark over white 5.6, light over
   black 8.1, the bar's grey within a few levels of the sum). The same alpha as the titlebars and terminals also makes the bar the same
   glass as the windows.
3. **`opaque` is the background that shows it.** The theme's `background-alpha` is used as it is only by the `opaque` background
   (`glassy` takes `min(alpha, 0.35)`, `none` draws no background). So the extra sets `opaque`: in a Glassy theme Omarchy's "opaque"
   is "the theme's own bar background", which here is frosted glass. In any other theme `opaque` stays opaque, so the extra does
   nothing to the look of other themes, and `off` puts the earlier background back. `glassy` was the first idea; the measurement
   above is why it is not used.
4. **`none` (clear) is not used.** It is the closest to macOS 26's nearly transparent bar and Omarchy picks a text colour from the
   wallpaper, but it needs ImageMagick and a wallpaper to sample, has no blur or tint, and its readability is Omarchy's, not the look's.
   It stays one command away: `omarchy bar background none` (the slim height stays, from the theme).
5. **The blur is the theme's own rule.** Omarchy adds the `omarchy-bar` blur rule only with its `glassy` bar toggle. Without it a
   translucent bar shows the wallpaper sharp, and the text loses its margin (4.2:1 over pure white instead of 5.6). The rule is two
   lines in `lua/glassy.lua` (`ignore_alpha = 0.3`, so the alpha has to stay above 0.3: `check-colors.py` checks it). `tests/bar.sh` puts
   a black-and-white checkerboard behind the bar and reads it back smooth (spread 0; 49 with the rule removed). Setting Blur to 0 in the
   panel turns the bar's blur off with the windows'; then, as for the terminals, the contract's dimming no longer holds over a pure white
   wallpaper (about 4.3:1 for the dark look).
6. **The Glass slider does not move the bar.** The terminals and titlebars follow it live, because the settings panel rewrites files
   that the compositor re-reads. The bar's alpha is in `shell.toml`, which Omarchy renders when a theme is set; rewriting the generated file of the
   active theme is not a supported edit. So the bar has the designed value. Following the slider would need Omarchy to offer a live way to set the bar's alpha.
7. **Left: Omarchy's menu icon and the workspaces, untouched. No File / Edit / View.** Omarchy cannot offer an app's real menus to the
   shell, and a menu that does nothing is worse than none. The extra adds and removes no widget, and moves none but the clock (decision 8).
8. **The clock goes to the far right, with the macOS format** (owner's request, 2026-12-23: "move the clock to the right like macOS").
   macOS keeps the clock at the right end of the menu bar. `on` moves `omarchy.clock` to the end of the bar's `right` section
   (`omarchy bar move omarchy.clock --from-section S --from-index N --section right --index N`, naming the exact entry measured, which keeps the widget's own options: `format`, `formatAlt`,
   `verticalFormat`; the tests read `formatAlt` back after the move and after the restore). The format is `ddd d MMM HH:mm`
   (Tue 23 Dec 14:05), set through `omarchy bar set`, and only when the clock has a format of its own on the bar: that command can
   write a format but not take one back out, so a clock without one is left alone and the output says so. `formatAlt` (right click)
   and the vertical format are not touched.
   - Where the clock was (its section and index) is read from the layout `omarchy bar` itself reads (`shell.json`, or Omarchy's default
     when it is empty or blank, or has no `bar` key, as the shell then draws its built-in bar; read only, never written by us) and
     recorded with the other earlier values.
   - A bar with no `omarchy.clock`, or a clock already at the far right, records and moves nothing, and `on` says so.
   - With the clock gone from the centre, nothing else is touched: the widgets of `centerBegin` and `centerEnd` stay where they are and
     the shell centres them as one group, so they meet in the middle of the bar, side by side (see the picture above: indicators and
     weather). A bar with nothing else in the centre sections has an empty middle, as macOS's has.
   - The first `on` records the place; a second `on` keeps that record (and moves nothing when the clock is still at the far right).
     A record of the previous version has no place: a later `on` records the clock's place then, an `off` leaves the clock where it is.
   - A hand-edited bar with two clocks: the first one found (the shell's section order) is the one moved, by its exact section and
     index, so the other stays where it is; `off` moves back the entry at the end of `right`, by its exact index. A bar whose `right`
     already ends with a clock counts as already at the far right, and nothing is moved.
   - `off` moves the clock back to the recorded section and index only while it is still where we put it, the end of `right`. A clock
     you moved since (or one with a widget after it now) stays, and `off` says "the clock was moved since: kept as it is"; one already
     back at its place is "already as before".
9. **Position top**, as macOS. Set through `omarchy bar position`.
10. **Put-back discipline** (as the `dock` extra): the first `on` records the background, position and clock format in
    `~/.local/state/omatosh/menubar.json` (and the clock's place, decision 8); a second `on` never records our own changes as the original. `off` puts back each setting only
    while it is still the one we set, so a change you made since (a double-click on the bar cycles its background) stays, and says so (a setting that already equals the recorded original is reported as already as before).
    The record is deleted only when everything is back; a failure (no shell for the clock's format or its move) keeps it and says to run `off` again. A damaged
    record is named and nothing changes. All edits go through `omarchy bar`: `bar background` and `bar position` write `shell.json` themselves (`omarchy-shell-config`), only `bar set` (the clock format) and `bar move` (the clock) need the running shell (we never replace `shell.json` ourselves). If the bar cannot be read when `off` runs (for example an invalid `shell.json`, which also hides the layout), nothing is put back, the record is kept and `off` exits 1; run it again once the bar reads.
11. **Colours.** Text is the theme's foreground; the alert colour (recording, updates) stays Omarchy's default, the theme's red. Over
    the extreme backdrops (pure white for the dark look, pure black for the light) it reads about 2.5:1; it was left alone rather
    than invent a second red.

## Known limits

- A second `on` applies our values again, also over a setting you changed by hand since the first `on` (the record keeps the first
  originals, so `off` still puts those back only where the setting is still ours).
- The extra formats and moves the clock widget `omarchy.clock` only: the first one on the bar, and a bar with two clock widgets keeps the other one where it is.
- The clock goes back only to the recorded section and index, which are positions at the time of the first `on`: widgets you added or moved in that section since may make the index land a little off (the shell clamps an index past the end to the end).
- Far right means the end of the `right` section. A vertical bar (left or right position) is not the extra's case: it sets the position top.
- A widget added to the `right` section by `omarchy plugin enable` lands after the tray, so before the clock only while the tray is in `right` and before the clock (without the tray there, or with the tray after the clock, it may land after it); one put after the clock by an explicit `--index` or `--after` makes the clock "moved" for `off` (it stays, and `off` says so).

## Not done, on purpose

- No fake application menus, no Apple logo, no Apple asset of any kind.
- No notch handling: Omarchy computes its own floor for notched panels.
- No change of Omarchy's popups, notifications, launcher or lock screen: only the bar's section of `shell.toml` is replaced.

## Checks

`scripts/check` (a few seconds, no compositor): the bar's colours, glass floor, alpha and height (`scripts/check-colors.py`), the renderer
against the shipped files (`tests/dress_test.py`), the rule (`tests/glassy_test.lua`), the extra in scratch homes (`tests/menubar.sh`).
`tests/all.sh` also runs `tests/bar.sh` in the private session: the generated `shell.toml`, the bar layer's size, the grey and the text
contrast read from screenshots over black, white and a checkerboard, the clock's place read back from the layout and from screenshots over flat black (in the middle before `on`, at the far right after it, the middle empty of its text, the other widgets side by side and not moved, back in the middle after `off`, both themes), and `off`.
