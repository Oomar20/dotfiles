# Obsidian Home: soft tiles in three panels

Idea: Home looks like it belongs to the Island desktop. Three quiet dark panels, and a small colour ring says who has to act. Picked 28-12-2026 after the paper strips (kept in `cards/`) looked too bright and muddy behind an 85% see-through window.

Colours (dark / light)
- Page `#1b1d21` / `#f1f2f5`, panel `#26292f` to `#212329` / white, tile 5% white / 4.5% ink
- Text `#eceef2` / `#1d2129`, second line `#a9afba` / `#545b69`
- Heatmap teal `#3fc9b4`, the vault accent
- Ring yellow `#f2b84b` / `#b97a00` needs you, green `#6cc08b` / `#2c8a55` moving, grey `#8b93a1` / `#7d8592` waiting or undecided. Never used for anything else

Type
- Adwaita Sans everywhere (falls back to Inter). 34 date, 18 panel names, 16 tile names, 14 the rest. Nothing under 14px

Layout
- Date, links and colour key, then three equal panels: Today, Applications, Projects. One column on a phone, Today first
- A tile is a ring, a name, a date on the right, and at most two lines of text. Panels 22px corners, tiles 13px
- Then Hours (heatmap of about 25px squares filling the full row with as many weeks as fit, never stretched cells; time per category under it, the newest day beside the last 7 days; paused projects folded below) and Journal, each a full-width row. The small square beside a day's hours is that day's heatmap shade

Data
- Today: `Today.md`, built by the journal job from `Reference/Open items.md` and Deadlines each morning, and again when Open items changes
- Time on this laptop: `Reference/Time.md`, redrawn every 15 minutes by `~/.local/share/time-tracker/timelog.py` (rules in `rules.toml` there). Totals only, no window titles, because the vault syncs to the phone. One teal for every category, grey for Unsorted; names carry the meaning
- Applications and Projects: `Strips` views in their `.base` files, live

Never
- Pale tiles in dark mode, typewriter type, drop shadows, or a fourth ring colour. Check new work at 85% opacity over the wallpaper
- Never set position, top or height on Obsidian's list items, or overflow hidden around a list: tiles vanish on scroll
- The panels live in `Reference/Home panels.md`; Home only embeds it. Edit that note, not Home, or a click turns Home into raw text
- Tiles have fixed heights (86, journal 62, phone journal 110). Change them if text sizes change
- `Today.md` never says "today": it may be read a day later
