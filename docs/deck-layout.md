# Deck

Select **Settings → Shell → Bar → Style → Deck**. Position chooses the top or bottom edge.

Deck groups workspaces on the left and status controls on the right. Each window gets a separate pill sized to its title. Long titles truncate and the window list scrolls to keep the focused window in view. At the default 14px font, the bar is 32px high and reserves at most 40px including gaps.

![Deck bar](../assets/demos/deck-bar.png)

## One drawer

Click the faders beside the clock to open Controls or close the drawer. Click any status item to open its page in the same drawer. The rail stays in place as you switch pages. Settings sits at the bottom. Turn on **Icons only in Deck sidebar** in the Bar settings to hide the names. Narrow outputs switch to icons automatically. Controls keeps the faders in a narrow group beside the output list. Only the available width determines when they stack above it.

The drawer keeps the same size across pages. On narrow screens, Resources stacks the meters above the device cards.

| Page | Cards |
| --- | --- |
| Controls | Levels (Output, Mic, and Display faders) · Quick toggles (Wi-Fi, Bluetooth, Do not disturb, Night light) · Now playing, when a player exists · Output devices with a per-app volume shortcut · Tray apps and their menus |
| Network | Wi-Fi/Bluetooth toolbar with radio, scan, and settings · Current connection · Available networks or devices |
| Today | Date · Weather · Month |
| Inbox | Header with Do not disturb and Clear all · one card per notification |
| Wallpapers | Search · thumbnail grid |
| Resources | Load meters · CPU and memory · Per-GPU readings · Network rates |
| Usage | Enabled agent usage meters |
| Power | Charge and power profiles when available · Lock, Sleep, Hibernate, Log out, Restart and Shut down |

The drawer never scrolls as a whole. Network rates stay visible below the scrolling hardware cards. Toolbars, current connections, and headers stay fixed. Only lists such as available networks, output devices, notifications, tray menus, and wallpapers scroll inside their own cards.

Quick toggles fill with the primary color when on. Right-click Wi-Fi or Bluetooth to open its Network tab. Today places the date and a weather scene beside the month, stacking them above the calendar on narrow displays. The scene follows local daylight and current conditions. A divided five-day forecast sits below the current month when space and data are available. Days from adjacent months are muted, and the current week has a band.

Hover over an icon for its action. Wi-Fi and Bluetooth keep their icons centered. Hover for the connected device or network name. The battery indicator opens Power and replaces the power button when visible.

![Today](../assets/demos/deck-today.png)

Vertical meters fill from the bottom with a moving surface at the measured level. Muted and unavailable channels stay still. Hardware cards use local [vendor SVGs](../assets/hardware/README.md). Memory and primary GPU usage appear once, in the meter bank. The detail cards show device temperatures, additional GPU loads and VRAM.

![Resources](../assets/demos/deck-resources.png)

## Power

A single wave catches the light along its crest while charging with motion enabled. Log out, Restart, and Shut down need a second click within three seconds. Cancel, Escape, closing, or switching pages clears the confirmation.

![Power](../assets/demos/deck-power.png)

## Launcher

Deck replaces the centered run menu with its own launcher. It unrolls under the bar's launcher button, or above it on bottom bars. Search stays pinned in its own card. With an empty search, up to four frequently used apps appear above the alphabetical app list. While you type, the list shows results. Tab/Shift+Tab, Up/Down, Page Up/Page Down, and Enter work from the search field, and Escape closes.

## Motion

Deck has its own motion tokens in `modules/bar/deck/DeckMotion.qml`, separate from the island springs in `Motion`:

- **Rail.** The bar, drawer and launcher unroll from the bar edge on a fast-decelerating curve (`OutExpo`) and retract quickly with `InQuad`. Content trails the surface edge slightly.
- **Pages.** Switching pages slides the new page along the rail's direction: up when moving to a tab above, down when moving below.
- **Cards.** Cards land in sequence with a short lift and a small detent.
- **Detents.** The rail indicator slides into place with a small overshoot. Launcher selection fades between rows.

All durations scale with the theme's animation duration. Setting it to 0 disables Deck motion.

## Interaction

Clicking a trigger for the page already shown closes the drawer. Another trigger switches pages in place. Ctrl+Tab and Ctrl+Shift+Tab (or Ctrl+Page Down/Up) walk the rail. Plain arrow keys stay with the focused control. Escape or an outside click closes. A window taking focus, a workspace change, entering fullscreen or overview, hiding the bar, and changing styles release popup ownership. Niri reports no focused window while the drawer holds the keyboard, so that alone does not close it.

Workspace buttons switch workspaces, and scrolling them selects an adjacent workspace. Window tabs focus on click and close on middle-click. Right-click opens the compositor's native overview where supported. The volume button supports wheel adjustment and right-click mute.

## IPC routes

Use `qs ipc call nonchalant run <command>`:

| Commands | Result |
| --- | --- |
| `controls`, `sound`, `audio`, `mic`, `microphone`, `media`, `music`, `player`, `dashboard` | Controls page |
| `connections`, `network`, `wifi`, `bluetooth` | Network page and requested tab |
| `today`, `calendar`, `datetime`, `weather` | Today page |
| `alerts`, `notifications` | Inbox page |
| `tray` | Controls page |
| `wallpapers`, `wallpaper` | Wallpapers page |
| `stats`, `resources`, `system-monitor` | Resources page |
| `battery`, `powerprofile` | Power page |
| `power`, `powermenu` | Power page |
| `launcher` | Deck launcher |
| `windows` | Native overview, with an explicit unsupported result on compositors without one |

## Implementation and coverage

`DeckBar` normalizes routes. `DeckDrawer` owns the popup, fixed geometry and rail for each output. `DeckCard` is the shared card container and runs the card entrance. `RunMenuHost` loads `DeckLauncher` instead of the generic run menu when the bar style is Deck, so the panel's focus, mask, and backdrop handling stay the same.

Run the focused fixture with:

```sh
python3 -m unittest tests.e2e.test_deck_runtime
```

It checks the populated bar at several widths and both edges, drawer geometry for every route, rail switching with stable drawer geometry, the rail indicator, narrow outputs with stacked and side-by-side Controls, compositor focus release, Ctrl+Tab navigation, network list scrolling with a pinned toolbar and current connection, password handling, calendar rollover and the final week, faders and notification actions, power confirmation, launcher placement, Frequent ordering after usage changes, focus, and app-only search, overview dispatch without a bar controller, and sampling lifetime. Set `DECK_TEST_PYTHON` to a Python environment with `dbus-next` to include real private-bus tray menu dispatch.

Run the complete shell on a disposable compositor with:

```sh
python3 tests/runtime/run_compositor.py --compositor niri --shell --style deck
```

This captures every drawer page and the launcher with live clients. All displays, runtime/config/cache paths, and D-Bus sessions are private. Hardware audio/brightness, real Wi-Fi authentication and Bluetooth pairing, mixed-scale monitor hotplug, and actual power/logout actions still need separate acceptance testing. The power tests never execute a shutdown, reboot, logout, suspend, or lock.

The bundled Phosphor font's provenance and license are in `assets/fonts/README.md`.
