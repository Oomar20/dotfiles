# Obsidian Home: soft tiles in three panels

Idea: Home looks like it belongs to the Island desktop. Three quiet dark panels, and a small colour ring says who has to act. Picked 28-12-2026 after the paper strips (kept in `cards/`) looked too bright and muddy behind an 85% see-through window.

Colours (dark / light)
- Page `#1b1d21` / `#f1f2f5`, panel `#26292f` to `#212329` / white, tile 5% white / 4.5% ink
- Text `#eceef2` / `#1d2129`, second line `#a9afba` / `#545b69`
- Time calendar, dark / light, one per group in this order: Projects `#00a888` / `#00937c`, Master's `#9887ef` / `#7257e6`, Setup and notes `#e76624` / `#e0601f`, Browsing and social `#338ced` / `#257de0`, Games, video, music `#e24d8b` / `#d6407f`, Not sorted grey. Checked for colour blindness in this order
- Ring yellow `#f2b84b` / `#b97a00` needs you, green `#6cc08b` / `#2c8a55` moving, grey `#8b93a1` / `#7d8592` waiting or undecided. Never used for anything else

Type
- Adwaita Sans everywhere (falls back to Inter). 34 date, 18 panel names, 16 tile names, 14 the rest. Nothing under 14px

Layout
- Date, links and colour key, then three equal panels: Today, Applications, Projects. One column on a phone, Today first
- A tile is a ring, a name, a date on the right, and at most two lines of text. Panels 22px corners, tiles 13px
- Then Time (a calendar of about 25px squares filling the full row with as many weeks as fit, never stretched cells; paused projects folded below) and Journal, each a full-width row. A square's colour is the group most of the day went to, stronger for a longer day (under 1, 1 to 3, 3 to 5, 5 hours and up); pointing at it shows the split. The small square beside a journal day is that day's square
- Time breakdown (`Reference/Time breakdown.md`, linked from the Time panel) shows the timetable in `Reference/Timetable.md`: 14 days, a row per day, a square per half hour, same colours. Under 900px it turns: a column per day, time going down. No bar charts here: the first ones were turned down
- A click on a calendar square or a day's name in the timetable opens that day's page (`Reference/Time days/Time <date>.md`): the same chart for one day, a row per category, with links to the days beside it and its journal. The charts are in `Time data <month>.md`; the pages only embed them, so a click can't open raw text

Data
- Today: `Today.md`, built by the journal job from `Reference/Open items.md` and Deadlines each morning, and again when Open items changes
- Time calendar: `Reference/Time.md`, redrawn every 15 minutes by `~/.local/share/time-tracker/timelog.py` (rules in `rules.toml` there). Totals only, no window titles, because the vault syncs to the phone. Every day is kept in `days.json` there; days before 29-12-2026 are Claude time only, sorted from old chats once, and `half-hours.json` has the same days by half hour, so don't lose those files. Groups and their order are in `rules.toml`
- Applications and Projects: `Strips` views in their `.base` files, live

Never
- Pale tiles in dark mode, typewriter type, drop shadows, or a fourth ring colour. Check new work at 85% opacity over the wallpaper
- Never set position, top or height on Obsidian's list items, or overflow hidden around a list: tiles vanish on scroll
- The panels live in `Reference/Home panels.md`; Home only embeds it. Edit that note, not Home, or a click turns Home into raw text
- Tiles have fixed heights (86, journal 62, phone journal 110). Change them if text sizes change
- `Today.md` never says "today": it may be read a day later
