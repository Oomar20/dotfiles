# Notifications in the island

Everything that wants your attention goes through one place, `Notifs`, and
comes out in the pill in the middle of the bar. What you're doing decides
how loudly.

## Sources

| Source | Examples | Kind |
|---|---|---|
| Apps (D-Bus) | Discord, mail, browser, `notify-send` | message |
| Login codes | "Your code is 482913" | code card (copy) |
| Island itself | timer / Pomodoro done, event soon, screenshot saved | message |
| System | battery low / critical, charger in / out, fully charged, Wi-Fi joined / lost, power profile, Do Not Disturb | toast (short, not kept) or message |
| Windows | an app asks for attention (Hyprland urgent) | message, click focuses it |
| Privacy | microphone, camera or screen share in use | toast when it starts + a dot beside the pill while it lasts |
| Controls | volume, brightness, mic mute | OSD |
| LocalSend | a device wants to send files | request card, stays until answered (also over games and in Do Not Disturb) |
| LocalSend | files, a link or a text arrived | message, important |

Internal sources call `Notifs.post({...})`, so they follow the same rules
as app notifications and land in the same history.

## What you're doing (`Focus`)

Worked out from Hyprland's focused window, re-read on window, workspace and
fullscreen events:

- **game**: the window says it's a game (Wayland content type `game`), or its
  class looks like one (`steam_app_*`, `gamescope`, `*.exe` under Wine/Proton,
  known emulators, or your own `gameClasses`). Windowed or fullscreen.
- **fullscreen**: any other fullscreen window (video, slides, a browser).
  The bar is hidden behind it.
- **normal**: everything else.

Also taken into account: Do Not Disturb (by hand, `focus` timers and
Pomodoro work rounds), the lock screen, and being away (no input for 3 min;
a video keeping the screen on counts as watching, not away). Locked holds
everything; away lets the important ones through.

## Rules

Every incoming item gets one route: **pop** (the pill), **overlay** (a compact
pill above fullscreen windows), **hold** (history only, counted for the
summary), or **quiet** (history only).

| | normal | fullscreen | game | Do Not Disturb | locked / away |
|---|---|---|---|---|---|
| critical, calls, codes, alarms | pop | overlay | overlay | pop | hold / pop |
| normal | pop | overlay (`notifyFullscreen: all`) | hold | hold | hold |
| low urgency | quiet | quiet | quiet | quiet | quiet |
| toasts (charger, Wi-Fi…) | pop | quiet | quiet | pop | quiet |
| OSD (volume…) | pop | overlay | overlay | pop | n/a |

- **From the app you're looking at** (normal or fullscreen): no pop, it's
  already in front of you (history only), unless it's important or the app
  is a browser (those notifications often come from another tab).
- **Windows asking for attention** are skipped when that app just sent a
  notification, and said at most once a minute per window.
- **Summary**: when you leave a game or fullscreen, turn off Do Not Disturb,
  unlock, or come back from being away, and something was held, the pill
  says so: "While you were playing · 4 notifications · Discord, Mail".
  Click opens the history.

## Presentation

- A new notification arrives large: the pill grows into a card (big app
  icon, app name, title and text), an accent ring pulses twice and a shadow
  lifts it off the windows. It stays a card until it ends, then the pill goes
  straight back to what it showed before. Only toasts are one line. The card is only as wide as its text (up to 440 px),
  and shorter without a body line. The clock island steps away while the
  card is large and comes back when it ends. Windows never move: they
  only make room for the bar.

- One at a time, queued; important ones go to the front. Normal items stay
  5 s (cut to 2.5 s when others are waiting), important 7 s, critical 20 s
  (10 s on the overlay), toasts 2.6 s. Hovering pauses.
- A burst from the same app within 12 s merges into one pill, with the
  latest text and "· 3 new".
- An app updating its notification (same id, e.g. a download) updates the
  pill in place, with a progress bar when it sends a value.
- "+2" on the pill when more are waiting.
- Critical ones are tinted red; Island's own items use a glyph and colour.
- Hover shows the dismiss button and up to two of the app's actions.
  Click runs the default action and brings the app's window forward;
  right-click dismisses.
- Hovering the pill only opens the home panel when it shows the clock or
  music, never over a notification you're about to click.

## The overlay (fullscreen and games)

A second, compact pill on the overlay layer, top centre of the fullscreen
monitor. It never takes keyboard focus and only the pill itself takes
clicks, so the game keeps every input, and the surface only exists while
something shows (so a fullscreen game keeps direct scanout the rest of the
time). It slides in and out. It shows: notifications the rules let through,
login codes, volume / brightness, timer done, a device connecting, files
being offered or received over LocalSend, and an
event starting within 2 minutes (posted as an important notification, since
the bar's own "event soon" isn't visible there).

## Owning the notification name

In Island logins mako is kept out: `systemd/mako-island.conf` (linked as
`mako.service.d/island.conf`) makes mako's unit skip starting while a real
Island shell runs, so D-Bus can't start it while the shell restarts. Island
also checks every minute who owns `org.freedesktop.Notifications` and, if
it's something else, stops it and registers again. `islandctl focus` shows
the owner.

## Settings

`notifyFocusedApp` (false: hide pops from the app in front),
`notifyFullscreen` (`all` | `important` | `none`), `notifyGame`
(`important` | `none`), `gameClasses` (extra window classes that count as
games), `systemToasts` (charger, Wi-Fi, power profile on/off),
`notifyLowFrom` (apps whose low-priority notifications count as normal;
default `["claude"]`, since the Claude app sends "done" and "needs your
input" as low). The shell log records each notification's app and route,
never its text.

## Testing

`islandctl notify <message|burst|queue|critical|call|code|progress|toast|low|island>`
posts samples (`code` copies nothing until you click Copy). `islandctl focus`
prints what the rules see; `islandctl focus game` or `fullscreen` pretends,
`islandctl focus off` stops.
