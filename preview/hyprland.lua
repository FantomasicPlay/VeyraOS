local root = assert(os.getenv("VEYRA_PREVIEW_ROOT"), "Run veyra glass-preview")
local function quote(path)
    return "'" .. path:gsub("'", "'\\''") .. "'"
end

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
hl.config({
    input = { kb_layout = "us,ru", kb_options = "grp:alt_shift_toggle" },
    decoration = {
        rounding = 10,
        blur = {
            enabled = true,
            size = 8,
            passes = 3,
            new_optimizations = false,
            xray = false,
            noise = 0.015,
        },
    },
})
hl.window_rule({ match = { class = ".*" }, float = true })

for _, namespace in ipairs({"veyra-panel", "veyra-menu", "veyra-quick", "veyra-tasks"}) do
    hl.layer_rule({
        match = { namespace = "^" .. namespace .. "$" },
        blur = true,
        ignore_alpha = 0.12,
    })
end

hl.on("hyprland.start", function()
    hl.exec_cmd("swaybg -m fill -i " .. quote(root .. "/Earth-Starlink.png"))
    hl.exec_cmd(quote(root .. "/build/veyra"))
    hl.exec_cmd("foot")
    hl.exec_cmd("lxqt-policykit-agent")
end)

hl.bind("SUPER + Return", hl.dsp.exec_cmd("foot"))
hl.bind("SUPER + SHIFT + Q", hl.dsp.exit())
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

hl.bind("Print", hl.dsp.exec_cmd("python3 " .. quote(root .. "/session.py") .. " screen"))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("python3 " .. quote(root .. "/session.py") .. " area"))
