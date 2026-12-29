# islet

A small macOS shell in Swift: a bar and panels, with layouts you can switch. Works with
OmniWM. Early test, with workspaces, pop-up apps, the app in front and its windows, music,
mic, volume, battery, agenda, and a clock with a calendar.

- **Services** (`Services/`) hold the state and are told about changes; nothing polls.
- **Widgets** (`Widgets/`) are written once and look the same in every layout.
- **Layouts** (`Layouts/`) only place them:
  - `islands`: separate floating islands along the top
  - `capsule`: one floating, round bar along the top
  - `full`: a flat bar from edge to edge, which panels grow out of
  - `frame`: a slim bar on the left and a thin border around the screen

```bash
scripts/try.sh     # build if needed, stop SketchyBar, start islet
scripts/back.sh    # quit islet, start SketchyBar
```

```bash
build/Islet.app/Contents/MacOS/islet layout next         # or: islands, capsule, full, frame
build/Islet.app/Contents/MacOS/islet toggle clock        # or: app, music, mic, volume, battery, agenda
```

Settings are in `~/.config/islet/config.json`: `layout`, `font`, and `manageGaps`, which
lets a layout set OmniWM's outer gaps (the lines marked `theme.sh` in `settings.luau`).

Click a widget for its panel. A right click is a shortcut: pause the music, mute the mic or
the volume, switch Low Power Mode, open the event's link or Calendar.

macOS asks once for access to Calendar (agenda) and Music (cover and buttons).

Colours come from the wallpaper: `Resources/palette/sync.sh` makes them when the wallpaper or
light/dark mode changes, and passes them on to Rex, Obsidian, Zen and the window border
(JankyBorders), where those are set up.
`islet colors` makes them anew; `~/.cache/islet/sync.log` says what went wrong. For Obsidian
vaults in iCloud Drive, islet needs Full Disk Access (System Settings > Privacy & Security).

Needs [sketchybar-app-font](https://github.com/kvndrsslr/sketchybar-app-font) for the app
icons, `jq`, and `python3` from the Xcode command line tools.
