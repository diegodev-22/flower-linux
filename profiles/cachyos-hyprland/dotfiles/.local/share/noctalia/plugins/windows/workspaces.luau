local compositor = 'require("config.flowerarch_windows")'
local pending = false
local dirty = false
local lastSnapshot

local function indicator(workspace)
    local isGaming = workspace.game
    local fill = workspace.urgent and "error" or workspace.active and "primary/0.28" or "surface"
    local ink = workspace.urgent and "on_error" or workspace.active and "on_surface" or "on_surface_variant"
    local label = ui.label({
        text = workspace.name, fontSize = 11, fontFamily = "Noto Sans",
        fontWeight = "medium", baseline = "inkCentered", color = ink,
    })
    local contents = isGaming and { ui.glyph({ name = "device-gamepad-2", size = 14, color = ink }), label }
        or { label }
    local action = ("local w=hl.get_workspace(%q); if w then hl.dispatch(hl.dsp.focus({workspace=w})) end")
        :format(workspace.selector)
    local slot = tonumber(workspace.selector)
    local tooltip = slot == 10 and "Gaming · Super+0"
        or slot and slot < 10 and ("Gaming · Super+" .. slot) or ("Gaming · " .. workspace.name)
    return ui.row({
        key = workspace.selector,
        width = isGaming and (24 + 6 * #workspace.name) or (workspace.active and 18 or 16),
        height = 16, radius = 8, fill = fill,
        opacity = (workspace.active or workspace.urgent) and 1 or 0.68,
        align = "center", justify = "center", gap = 3,
        tooltip = isGaming and tooltip or nil,
        onClick = function() noctalia.runAsync({ "hyprctl", "eval", action }) end,
    }, contents)
end

local function render(workspaces)
    local items = {}
    for _, workspace in ipairs(workspaces) do
        items[#items + 1] = indicator(workspace)
    end
    barWidget.render(ui.row({ gap = 4, height = 16, align = "center" }, items))
end

local function refresh()
    if pending then dirty = true; return end
    dirty = false
    local output = barWidget.outputName() or ""
    pending = noctalia.runAsync({
        "hyprctl", "repl", compositor .. (".workspace_indicators(%q)"):format(output),
    }, function(result)
        pending = false
        if dirty then refresh(); return end
        if result.exitCode ~= 0 or result.stdout == lastSnapshot then return end
        local model = noctalia.json.decode(result.stdout)
        if model then
            lastSnapshot = result.stdout
            render(model)
        end
    end, 1000)
end

local events = {
    reset = true, configreloaded = true, workspacev2 = true, focusedmonv2 = true,
    createworkspacev2 = true, destroyworkspacev2 = true, renameworkspace = true, changeworkspaceid = true, moveworkspacev2 = true,
    openwindow = true, closewindow = true, movewindowv2 = true, urgent = true, activewindowv2 = true,
}

noctalia.compositor.subscribe(nil, function(event)
    if events[event] then refresh() end
end)
refresh()
