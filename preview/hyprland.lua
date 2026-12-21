local root = assert(os.getenv("VEYRA_PREVIEW_ROOT"), "Run veyra glass-preview")
local function quote(path)
    return "'" .. path:gsub("'", "'\\''") .. "'"
end

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
hl.config({
    input = { kb_layout = "us,ru", kb_options = "grp:alt_shift_toggle" },
    general = {
        border_size = 0,
    },
    layers = {
        allow_new_top_layers_over_existing_fullscreen = false,
    },
    decoration = {
        rounding = 10,
        blur = {
            enabled = true,
            size = 4,
            passes = 2,
            new_optimizations = false,
            xray = false,
            noise = 0.015,
        },
    },
})
-- Ease into and out of the zoom when a window changes size.
hl.curve("veyraZoom", { type = "bezier", points = {{0.4, 0}, {0.2, 1}} })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3.2, bezier = "veyraZoom" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 1.8, bezier = "default", style = "popin 94%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.4, bezier = "default", style = "popin 96%" })
hl.animation({ leaf = "layers", enabled = true, speed = 1.6, bezier = "default", style = "fade" })
hl.window_rule({ match = { class = ".*" }, float = true })

for _, namespace in ipairs({"veyra-panel", "veyra-menu", "veyra-quick", "veyra-tasks"}) do
    hl.layer_rule({
        match = { namespace = "^" .. namespace .. "$" },
        blur = true,
        ignore_alpha = 0.12,
    })
end

hl.on("hyprland.start", function()
    hl.exec_cmd("python3 " .. quote(root .. "/session.py") .. " start")
    hl.exec_cmd("lxqt-policykit-agent")
    hl.exec_cmd("if command -v hyprpm >/dev/null 2>&1; then hyprpm reload; fi")
    local data = os.getenv("XDG_DATA_HOME")
    if not data or data == "" then data = os.getenv("HOME") .. "/.local/share" end
    local plugin = data .. "/veyra/genie.so"
    local file = io.open(plugin, "r")
    if file then
        file:close()
        hl.exec_cmd("hyprctl plugin load " .. quote(plugin))
    end
end)

hl.bind("SUPER + Return", hl.dsp.exec_cmd("foot"))
hl.bind("SUPER + SHIFT + Q", hl.dsp.exit())
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

hl.bind("Print", hl.dsp.exec_cmd("python3 " .. quote(root .. "/session.py") .. " screen"))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("python3 " .. quote(root .. "/session.py") .. " area"))

hl.bind("SUPER + Up", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
hl.bind("SUPER + SHIFT + Up", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
hl.bind("ALT + F4", hl.dsp.window.close())
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"))
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"))
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"))
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"))
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("python3 " .. quote(root .. "/session.py") .. " up"))
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("python3 " .. quote(root .. "/session.py") .. " down"))

-- The panel sends set/unset_minimized for a particular Wayland handle.
-- Hyprland forwards these as window.minimize, including identical titles.
local hidden = "special:minimized"
local saved = {}
local modes = { [1] = "maximized", [2] = "fullscreen" }

local function setMode(win, mode, action)
    if mode then
        hl.dispatch(hl.dsp.window.fullscreen({ window = win, mode = mode, action = action }))
    end
end

function veyraMinimize(win, minimize)
    if not win or not win.mapped or not win.workspace then return end
    local ws, id = win.workspace, win.address
    if minimize then
        if ws.special then return end
        local state = {
            workspace = ws.id and tostring(ws.id) or ("name:" .. ws.name),
            mode = modes[win.fullscreen]
        }
        saved[id] = state
        -- Move the floating window with its original geometry intact.
        setMode(win, state.mode, "unset")
        hl.dispatch(hl.dsp.window.move({ window = win, workspace = hidden, follow = false }))
        if win.workspace and win.workspace.addressable_name ~= hidden then
            saved[id] = nil
            setMode(win, state.mode, "set")
        end
    elseif ws.addressable_name == hidden then
        -- Existing minimized windows survive a config reload without Lua state.
        local state = saved[id]
        local target = state and state.workspace or hl.get_active_workspace()
        if not target then return end
        hl.dispatch(hl.dsp.window.move({ window = win, workspace = target, follow = true }))
        if not win.workspace or win.workspace.addressable_name == hidden then return end
        saved[id] = nil
        if state then setMode(win, state.mode, "set") end
    end
end

-- One ordered stream per compositor, including fast Alt+Tab releases.
local tabPath = os.getenv("XDG_RUNTIME_DIR") .. "/hypr/" ..
    (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "") .. "/veyra-tabs"
local tabHeld = false
local function sendTab(key)
    local file = io.open(tabPath, "a")
    if not file then return false end
    file:write(key)
    file:close()
    return true
end
local function advance(key)
    tabHeld = sendTab(key)
    if not tabHeld then hl.dispatch(hl.dsp.window.cycle_next()) end
end
hl.bind("ALT + Tab", function() advance("+") end)
hl.bind("ALT + SHIFT + Tab", function() advance("-") end)
for _, key in ipairs({"Alt_L","Alt_R"}) do
    hl.bind(key, function()
        if tabHeld then sendTab("!") end
        tabHeld = false
    end, {release = true, ignore_mods = true, transparent = true, non_consuming = true})
end
hl.bind("ALT + Escape", function()
    if tabHeld then sendTab("x") end
    tabHeld = false
end)

hl.on("window.minimize", veyraMinimize)
hl.on("window.close", function(win) saved[win.address] = nil end)

-- Dismiss the overlay left open by the old Super+M binding.
hl.on("config.reloaded", function()
    if not hl.get_active_special_workspace then return end
    local ws = hl.get_active_special_workspace()
    if ws and ws.addressable_name == hidden then
        hl.dispatch(hl.dsp.workspace.toggle_special("minimized"))
    end
end)

-- Hyprbars reloads the config after loading. Keep bare sessions usable.
if hl.plugin and hl.plugin.hyprbars then
    local maximize = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']]
    hl.config({
        plugin = {
            hyprbars = {
                bar_height = 32,
                bar_color = "rgba(10152299)",
                bar_blur = true,
                bar_title_enabled = true,
                bar_text_size = 13,
                bar_text_font = "Sans",
                bar_text_align = "center",
                bar_buttons_alignment = "right",
                bar_padding = 12,
                bar_button_padding = 8,
                bar_part_of_window = true,
                icon_on_hover = true,
                on_double_click = maximize,
            },
        },
    })

    -- Right edge first. The blurred title remains visible through the tint.
    local function light(tint, glyph, command)
        hl.plugin.hyprbars.add_button({
            bg_color = tint, fg_color = "rgb(ffffff)",
            size = 14, icon = glyph, action = command,
        })
    end
    light("rgba(ff706bb8)", "×", "hyprctl dispatch 'hl.dsp.window.close()'")
    light("rgba(51e58ab8)", "+", maximize)
    light("rgba(ffca55b8)", "−", "hyprctl eval 'veyraMinimize(hl.get_active_window(), true)'")
end
