# islet

A small, native shell for macOS in Swift: a bar and panels, with layouts you can switch.
Its colours come from a file you or a script can write. Made for the window manager
[OmniWM](https://omniwm.app), which it needs for workspaces and windows.

It is told about changes instead of asking for them, so it uses next to no CPU when nothing
happens, and about 30 MB of memory.

**Layouts**

- `islands`: separate floating islands; a panel hangs from its island
- `capsule`: one floating, round bar, which panels grow out of
- `full`: a flat bar from end to end, which panels grow out of
- `frame`: a slim bar and a thin border around the screen, which panels grow out of

The bar of each can be on any side of the screen, set for each monitor. It stays above the
windows, so it keeps its colour, and steps below an app that fills the whole screen.

**In the bar:** workspaces, pop-up apps, the app in front, Apple Music, mic and volume, battery,
clock with the next event, notifications. Rest the mouse on one and its panel opens right there;
move to the next one and it glides over. It closes when the mouse leaves. Click the widget or
anywhere on the panel to keep it open, marked by a line next to the widget; click the widget
again or elsewhere to close it, or press Esc. There is also a power menu.

**The middle of the bar** is the hub, with two pages: Today and Controls. It opens at Today:
what's left of today's events, a timer, and your open reminders (a click on the circle ticks one
off). Reminders come first, and the day's events fill the rows they leave. Controls has Wi-Fi,
Bluetooth and sound output, your switches, volume and brightness, and the layout and side of the
bar. The hub has one size, and both pages fill it. Whatever varies in length slides out of its side
instead, in its look: the networks, devices and outputs, every reminder past those that fit,
switches past the sixth, and a system monitor with graphs of the last minute (processor,
graphics, memory, power drawn, download and upload), behind the load reading at the top right. The
monitor measures only while it is out. What just happened slides out of the hub for a
few seconds, like a panel, also while another panel is open: a volume or brightness change, a
new notification (a click opens the app), or the timer ringing. Resting the mouse on it keeps it.
On a MacBook with the bar along the top, this is the notch. A bar along the top also stays over
the macOS menu bar, and takes its clicks, when the menu bar is hidden and slides in.

**The app in front:** its panel lists the app's menus, as the macOS menu bar would show them, so
they stay at hand while that is hidden. Rest the mouse on one and its items slide out beside the
panel, with their shortcuts; a submenu slides out beside those. A click on an item runs it in the
app, which stays in front. Items held back for ⌥ are left out. This needs Accessibility, like the
notifications.

**Workspaces:** rest the mouse on one to see pictures of its windows, ordered like their
columns; a click on one goes there, its cross or a middle click closes it, and dragging it onto
another workspace moves it there. The pictures
are taken when you leave a workspace or window, a few milliseconds each, and kept in memory only
(30 MB at most).

Rest the mouse on the middle of the right edge to open the power menu (lock, sleep, restart,
shut down), or of the bottom edge for OmniWM's overview of all workspaces (but not on the bar's
own edge). The power menu opens where the mouse is and closes when it leaves.

**In the control center:** Wi-Fi, Bluetooth and sound output (the icon switches, the row slides
the list out), and your switches. macOS shows Wi-Fi names only to apps that may use Location, so
islet asks for that when you click "Allow Location". Switching off Bluetooth takes a second click
while a mouse or keyboard is connected through it.

**Notifications:** the bell collects the banners macOS shows, for which islet needs Accessibility.
It keeps the last 50, in memory only. A click opens the app. Banners macOS holds back are missing:
during a Focus, and while the screen is shared. DisplayLink counts as sharing, so with such a
monitor allow notifications for that in System Settings > Notifications. If several come within
a second, some may be missing too.

A right click is a shortcut: pause the music, mute the mic or the volume, switch Low Power Mode,
open the event's link or Calendar, clear the notifications, or lock the screen (on the power
button).

## Install

Needs macOS 15 or later, OmniWM with `ipcEnabled = true`, and the Xcode command line tools
with Swift 6.

```bash
brew install --cask font-sketchybar-app-font font-blex-mono-nerd-font
```

```bash
git clone https://github.com/imLquis/islet.git ~/islet
cd ~/islet
scripts/build.sh
open build/Islet.app
```

Set the menu bar to hide automatically (in System Settings), so that islet can take
its place. To keep it from sliding in at the top edge as well, see `keepMenuBarHidden` under
[Settings](#settings). To start islet at login, and for the other commands:

```bash
alias islet=~/islet/build/Islet.app/Contents/MacOS/islet
islet login on
islet layout next         # or: islands, capsule, full, frame
islet position top        # or left, bottom, right; add "all" for all monitors
islet toggle dashboard    # or: controls, power, app, music, volume, battery, clock, notices
islet timer 25            # start the hub's timer, in minutes; "stop" stops it
islet quit
```

### Permissions

macOS asks for these when they are first needed. islet works without them, minus that part.

- **Calendar:** the next event and today's events
- **Music:** cover and buttons
- **Accessibility** (add islet yourself, in System Settings > Privacy & Security): islet then
  handles the volume and brightness keys, so only its own display shows, not macOS's too
- **Screen Recording** ("Allow" in the workspace panel): pictures of the windows. macOS asks
  to confirm it about once a month. Without it the panels show app icons.
- **Full Disk Access** (add it yourself): only for Obsidian vaults in iCloud Drive, see
  [Colours](#colours)

With a code signing certificate (a free Apple Development one will do), macOS remembers them
from build to build. Without one, it asks again after each build.

## Settings

`~/.config/islet/config.json`:

```json
{
  "layout": "islands",
  "position": "left",
  "font": "BlexMono Nerd Font Mono",
  "manageGaps": true,
  "island": true,
  "keepMenuBarHidden": false,
  "switches": [
    { "name": "Grain", "symbol": "circle.dotted", "process": "grain", "command": "~/bin/grain.sh" }
  ]
}
```

- `position` is where the bar is on monitors without a side of their own, in every layout.
  `islet position` and the control center set the side of one monitor, which is kept out of
  this file.
- `manageGaps` lets each layout set OmniWM's outer gaps. For that, mark the four lines in
  `~/.config/omniwm/settings.luau` like this: `top = 48, -- islet`
  For a different side per monitor, also add this line after `gaps`:
  `monitorGapOverrides = {}, -- islet` (islet writes monitor names and ids into it)
- `island: false` keeps what just happened out of the bar, and brings back a small display for
  volume and brightness changes instead.
- `keepMenuBarHidden: true` keeps the menu bar from showing at all: it is made fully
  transparent, and then lets the mouse through. Set it to hide automatically in System Settings
  too, so that it takes no room. Quitting islet brings it back.
- `switches` are your own switches for the control center. Each is on while its `process` runs,
  and its `command` turns it over. `symbol` is an SF Symbols name.

**Pop-up apps** are read from `~/.config/omniwm/init.luau`: each line that starts with
`popup(` and holds `bundleId = "...", slot = N` gives an icon that shows and hides OmniWM's
scratchpad N. Without such lines there are no icons. The file is read again whenever the
windows change, so a new or changed pop-up shows up without restarting islet.

### Low Power Mode without a password

macOS asks for an admin password to switch it. To skip that, allow only these four commands
without one:

```bash
echo "$USER ALL=(root) NOPASSWD: /usr/bin/pmset -b lowpowermode 0, /usr/bin/pmset -b lowpowermode 1, /usr/bin/pmset -c lowpowermode 0, /usr/bin/pmset -c lowpowermode 1" | sudo tee /etc/sudoers.d/islet-lowpower >/dev/null && sudo chmod 440 /etc/sudoers.d/islet-lowpower && sudo visudo -c
```

Undo it with `sudo rm /etc/sudoers.d/islet-lowpower`.

## Colours

islet reads them from `~/.config/islet/colors.json`, and has its own while there is no such file.
Edits apply at once, so a script can write them, for example to match your wallpaper:

```json
{
  "surface": "#181616",
  "raised": "#756c6c",
  "dim": "#a9a2a2",
  "text": "#cecaca",
  "bright": "#e7e4e4",
  "border": "#cecaca26",
  "red": "#dc93ab",
  "yellow": "#c1d274"
}
```

- `surface` is behind everything, `raised` is for what lies on it.
- `dim`, `text` and `bright` are for text and icons, from quiet to loud.
- Two more digits at the end are the opacity, as in `border`.

In every layout but `islands`, islet shows `surface` and `raised` a little darker and greyer.

## Good to know

Brightness works for the built-in screen and Apple displays; macOS has no way to dim others.

## Code

- `Services/` hold the state and are told about changes.
- `Widgets/` are written once and look the same in every layout.
- `Layouts/` only place them.

## Credits

App icons: [sketchybar-app-font](https://github.com/kvndrsslr/sketchybar-app-font) (CC0), whose
table of app names is in `Resources/app-icons.tsv`.

## License

[MIT](LICENSE)
