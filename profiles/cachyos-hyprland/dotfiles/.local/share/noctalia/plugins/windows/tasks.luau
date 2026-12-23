local panelId = "flowerarch/windows:actions"
local compositor = 'require("config.flowerarch_windows")'
local icons = {}
local requestPending = false
local dirty = false
local lastSnapshot
local contexts = {}
local hoveredId

local function task_tile(task, output, workspace)
    local app = task.class
    local initial = task.initialClass or app
    local key = app .. "\t" .. initial
    local path = icons[key]
    if path == nil then
        path = noctalia.appIconPath(app, 24)
            or noctalia.appIconPath(initial, 24)
            or noctalia.appIconPath("application-x-executable", 24)
            or false
        icons[key] = path
    end
    -- Button glyph slots deliberately tint their image. Keep the icon as a
    -- regular image child to preserve the desktop entry's original colors.
    local icon = path and ui.image({ path = path, width = 18, height = 18, colorize = false })
        or ui.glyph({ name = "app-window", size = 17, color = "on_surface_variant" })
    local title = task.title ~= "" and task.title or app
    return ui.column({
        key = task.id, width = 24, height = 27,
        align = "center", justify = "center", gap = 2,
        fill = task.active and "primary/0.28" or nil,
        radius = task.active and 7 or nil,
        opacity = task.active and 1 or 0.68,
        tooltip = task.minimized and ("Minimized · " .. title) or title,
        onClick = function()
            local code = compositor .. (".task_action(%q, %q, %q, 'activate')"):format(output, workspace, task.id)
            noctalia.runAsync({ "hyprctl", "eval", code })
        end,
        onHover = "onTaskHover",
    }, {
        ui.row({ height = 20, align = "center" }, { icon }),
    })
end

local function render(snapshot, output)
    contexts = {}
    local row = {}
    for _, task in ipairs(snapshot.tasks) do
        contexts[task.id] = { task = task, output = output, workspace = snapshot.current }
        row[#row + 1] = task_tile(task, output, snapshot.current)
    end
    if hoveredId and not contexts[hoveredId] then hoveredId = nil end
    barWidget.render(ui.row({ gap = 3, height = #row > 0 and 27 or nil, align = "center" }, row))
    barWidget.setVisible(#row > 0)
end

function onTaskHover(inside, id)
    if inside == "true" then
        hoveredId = id
    elseif hoveredId == id then
        hoveredId = nil
    end
end

function onRightClick()
    local context = contexts[hoveredId]
    if context then
        noctalia.state.set("task", context)
        noctalia.togglePanel(panelId)
    end
end

local function refresh()
    if requestPending then dirty = true; return end
    dirty = false
    local output = barWidget.outputName() or ""
    requestPending = noctalia.runAsync({
        "hyprctl", "repl", compositor .. (".snapshot(%q)"):format(output),
    }, function(result)
        requestPending = false
        if dirty then refresh(); return end
        if result.exitCode == 0 and result.stdout ~= lastSnapshot then
            local model = noctalia.json.decode(result.stdout)
            if model and model.tasks and model.current then
                lastSnapshot = result.stdout
                render(model, output)
            end
        end
    end, 1000)
end

local events = {
    reset = true, configreloaded = true, workspacev2 = true, activespecialv2 = true,
    focusedmonv2 = true, activewindowv2 = true, movewindowv2 = true,
    openwindow = true, closewindow = true, windowtitlev2 = true, fullscreen = true,
    createworkspacev2 = true, destroyworkspacev2 = true, changeworkspaceid = true, pin = true,
}

noctalia.compositor.subscribe(nil, function(event)
    if event == "workspacev2" or event == "activespecialv2" or event == "focusedmonv2" or event == "reset" then
        hoveredId = nil
    end
    if events[event] then refresh() end
end)

-- Recover a snapshot after a shell or compositor event connection reconnects.
noctalia.setUpdateInterval(5000)
function update() refresh() end
refresh()
