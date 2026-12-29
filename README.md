# islet

A small macOS shell in Swift: a bar and panels, with layouts you can switch. Works with
OmniWM. Early test: workspaces, clock with calendar, and volume.

- **Services** (`Services/`) hold the state and are told about changes; nothing polls.
- **Widgets** (`Widgets/`) are written once and look the same in every layout.
- **Layouts** (`Layouts/`) only place them: `islands` (floating, on top) and `frame` (a slim
  bar on the left and a thin border around the screen).

```bash
scripts/try.sh     # build if needed, stop SketchyBar, start islet
scripts/back.sh    # quit islet, start SketchyBar
```

```bash
build/Islet.app/Contents/MacOS/islet layout next         # or: islands, frame
build/Islet.app/Contents/MacOS/islet toggle clock        # or: volume
```

Settings are in `~/.config/islet/config.json`: `layout`, `font`, and `manageGaps`, which
lets a layout set OmniWM's outer gaps (the lines marked `theme.sh` in `settings.luau`).

Needs [sketchybar-app-font](https://github.com/kvndrsslr/sketchybar-app-font) for the app
icons. Colours come from `~/.cache/sketchybar/wallpaper_colors.sh`, written by the dotfiles'
`wallsync.sh`.
