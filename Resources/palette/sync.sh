#!/bin/bash
# Makes colours from the wallpaper. islet runs it at start, when the wallpaper changes and
# when macOS switches between light and dark. Writes to ~/.cache/islet:
#   wallpaper_colors.sh       islet's own colours
#   rex-wallpaper             Ghostty-format scheme, imported into Rex (needs its Remote Control)
#   obsidian-wallpaper.css    AnuPpuccin colours, copied into each Obsidian vault
#   zen-wallpaper.css         Zen colours, copied into each Zen profile that uses them
# and sets the colour of the window border, if JankyBorders is installed.
#
#   sync.sh <desktop picture> <top|bottom|left|right> [force]
# Does nothing but the border if neither the wallpaper nor light/dark changed.

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
HERE="$(cd "$(dirname "$0")" && pwd)"
PICTURE=$1 EDGE=${2:-top}
CACHE="$HOME/.cache/islet"
WM_HOME="${WALLPAPER_MACHINE_HOME:-$HOME/Library/Application Support/WallpaperMachine}"
STATUS="$WM_HOME/status.json"
STAMP="$CACHE/wallpaper.stamp"
mkdir -p "$CACHE"
exec 2>"$CACHE/sync.log"     # what went wrong the last time

# Identity of the wallpaper: WallpaperMachine's id while that runs, else the desktop picture
current_key() {
  if [ -s "$STATUS" ] && pgrep -xq WallpaperMachine; then
    jq -r '[.displays[] | select(.wallpaperID != null)][0].wallpaperID // empty' "$STATUS" 2>/dev/null \
      | sed 's/^/wm:/'
  elif [ -n "$PICTURE" ]; then
    echo "pic:$PICTURE"
  fi
}

# library_root: where WallpaperMachine keeps installed wallpapers (it can be moved)
library_root() {
  local moved
  moved="$(jq -r '.path // .storagePath // .url // empty' "$WM_HOME/StorageLocation.json" 2>/dev/null)"
  moved="${moved#file://}"
  if [ -n "$moved" ] && [ -d "$moved" ]; then echo "$moved"; else echo "$WM_HOME"; fi
}

# source_file <key>: an image or video file that shows the wallpaper
source_file() {
  local key=$1 dir f
  case "$key" in
    pic:*) echo "${key#pic:}"; return ;;
    wm:*)  dir="$(find "$(library_root)/Library" -maxdepth 2 -type d -name "${key#wm:}" 2>/dev/null | head -1)" ;;
  esac
  [ -d "$dir" ] || return 1
  f="$(jq -r '.preview // empty' "$dir/project.json" 2>/dev/null)"         # Wallpaper Engine still
  [ -n "$f" ] && [ -f "$dir/$f" ] && { echo "$dir/$f"; return; }
  f="$(ls "$dir"/preview.* 2>/dev/null | head -1)"
  [ -n "$f" ] && { echo "$f"; return; }
  f="$(jq -r '.file // empty' "$dir/project.json" 2>/dev/null)"            # the video / picture itself
  [ -n "$f" ] && [ -f "$dir/$f" ] && { echo "$dir/$f"; return; }
  find "$dir" -maxdepth 2 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \
       -o -iname '*.gif' -o -iname '*.webp' -o -iname '*.mp4' -o -iname '*.mov' -o -iname '*.webm' \) | head -1
}

# appearance: macOS light or dark mode (AppleInterfaceStyle is only set in dark mode)
appearance() {
  [ "$(defaults read -g AppleInterfaceStyle 2>/dev/null)" = Dark ] && echo dark || echo light
}

# obsidian_sync: copy the generated snippet into every Obsidian vault as
# .obsidian/snippets/wallpaper-colors.css. Obsidian reloads an enabled snippet when the
# file changes; turning it on (Settings > Appearance > CSS snippets) is up to you.
obsidian_sync() {
  local css="$CACHE/obsidian-wallpaper.css" list vault
  list="$HOME/Library/Application Support/obsidian/obsidian.json"
  [ -s "$css" ] && [ -s "$list" ] || return 0
  jq -r '.vaults[].path' "$list" 2>/dev/null | while IFS= read -r vault; do
    ls "$vault/.obsidian" >/dev/null || continue     # says why, if macOS does not allow it
    mkdir -p "$vault/.obsidian/snippets"
    cmp -s "$css" "$vault/.obsidian/snippets/wallpaper-colors.css" \
      || cp "$css" "$vault/.obsidian/snippets/wallpaper-colors.css"
  done
}

# rex_sync: import the new scheme into every open Rex app and switch to it. Rex only
# takes actions from outside with Remote Control on (Rex Settings > General); without
# it this does nothing. The theme is named after the file, "rex-wallpaper".
rex_sync() {
  local scheme="$CACHE/rex-wallpaper" rex app
  [ -s "$scheme" ] || return 0
  rex="$(command -v rex)"
  [ -x "$rex" ] || rex="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
  [ -x "$rex" ] || return 0
  "$rex" --autostart=false --timeout 5s client ls --json 2>/dev/null \
    | jq -r '.clients[] | select(.info.kind == "app") | .client_id' \
    | while IFS= read -r app; do
        "$rex" --autostart=false --timeout 5s -C "$app" do client.theme.import path="$scheme" >/dev/null 2>&1 \
          && "$rex" --autostart=false --timeout 5s -C "$app" do client.theme.change name=rex-wallpaper >/dev/null 2>&1
      done
}

# zen_sync: copy the --canvas-* colours into every Zen profile whose userChrome.css
# uses them, as chrome/zen-wallpaper.css. The local Sine mod "wallpaper-sync"
# (chrome/sine-mods/wallpaper-sync) notices the change and reloads it in open windows.
zen_sync() {
  local css="$CACHE/zen-wallpaper.css" chrome
  [ -s "$css" ] || return 0
  for chrome in "$HOME/Library/Application Support/zen/Profiles/"*/chrome; do
    grep -qs -- '--canvas-' "$chrome/userChrome.css" || continue
    cmp -s "$css" "$chrome/zen-wallpaper.css" || cp "$css" "$chrome/zen-wallpaper.css"
  done
}

sync_now() {
  local key=$1 src tmp img
  echo "$key" > "$STAMP"     # stamp first, so a wallpaper that can't be read isn't tried again and again
  src="$(source_file "${key%|*|*}")"
  [ -n "$src" ] && [ -f "$src" ] || { echo "palette: no image for ${key%|*|*}" >&2; return 1; }
  tmp="$(mktemp -d)"
  img="$src"
  case "$(echo "${src##*.}" | tr A-Z a-z)" in
    jpg|jpeg|png|gif|webp|heic|tif|tiff|bmp) ;;
    *)  # video or web wallpaper: let Quick Look render a still frame
        qlmanage -t -s 512 -o "$tmp" "$src" >/dev/null 2>&1
        img="$(ls "$tmp"/*.png 2>/dev/null | head -1)" ;;
  esac
  [ -f "$img" ] && sips -s format bmp -z 48 48 "$img" --out "$tmp/w.bmp" >/dev/null 2>&1 \
    && /usr/bin/env python3 -I "$HERE/wallpalette.py" "$tmp/w.bmp" "$CACHE" "$EDGE" "$(appearance)"
  local ok=$?
  rm -rf "$tmp"
  [ $ok -eq 0 ] || return 1
  obsidian_sync
  zen_sync
  rex_sync &       # in the background, so a slow or closed Rex never holds this up
  return 0
}

border() {
  command -v borders >/dev/null && [ -r "$CACHE/wallpaper_colors.sh" ] || return 0
  local ACCENT_COLOR=0xffbfbfbf
  source "$CACHE/wallpaper_colors.sh"
  local look=(style=round width=4.0 hidpi=on active_color="0xff${ACCENT_COLOR: -6}" inactive_color=0x00000000)
  if pgrep -xq borders; then borders "${look[@]}"; else nohup borders "${look[@]}" >/dev/null 2>&1 & fi
}

KEY="$(current_key)"
if [ -n "$KEY" ]; then
  KEY="$KEY|$EDGE|$(appearance)"
  if [ "$3" = force ] || [ "$KEY" != "$(cat "$STAMP" 2>/dev/null)" ]; then sync_now "$KEY"; fi
fi
border
