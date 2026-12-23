local flowerarch = {}
local games = require("config.flowerarch_games")
local autostart = require("config.autostart")
local grid = "lua:flower_grid"
local tile_limit = 4

hl.layout.register("flower_grid", {
    recalculate = function(ctx)
        -- Overflow moves run after layout callbacks. Keep the first four
        -- cells stable while the newly mapped targets are waiting to move.
        local count = math.min(#ctx.targets, tile_limit)
        if count == 0 then
            return
        elseif count == 1 then
            ctx.targets[1]:place(ctx.area)
        elseif count == 2 then
            for index, target in ipairs(ctx.targets) do
                target:place(ctx:column(index, 2))
            end
        elseif count == 3 then
            local right = ctx:column(2, 2)
            ctx.targets[1]:place(ctx:column(1, 2))
            ctx.targets[2]:place(ctx:split(right, "top", 0.5))
            ctx.targets[3]:place(ctx:split(right, "bottom", 0.5))
        else
            for index = 1, count do
                ctx.targets[index]:place(ctx:grid_cell(index, 2, 2))
            end
        end
    end,
})

hl.config({
    general = { layout = grid },
    binds = { hide_special_on_workspace_change = true },
    layers = { allow_new_top_layers_over_existing_fullscreen = false },
    cursor = {
        no_warps = true,
        persistent_warps = false,
        warp_on_change_workspace = 0,
        warp_on_monitor_change = 0,
        warp_on_toggle_special = 0,
    },
})

local function tiled(window)
    return window.mapped and not window.hidden and not window.floating
end

flowerarch.is_game = games.is_game

local function tile_count(workspace)
    local count = 0
    for _, window in ipairs(workspace:get_windows()) do
        if tiled(window) and not window.pinned
                and (window.fullscreen or 0) == 0 and (window.fullscreen_client or 0) == 0
                and not flowerarch.is_game(window) and not autostart.is_pending_window(window) then
            count = count + 1
        end
    end
    return count
end

local function ordinary(window)
    local workspace = window.workspace
    return workspace and workspace.id and workspace.tiled_layout == grid
        and not games.is_workspace(workspace.id)
        and not workspace.has_fullscreen and tiled(window) and not window.group
        and not window.pinned and (window.fullscreen or 0) == 0
        and (window.fullscreen_client or 0) == 0 and not flowerarch.is_game(window)
        and not autostart.is_pending_window(window)
end

local function next_workspace(workspace)
    for id = workspace.id + 1, 4294967295 do
        local next = hl.get_workspace(id)
        if not games.is_workspace(id) and (not next or (next.monitor == workspace.monitor
                and next.tiled_layout == grid and not next.has_fullscreen
                and tile_count(next) < tile_limit)) then
            return id
        end
    end
end

local function move_to_available_workspace(window, follow)
    local destination = next_workspace(window.workspace)
    if destination then
        hl.dispatch(hl.dsp.window.move({
            window = window, workspace = destination, follow = follow,
        }))
        return window.workspace and window.workspace.id == destination
    end
end

-- Wait until the compositor has applied the initial rules and focus, and
-- recheck each candidate so bursts of windows don't take the same last slot.
local overflow = {}
local queued = {}
local overflow_timer
local function place_overflow()
    overflow_timer = nil
    local pending, wanted = overflow, queued
    overflow, queued = {}, {}
    local live = {}
    for _, window in ipairs(hl.get_windows()) do
        if wanted[window.stable_id] then live[window.stable_id] = window end
    end
    for _, id in ipairs(pending) do
        local window = live[id]
        if window and ordinary(window) and tile_count(window.workspace) > tile_limit then
            if move_to_available_workspace(window, true) then
                hl.dispatch(hl.dsp.focus({ window = window }))
            end
        end
    end
end

local function queue_overflow(window)
    if ordinary(window) and not queued[window.stable_id] and tile_count(window.workspace) > tile_limit then
        queued[window.stable_id] = true
        overflow[#overflow + 1] = window.stable_id
        if not overflow_timer then
            overflow_timer = hl.timer(place_overflow, { timeout = 120, type = "oneshot" })
        end
    end
end

hl.on("window.open", queue_overflow)
hl.on("window.move_to_workspace", queue_overflow)
hl.on("window.update_state", function(window, changes)
    if window and changes.float == false then
        queue_overflow(window)
    end
end)
hl.on("window.fullscreen", function(window)
    local workspace = window.workspace
    if workspace and not workspace.has_fullscreen then
        local windows = workspace:get_windows()
        for index = #windows, 1, -1 do
            queue_overflow(windows[index])
        end
    end
end)

function flowerarch.move_tile()
    local window = hl.get_active_window()
    if window and ordinary(window) then
        move_to_available_workspace(window, true)
    end
end

function flowerarch.move_to(window, destination)
    if not window or window.pinned or flowerarch.is_game(window) then
        return
    end
    local source = window.workspace
    if not source or games.is_workspace(source.id) or source.name == "special:flowerarch-minimized"
            or source.id == destination then
        return
    end
    local target = hl.get_workspace(destination)
    if games.is_workspace(destination)
            or (target and (target.fullscreen_mode >= 2 or (not window.floating and tile_count(target) >= tile_limit))) then
        hl.notification.create({ text = "The destination workspace is full or has a fullscreen window.", timeout = 3000 })
        return
    end
    hl.dispatch(hl.dsp.window.move({ window = window, workspace = destination, follow = false }))
end

function flowerarch.restore_as_floating(window, workspace)
    -- Restoring must not move one of the other windows out of its workspace.
    return workspace and not window.floating and (workspace.fullscreen_mode >= 2
        or (workspace.tiled_layout == grid and tile_count(workspace) >= tile_limit))
end

local desktop_scratchpad
function flowerarch.toggle_desktop()
    local monitor = hl.get_active_monitor()
    if not monitor or not monitor.active_workspace then
        return
    end

    if monitor.active_workspace.name == "desktop" then
        hl.dispatch(hl.dsp.focus({ workspace = "previous_per_monitor" }))
        if desktop_scratchpad and not monitor.active_special_workspace then
            monitor:set_special_workspace(desktop_scratchpad)
        end
        desktop_scratchpad = nil
    else
        local special = monitor.active_special_workspace
        desktop_scratchpad = special and special.addressable_name:gsub("^special:", "")
        if special then
            monitor:set_special_workspace(nil)
        end
        hl.dispatch(hl.dsp.focus({ workspace = "name:desktop" }))
    end
end

local restore_bar
function flowerarch.peek_bar()
    local monitor = hl.get_active_monitor()
    local workspace = monitor and (monitor.active_special_workspace or monitor.active_workspace)
    if not workspace or workspace.fullscreen_mode < 2 then
        return
    end
    hl.exec_cmd("noctalia msg bar-layer-set overlay default")
    if restore_bar then
        restore_bar:set_timeout(4500)
    else
        restore_bar = hl.timer(function()
            restore_bar = nil
            hl.exec_cmd("noctalia msg bar-layer-set top default")
        end, { timeout = 4500, type = "oneshot" })
    end
end

hl.on("config.unload", function()
    if restore_bar then
        hl.exec_cmd("noctalia msg bar-layer-set top default")
    end
end)

return flowerarch
