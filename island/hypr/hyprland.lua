-- Island profile: Hyprland config.
-- Snapshot of ~/.config/hypr/hyprland.lua (2026-12-11), adapted for Island.
-- The main profile's config is never read or changed from here.
-- Launched by ~/.local/bin/island-session (login) or island-nested (dev window).

-- ISLAND_NESTED=1 when running in a window inside another Hyprland session.
local nested = os.getenv("ISLAND_NESTED") == "1"

----------------
-- MONITOR
----------------

-- The nested dev window is a monitor too; keep it at scale 1 so the bar
-- looks the way it will on the laptop screen.
if nested then
    hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
end

hl.monitor({
    output = "eDP-1",
    mode = "1920x1080@144",
    position = "0x0",
    scale = 1,
})

-- TV or projector on the HDMI port: show the same picture as the laptop.
-- `tv extend` / `tv mirror` (~/.local/bin/tv) change it until the next reload.
if not nested then
    hl.monitor({
        output = "HDMI-A-1",
        mode = "1920x1080@60",
        position = "auto",
        scale = 1,
        mirror = "eDP-1",
    })
end

----------------
-- PROGRAMS
----------------

-- hypr-launch tags apps with the workspace they were opened from, so
-- hypr-launch-ws-daemon can put them back there if you switch workspaces
-- while they start (needed for Electron apps like Discord).
local launch = "~/.local/bin/hypr-launch "
local terminal = launch .. "kitty"
local fileManager = launch .. "~/.local/bin/rustyfiles"

----------------
-- AUTOSTART
----------------

-- Everything is started by island-autostart, which skips session-wide
-- services (D-Bus env, systemd targets, keyring...) when nested so the
-- outer session is left alone. No waybar, hyprpaper or mako here.
hl.on("hyprland.start", function()
    hl.exec_cmd("~/.local/bin/island-autostart")
end)

----------------
-- ENVIRONMENT
----------------

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("GBM_BACKEND", "nvidia-drm")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
hl.env("__GL_VRR_ALLOWED", "0")

----------------
-- LAYER RULES
----------------

hl.layer_rule({
    name = "island-blur",
    match = { namespace = "^island-(bar|panel).*" },
    blur = true,
    ignore_alpha = 0.3,
})

-- Island animates its own panels; Hyprland's layer fade on top made them
-- open and close with two animations fighting.
-- the screenshot freeze must appear at once, not fade in
hl.layer_rule({
    name = "screenshot-freeze",
    match = { namespace = "^(hyprpicker|selection)$" },
    no_anim = true,
})

hl.layer_rule({
    name = "island-no-anim",
    match = { namespace = "^island-.*" },
    no_anim = true,
})

----------------
-- LOOK AND FEEL
----------------

hl.config({
    general = {
        gaps_in = 5,
        gaps_out = 20,
        border_size = 2,
        col = {
            active_border = {
                colors = { "rgba(33ccffee)", "rgba(00ff99ee)" },
                angle = 45,
            },
            inactive_border = "rgba(595959aa)",
        },
        resize_on_border = false,
        allow_tearing = false,
        layout = "dwindle",
        no_focus_fallback = true,
    },

    decoration = {
        rounding = 10,
        rounding_power = 2,
        active_opacity = 0.85,
        inactive_opacity = 0.8,
        shadow = {
            enabled = true,
            range = 4,
            render_power = 3,
            color = "rgba(1a1a1aee)",
        },
        blur = {
            enabled = true,
            size = 8,
            passes = 2,
            popups = true,
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        preserve_split = true,
    },

    master = {
        new_status = "master",
    },

    render = {
        direct_scanout = 0,
        send_content_type = false,
    },

    opengl = {
        nvidia_anti_flicker = true,
    },

    cursor = {
        no_hardware_cursors = false,
        -- Clicking an app in the bar or a notification leaves the mouse where it is.
        no_warps = true,
    },

    misc = {
        -- Off: everything opened from the Island shell would get the shell's
        -- own workspace (1). hypr-launch-ws-daemon places windows instead.
        initial_workspace_tracking = 0,
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
    },
})

----------------
-- ANIMATIONS
----------------

hl.curve("easeOutQuint", {
    type = "bezier",
    points = { { 0.23, 1 }, { 0.32, 1 } },
})
hl.curve("easeInOutCubic", {
    type = "bezier",
    points = { { 0.65, 0.05 }, { 0.36, 1 } },
})
hl.curve("linear", {
    type = "bezier",
    points = { { 0, 0 }, { 1, 1 } },
})
hl.curve("almostLinear", {
    type = "bezier",
    points = { { 0.5, 0.5 }, { 0.75, 1 } },
})
hl.curve("quick", {
    type = "bezier",
    points = { { 0.15, 0 }, { 0.1, 1 } },
})
hl.curve("easeOut", {
    type = "bezier",
    points = { { 0.25, 1 }, { 0.5, 1 } },
})
hl.curve("easeInOut", {
    type = "bezier",
    points = { { 0.42, 0 }, { 0.58, 1 } },
})

hl.animation({ leaf = "global", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 4.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.1, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "linear", style = "popin 87%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers", enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 4, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.5, bezier = "linear", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesIn", enabled = true, speed = 1.21, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "zoomFactor", enabled = true, speed = 7, bezier = "quick" })

-- These later definitions intentionally preserve the overrides at the end of
-- the old animations block.
hl.animation({ leaf = "windows", enabled = true, speed = 5, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 4, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 4, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 7, bezier = "default", style = "slide" })

----------------
-- INPUT
----------------

hl.config({
    input = {
        kb_layout = "us",
        kb_variant = "",
        kb_model = "",
        kb_options = "",
        kb_rules = "",
        follow_mouse = 1,
        sensitivity = 0,
        touchpad = {
            natural_scroll = false,
        },
    },
})

hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace",
})

hl.device({
    name = "epic-mouse-v1",
    sensitivity = -0.5,
})

----------------
-- KEYBINDINGS
----------------

-- In the nested dev window the outer session owns SUPER, so use ALT there.
local mainMod = nested and "ALT" or "SUPER"

hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + C", hl.dsp.window.close())
hl.bind(mainMod .. " + M", hl.dsp.exit())
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
-- Island search (replaces wofi). A tap of Super on its own opens it too;
-- not in the nested window, where a lone ALT tap would be annoying.
hl.bind(mainMod .. " + R", hl.dsp.global("island:search"))
hl.bind(mainMod .. " + L", hl.dsp.global("island:lock"))
if not nested then
    hl.bind("SUPER + SUPER_L", hl.dsp.global("island:search"), { release = true })
end
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())

-- Island window switcher. Letting go of Alt focuses the selected window.
hl.bind("ALT + Tab", hl.dsp.global("island:switch"))
hl.bind("ALT + SHIFT + Tab", hl.dsp.global("island:switch-back"))
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"))
hl.bind("SUPER + F", hl.dsp.window.fullscreen())

-- The mouse goes along to the new window, or the next nudge of it would
-- hand focus back to the window it was over (follow_mouse).
for _, d in ipairs({ "left", "right", "up", "down" }) do
    hl.bind(mainMod .. " + " .. d, function()
        local before = hl.get_active_window()
        hl.dispatch(hl.dsp.focus({ direction = d }))
        local w = hl.get_active_window()
        if w and not (before and before.address == w.address) then
            hl.dispatch(hl.dsp.cursor.move({ x = w.at.x + w.size.x / 2, y = w.at.y + w.size.y / 2 }))
        end
    end)
end

-- area screenshot; the screen freezes first, so hover menus stay in it
hl.bind("Print", hl.dsp.exec_cmd("~/.local/bin/island-screenshot"))
hl.bind("SUPER + D", hl.dsp.exec_cmd("hyprctl dispatch togglespecialworkspacex"))

for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true, repeating = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true, repeating = true })
-- Mute only the focused window/game (toggle)
hl.bind(mainMod .. " + XF86AudioMute", hl.dsp.exec_cmd("~/.local/bin/mute-focused"), { locked = true })
hl.bind(mainMod .. " + SHIFT + A", hl.dsp.exec_cmd("~/.local/bin/mute-focused"))
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("~/.local/bin/islandctl brightness up"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("~/.local/bin/islandctl brightness down"), { locked = true, repeating = true })

hl.bind("XF86AudioNext", hl.dsp.exec_cmd("~/.local/bin/islandctl media next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("~/.local/bin/islandctl media toggle"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("~/.local/bin/islandctl media toggle"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("~/.local/bin/islandctl media previous"), { locked = true })

hl.bind("CTRL + mouse:275", hl.dsp.exec_cmd("~/.local/bin/autoclicker-toggle"))


-- Discord global shortcuts
hl.bind("CTRL + SHIFT + M", hl.dsp.pass({ window = "class:discord" }))
hl.bind("CTRL + SHIFT + D", hl.dsp.pass({ window = "class:discord" }))

-- OBS keybinds

hl.bind("SUPER + PAGE_UP", hl.dsp.pass({
    window = "class:^(com\\.obsproject\\.Studio)$"
}))

hl.bind("SUPER + PAGE_DOWN", hl.dsp.pass({
    window = "class:^(com\\.obsproject\\.Studio)$"
}))

----------------
-- TWO WINDOWS ON ONE DESKTOP
----------------

-- Side by side: thinner gaps once a desktop has two or more tiled windows,
-- so each half gets more of the screen. A lone window keeps the normal gaps.
hl.workspace_rule({ workspace = "w[t2-9]", gaps_in = 3, gaps_out = 8 })

-- Super+Ctrl+arrows move the split.
for key, d in pairs({ left = { -60, 0 }, right = { 60, 0 }, up = { 0, -60 }, down = { 0, 60 } }) do
    hl.bind(mainMod .. " + CTRL + " .. key, hl.dsp.window.resize({ x = d[1], y = d[2], relative = true }), { repeating = true })
end

-- The window you used last on a desktop, leaving out file pickers.
local picker_class = "xdg-desktop-portal-gtk"
local function last_used(ws)
    local last
    for _, w in ipairs(ws and hl.get_workspace_windows(ws) or {}) do
        if w.class ~= picker_class and w.focus_history_id >= 0
            and (not last or w.focus_history_id < last.focus_history_id) then
            last = w
        end
    end
    return last
end

-- A file picker belongs to the stacked window that opened it: it waits on a
-- hidden workspace while another window of the stack is showing. The owner is
-- kept in a tag, so it survives a config reload.
local waiting = "special:picker-waiting"   -- shell/switcher/Switcher.qml skips it too

local function picker_owner(w)
    local tags = type(w.tags) == "table" and w.tags or { w.tags }
    for _, t in ipairs(tags) do
        local address = tostring(t):match("^owner:(0x%x+)")
        if address then return address end
    end
end

local function sync_pickers()
    local active = hl.get_active_window()
    for _, w in ipairs(hl.get_windows()) do
        local address = w.class == picker_class and picker_owner(w)
        if address then
            local owner = hl.get_window("address:" .. address)
            local parked = w.workspace ~= nil and w.workspace.name == waiting
            local covered = owner and owner.group and owner.group.current
                and owner.group.current.address ~= owner.address
            local sel = "address:" .. w.address
            if covered and not parked then
                hl.dispatch(hl.dsp.window.move({ window = sel, workspace = waiting, follow = false }))
            elseif parked and not covered then
                local ws = owner and owner.workspace or hl.get_active_workspace()
                hl.dispatch(hl.dsp.window.move({ window = sel, workspace = ws, follow = false }))
                if not owner or (active and active.address == owner.address) then
                    hl.dispatch(hl.dsp.focus({ window = sel }))
                end
            end
        end
    end
end

-- after Hyprland has finished the focus change that triggered it
local function sync_pickers_soon()
    hl.timer(sync_pickers, { timeout = 1, type = "oneshot" })
end

hl.on("window.open", function(w)
    if not w or w.class ~= picker_class then return end
    local owner = last_used(w.workspace)
    if owner and owner.group then
        hl.dispatch(hl.dsp.window.tag({ window = "address:" .. w.address, tag = "+owner:" .. owner.address }))
    end
end)
hl.on("window.active", sync_pickers_soon)
hl.on("window.close", sync_pickers_soon)
hl.on("config.reloaded", sync_pickers_soon)

-- Super+T stacks the desktop's tiled windows: each gets the full width, and
-- the bar shows them beside the workspace dots. Super+T again puts them back side by side.
hl.bind(mainMod .. " + T", function()
    local win = hl.get_active_window()
    if not win or win.floating then return end
    if win.group then
        hl.dispatch(hl.dsp.group.toggle())
        sync_pickers_soon()
        return
    end
    local others = {}
    for _, w in ipairs(hl.get_workspace_windows(win.workspace)) do
        if w.address ~= win.address and not w.floating and not w.group then
            table.insert(others, w)
        end
    end
    if #others == 0 then return end
    hl.dispatch(hl.dsp.group.toggle())
    local group = hl.get_active_window().group
    for _, w in ipairs(others) do group:add(w) end
    hl.dispatch(hl.dsp.focus({ window = "address:" .. win.address }))
end)

-- Super+Tab flips between stacked windows. With a floating window in front
-- (a file picker, say) it flips the stack under it.
hl.bind("SUPER + Tab", function()
    local win = hl.get_active_window()
    if not win then return end
    if not win.group then
        local front
        for _, w in ipairs(hl.get_workspace_windows(win.workspace)) do
            if w.group and w.group.current and w.group.current.address == w.address
                and (not front or w.focus_history_id < front.focus_history_id) then
                front = w
            end
        end
        if not front then return end
        hl.dispatch(hl.dsp.focus({ window = "address:" .. front.address }))
    end
    hl.dispatch(hl.dsp.group.next())
end)

hl.config({
    group = {
        col = {
            border_active = { colors = { "rgba(33ccffee)", "rgba(00ff99ee)" }, angle = 45 },
            border_inactive = "rgba(595959aa)",
        },
        -- The bar shows the stacked apps (shell/bar/StackSection.qml).
        groupbar = { enabled = false },
    },
})

----------------
-- WINDOW RULES
----------------

hl.window_rule({
    name = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name = "fix-xwayland-drags",
    match = {
        class = "^$",
        title = "^$",
        xwayland = true,
        float = true,
        fullscreen = false,
        pin = false,
    },
    no_focus = true,
})

hl.window_rule({
    name = "steam-no-blur",
    match = { class = "^(steam_app_.*)$" },
    no_blur = true,
})

hl.window_rule({
    name = "steam-full-opacity",
    match = { class = "^(steam_app_.*)$" },
    opacity = "1.0 override 1.0 override 1.0 override",
})

hl.window_rule({
    name = "steam-no-animation",
    match = { class = "^(steam_app_.*)$" },
    no_anim = true,
})

-- File pickers: a small, solid window in the middle instead of a full-height see-through one.
hl.window_rule({
    name = "file-picker",
    match = { class = "^(xdg-desktop-portal-gtk)$" },
    float = true,
    center = true,
    size = "960 620",
    opacity = "1.0 override 1.0 override 1.0 override",
})

-- Screen share picker and volume control: same treatment as the file picker.
hl.window_rule({
    name = "small-tools",
    match = { class = "^(hyprland-share-picker|org\\.pulseaudio\\.pavucontrol)$" },
    float = true,
    center = true,
    size = "800 560",
    opacity = "1.0 override 1.0 override 1.0 override",
})

----------------
-- STAY ON YOUR DESKTOP
----------------

-- Pop-up windows of X11 apps (Battle.net and other Wine/Proton games have
-- them) can take focus even with misc.focus_on_activate off, and Hyprland then
-- jumps to their desktop. So while its desktop is hidden, a floating X11 window
-- can't take focus. Going back to that desktop lifts it.
local held = {}     -- address -> true: may not take focus now
local normal = {}   -- address -> true: a normal window; Hyprland already stops those
local arriving = {} -- address -> true: opening on another desktop right now
local unseen = {}   -- address -> number: opened on a hidden desktop, highest is newest
local covering = {} -- address -> true: an unseen window that went fullscreen

local function hold(win, on)
    held[win.address] = on or nil
    hl.dispatch(hl.dsp.window.set_prop({
        window = "address:" .. win.address, prop = "no_focus", value = on and "1" or "unset",
    }))
end

local function newest_unseen(windows)
    local newest
    for _, w in ipairs(windows) do
        if unseen[w.address] and (not newest or unseen[w.address] > unseen[newest.address]) then newest = w end
    end
    return newest
end

local function hold_hidden()
    local freed = false
    local newest = {}   -- hidden desktop -> its newest unseen window, or false
    for _, w in ipairs(hl.get_windows()) do
        local ws = w.workspace
        local away = ws ~= nil and not ws.visible and not w.pinned
        -- An unseen window goes first when you get to its desktop. Focusing the
        -- app you left there would take a new game out of fullscreen.
        local second = false
        if away and next(unseen) then
            if newest[ws.id] == nil then newest[ws.id] = newest_unseen(hl.get_workspace_windows(ws)) or false end
            second = newest[ws.id] and newest[ws.id].address ~= w.address
        end
        if w.xwayland or arriving[w.address] or held[w.address] or second then
            local hidden = arriving[w.address] or second or (away and w.xwayland and w.floating and not normal[w.address]) or false
            if hidden ~= (held[w.address] or false) then
                hold(w, hidden)
                freed = freed or not hidden
            end
        end
    end
    return freed
end

-- Hyprland picks the window to focus before it reports the switch, when the
-- windows there are still held, so pick it again.
local function on_switch(ws)
    local last = ws and newest_unseen(hl.get_workspace_windows(ws))
    for _, w in ipairs(ws and hl.get_workspace_windows(ws) or {}) do unseen[w.address] = nil end
    if not hold_hidden() or not ws then return end
    local active = hl.get_active_window()
    if active and active.workspace and active.workspace.visible then return end
    if last and not last.accepts_input then last = nil end
    local new = last
    for _, w in ipairs(hl.get_workspace_windows(ws)) do
        if not new and w.accepts_input and w.focus_history_id >= 0
            and (not last or w.focus_history_id < last.focus_history_id) then
            last = w
        end
    end
    if not last then return end
    local pos = hl.get_cursor_pos()
    hl.dispatch(hl.dsp.focus({ window = "address:" .. last.address }))
    -- Hyprland tried the app you left there first, which ends fullscreen
    if new and covering[new.address] and (new.fullscreen or 0) == 0 then
        hl.dispatch(hl.dsp.window.fullscreen({ window = "address:" .. new.address, mode = "fullscreen", action = "set" }))
    end
    covering[last.address] = nil
    if pos then hl.dispatch(hl.dsp.cursor.move({ x = pos.x, y = pos.y })) end
end

hl.on("window.fullscreen", function(w)
    if w and unseen[w.address] and w.workspace and not w.workspace.visible then
        covering[w.address] = (w.fullscreen or 0) >= 2 or nil
    end
end)
hl.on("workspace.active", on_switch)
hl.on("workspace.special_active", on_switch)
hl.on("window.move_to_workspace", hold_hidden)
hl.on("window.update_state", hold_hidden)
hl.on("window.open", function(w)
    if w then arriving[w.address] = nil end
    hold_hidden()
end)
-- Only normal windows report "urgent", and they do so just before a click in
-- the bar or on a notification focuses them, so let those through.
hl.on("window.urgent", function(w)
    if not w or arriving[w.address] then return end
    normal[w.address] = true
    if held[w.address] then
        hold(w, false)
        hl.timer(hold_hidden, { timeout = 50, type = "oneshot" })
    end
end)
hl.on("window.close", function(w)
    if w then held[w.address], normal[w.address], arriving[w.address], unseen[w.address], covering[w.address] = nil, nil, nil, nil, nil end
end)
-- after a config reload, take over the windows held before it
hl.on("config.reloaded", hold_hidden)

----------------
-- OPEN WHERE YOU LAUNCHED IT
----------------

-- hypr-launch-ws-daemon can only move a window after it has shown up on your
-- desktop and taken the keyboard. This runs before that: when an app was
-- launched from another desktop, its window goes there unseen. It follows the
-- daemon's rules and reads what the daemon knows from a small file; whatever
-- it can't tell in time, the daemon still moves afterwards.
local launch_state = (os.getenv("XDG_RUNTIME_DIR") or "") .. "/hypr-launch-state-"
    .. (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "")
local first_window = 900   -- seconds, FIRST_WINDOW in the daemon
local opened = 0
local desktops = {}        -- { time since boot, desktop } for each switch

local function read_all(path)
    local f = io.open(path, "rb")
    if not f then return "" end
    local s = f:read("a")
    f:close()
    return s or ""
end

local function uptime()
    return tonumber(read_all("/proc/uptime"):match("^%S+")) or 0
end

local function note_desktop(ws)
    if ws and ws.id and ws.id > 0 then
        table.insert(desktops, { uptime(), ws.id })
        if #desktops > 500 then table.remove(desktops, 1) end
    end
end

local function desktop_at(time)
    for i = #desktops, 1, -1 do
        if desktops[i][1] <= time then return desktops[i][2] end
    end
end

-- parent and start time (seconds since boot) of a process
local function process(pid)
    local rest = read_all("/proc/" .. pid .. "/stat"):match("^.*%) (.*)$")
    if not rest then return end
    local f = {}
    for word in rest:gmatch("%S+") do f[#f + 1] = word end
    return tonumber(f[2]), (tonumber(f[20]) or 0) / 100
end

local function launched_from(pid)
    local known = {}
    for key, ws, till in read_all(launch_state):gmatch("(%S+) (%d+) (%d+)\n") do
        known[key] = { ws = tonumber(ws), till = tonumber(till) }
    end
    local now, up = os.time(), uptime()
    local function pick(key, ws, started)
        local k = known[key]
        if k then return now <= k.till and k.ws or nil end
        return now - started <= first_window and ws or nil
    end

    local tag, tag_ws, tag_time
    local root, root_start, climbing
    local p = pid
    for _ = 1, 40 do
        local parent, started = process(p)
        if not parent then break end
        local args = read_all("/proc/" .. p .. "/cmdline")
        if args:sub(1, 400):find("\0SteamLaunch\0", 1, true) then
            local k = known["game:" .. p]
            if not k then return end   -- the daemon hasn't seen it yet
            if now <= k.till then return k.ws end
        end
        if not tag then
            local env = "\0" .. read_all("/proc/" .. p .. "/environ")
            tag_ws, tag_time = env:match("%zHYPR_LAUNCH_WS=(%d+)"), env:match("%zHYPR_LAUNCH_TIME=(%d+)")
            tag = tag_ws and tag_time and "tag:" .. tag_ws .. ":" .. tag_time
        end
        -- wrapper scripts start right before the app itself
        if not root then
            root, root_start, climbing = p, started, true
        elseif climbing and root_start - started <= 10 then
            root, root_start = p, started
        else
            climbing = false
        end
        if parent <= 1 then break end
        p = parent
    end
    local ws = tag and pick(tag, tonumber(tag_ws), tonumber(tag_time))
    if ws then return ws end
    if root then return pick("process:" .. root, desktop_at(root_start), now - (up - root_start)) end
end

hl.on("workspace.active", note_desktop)
-- not while the config is still loading: Hyprland has no desktops yet then
hl.on("config.reloaded", function() note_desktop(hl.get_active_workspace()) end)
hl.on("hyprland.start", function() note_desktop(hl.get_active_workspace()) end)

hl.on("window.open_early", function(w)
    local here = hl.get_active_workspace()
    -- somewhere else already: a window rule or its parent window put it there
    if not w or not here or not w.workspace or w.workspace.id ~= here.id or (w.pid or 0) <= 0 then return end
    local ok, ws = pcall(launched_from, w.pid)
    if not ok or not ws or ws < 1 or ws == here.id then return end
    arriving[w.address] = true
    opened = opened + 1
    unseen[w.address] = opened
    hold(w, true)
    hl.dispatch(hl.dsp.window.move({ window = "address:" .. w.address, workspace = ws, follow = false }))
end)
