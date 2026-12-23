local grid = require("config.flowerarch")
local games = require("config.flowerarch_games")
local windows = {}
local parked = "special:flowerarch-minimized"
local scratchpad = "special:special"
local park_tag = "flowerarch-park-"
local parking_pattern = "^flowerarch%-park%-(%x+)%-(%d)%-(%d)%*?$"
local kept_areas = {}
local unmapped, closing = {}, {}
local switch_session

local function workspace_key(workspace)
    if not workspace then return nil end
    if workspace.id then return tostring(workspace.id) end
    if workspace.special then return workspace.addressable_name end
    return "name:" .. workspace.addressable_name
end

-- A window tag survives a Hyprland config reload and disappears when the
-- window closes. Encode the selector so whitespace cannot alter a tag.
local function saved_origin(window)
    for _, tag in ipairs(window.tags or {}) do
        local hex, internal, client = tag:match(parking_pattern)
        if hex and #hex % 2 == 0 then
            local origin = hex:gsub("%x%x", function(byte) return string.char(tonumber(byte, 16)) end)
            return origin, tag:gsub("%*$", ""), tonumber(internal), tonumber(client)
        end
    end
end

local function parking_record(window)
    if workspace_key(window.workspace) == parked then return saved_origin(window) end
end

local function logical_workspace(window)
    return parking_record(window) or workspace_key(window.workspace)
end

local function parking_tag(origin, internal, client)
    local hex = origin:gsub(".", function(byte) return string.format("%02x", byte:byte()) end)
    return park_tag .. hex .. "-" .. internal .. "-" .. client
end

local function usable(window)
    return window and window.mapped and window.workspace
end

local function current_area(monitor)
    return monitor and (monitor.active_special_workspace or monitor.active_workspace)
end

-- Keep the native workspace while windows are parked or temporarily unmapped.
local function sync_parked_areas()
    local origins = {}
    for _, window in ipairs(hl.get_windows()) do
        if usable(window) then
            local origin = logical_workspace(window)
            if not parking_record(window) and (not tonumber(origin) or games.is_workspace(tonumber(origin))) then
                origin = nil
            end
            local monitor = origin and hl.get_workspace(origin)
            monitor = monitor and monitor.monitor or window.monitor
            if origin and origin ~= "1" and not origin:match("^special:") and monitor then
                origins[origin] = monitor.name
            end
        end
    end
    for _, record in pairs(unmapped) do
        if record.area ~= "1" and record.monitor then origins[record.area] = record.monitor.name end
    end
    for origin, entry in pairs(kept_areas) do
        if origins[origin] ~= entry.monitor and entry.rule:is_enabled() then
            entry.rule:set_enabled(false)
        end
    end
    for origin, monitor in pairs(origins) do
        local entry = kept_areas[origin]
        if not entry or entry.monitor ~= monitor then
            kept_areas[origin] = {
                monitor = monitor, rule = hl.workspace_rule({ workspace = origin, monitor = monitor, persistent = true }),
            }
        elseif not entry.rule:is_enabled() then
            entry.rule:set_enabled(true)
        end
    end
end

local function protected(window)
    return games.is_workspace(window.workspace.id) or grid.is_game(window)
end

local function find_window(id)
    for _, window in ipairs(hl.get_windows()) do
        if window.stable_id == id and usable(window) then return window end
    end
end

local function tag_window(window, tag)
    hl.dispatch(hl.dsp.window.tag({ window = window, tag = tag }))
end

local function fullscreen_state(window, internal, client)
    hl.dispatch(hl.dsp.window.fullscreen_state({
        window = window, internal = internal, client = client, action = "set", layout_aware = false,
    }))
end

function windows.minimize(window)
    window = window or hl.get_active_window()
    if not usable(window) or protected(window) or window.pinned or workspace_key(window.workspace) == parked then
        return
    end
    local origin = workspace_key(window.workspace)
    local internal, client = window.fullscreen or 0, window.fullscreen_client or 0
    local tag = parking_tag(origin, internal, client)
    -- A window moved out by an external dispatcher may still carry its old tag.
    for _, previous_tag in ipairs(window.tags or {}) do
        if previous_tag:match(parking_pattern) then
            tag_window(window, "-" .. previous_tag:gsub("%*$", ""))
        end
    end
    tag_window(window, "+" .. tag)
    if internal ~= 0 or client ~= 0 then fullscreen_state(window, 0, 0) end
    hl.dispatch(hl.dsp.window.move({ window = window, workspace = parked, follow = false }))
    if workspace_key(window.workspace) ~= parked then
        tag_window(window, "-" .. tag)
        fullscreen_state(window, internal, client)
    end
    sync_parked_areas()
end

local function focus(window)
    hl.dispatch(hl.dsp.focus({ window = window }))
    if window.floating then
        hl.dispatch(hl.dsp.window.alter_zorder({ window = window, mode = "top" }))
    end
end

local function restore(window)
    local origin, tag, internal, client = parking_record(window)
    if not origin then return end
    local original_workspace = hl.get_workspace(origin)
    local covering_window = original_workspace and original_workspace.fullscreen_mode >= 2
    local temporary_float = grid.restore_as_floating(window, original_workspace)
    if temporary_float then
        hl.dispatch(hl.dsp.window.float({ window = window, action = "enable" }))
    end
    hl.dispatch(hl.dsp.window.move({ window = window, workspace = origin, follow = false }))
    if workspace_key(window.workspace) == origin then
        tag_window(window, "-" .. tag)
        if temporary_float and window.floating and window.monitor then
            local output, size = window.monitor.mode, window.size
            hl.dispatch(hl.dsp.window.resize({
                window = window,
                x = math.min(size.x, math.floor(output.width * 0.68)),
                y = math.min(size.y, math.floor(output.height * 0.68)),
            }))
            hl.dispatch(hl.dsp.window.center({ window = window }))
        end
        focus(window)
        if not covering_window and (internal ~= 0 or client ~= 0) then
            fullscreen_state(window, internal, client)
        end
    elseif temporary_float then
        hl.dispatch(hl.dsp.window.float({ window = window, action = "disable" }))
    end
    sync_parked_areas()
end

-- Noctalia activates a selected switcher entry directly through Hyprland. If
-- that entry is parked, route the activation through our normal restore path.
local active_restore_pending = {}
hl.on("window.active", function(window)
    if switch_session and window and window.active and window.stable_id ~= switch_session.last then
        switch_session = nil
    end
    if not usable(window) or not parking_record(window) then return end
    local id = window.stable_id
    if active_restore_pending[id] then return end
    active_restore_pending[id] = true
    hl.timer(function()
        active_restore_pending[id] = nil
        if usable(window) and window.active and parking_record(window) then
            restore(window)
        end
    end, { timeout = 1, type = "oneshot" })
end)

local function focus_or_restore(window)
    if workspace_key(window.workspace) == parked then
        if parking_record(window) then restore(window) end
    else
        focus(window)
    end
end

local function more_recent(a, b)
    local first, second = a.focus_history_id or math.huge, b.focus_history_id or math.huge
    if first == second then return a.stable_id < b.stable_id end
    return first < second
end

-- Keep the order stable across successive quick Alt+Tab taps, even though
-- restoring/focusing changes MRU. Candidates are live compositor windows only.
function windows.switch(step)
    local active = hl.get_active_window()
    local area = active and workspace_key(active.workspace)
    if not area or area == parked then return false end

    local active_id = active.stable_id
    local live, candidates = {}, {}
    for _, window in ipairs(hl.get_windows()) do
        if usable(window) and not window.hidden and (window.class ~= "" or window.initial_class ~= "")
                and logical_workspace(window) == area then
            live[window.stable_id] = window
            candidates[#candidates + 1] = window
        end
    end

    if not switch_session or area ~= switch_session.area or active_id ~= switch_session.last then
        switch_session = { area = area, order = {} }
    end
    local session, order, added = switch_session, {}, {}
    for _, id in ipairs(session.order) do
        if live[id] then
            order[#order + 1], added[id] = id, true
        end
    end

    table.sort(candidates, more_recent)
    for _, window in ipairs(candidates) do
        local id = window.stable_id
        if not added[id] then order[#order + 1] = id end
    end

    session.order = order
    if #order == 0 then return false end

    local index = step > 0 and 0 or 1
    for i, id in ipairs(order) do
        if id == active_id then index = i; break end
    end
    local target_id = order[(index - 1 + step) % #order + 1]
    session.last = target_id
    if target_id ~= active_id then focus_or_restore(live[target_id]) end
    return true
end

local function switcher_step_command(step)
    return "noctalia msg window-switcher hold all" .. (step < 0 and " reverse" or "")
end

local switcher_namespace = "noctalia-window-switcher"
local function switcher_is_open()
    for _, layer in ipairs(hl.get_layers({ namespace = switcher_namespace })) do
        if layer.mapped then return true end
    end
    return false
end

local alt_tab_gesture
-- input.keyboard.key reports XKB keycodes (evdev + 8) before Hyprland
-- updates its bind state. On Alt-up, check only the *other* Alt key.
local tab_keycode = 23
local other_alt = { [64] = "Alt_R", [108] = "Alt_L" }

-- The pending and precision phases are mutually exclusive. Quick mode commits
-- here once; precision mode delegates its one activation to Noctalia's held
-- switcher session when Alt is released.
hl.on("input.keyboard.key", function(keycode, _, state)
    local gesture = alt_tab_gesture
    if state ~= 0 or not gesture then return end

    if keycode == tab_keycode then
        gesture.tab_down = false
        return
    end

    local other = other_alt[keycode]
    if not other or hl.is_key_down(other) then return end
    alt_tab_gesture = nil
    if gesture.phase == "pending" then
        windows.quick_switch(gesture.first_step)
    end
end)

hl.on("layer.closed", function(layer)
    if layer.namespace == switcher_namespace and alt_tab_gesture and alt_tab_gesture.phase == "precision" then
        alt_tab_gesture.phase = "cancelled"
    end
end)

function windows.quick_switch(step)
    return windows.switch(step)
end

function windows.alt_tab_press(step)
    local gesture = alt_tab_gesture
    if not gesture then
        alt_tab_gesture = { phase = "pending", tab_down = true, first_step = step }
        return
    end
    if gesture.tab_down or gesture.phase == "cancelled" then return end

    gesture.tab_down = true
    if gesture.phase == "pending" then
        gesture.phase = "precision"
        -- The first press chooses the initial preview. This second distinct
        -- press enters precision without committing a quick switch.
        hl.exec_cmd(switcher_step_command(gesture.first_step))
    elseif switcher_is_open() then
        -- Send one tap to the exclusive layer before the next real input
        -- event. An asynchronous IPC step can arrive after Alt-up.
        local mods = step < 0 and "ALT SHIFT" or "ALT"
        hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = "Tab", state = "down" }))
        hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = "Tab", state = "up" }))
    end
end

function windows.alt_tab_escape()
    local gesture = alt_tab_gesture
    if not gesture then return end
    -- The non-consuming bind lets Noctalia process Escape before Alt-up.
    gesture.phase = "cancelled"
end

local function has_mapped_windows(workspace)
    for _, window in ipairs(workspace and workspace:get_windows() or {}) do
        if window.mapped then return true end
    end
    return false
end

local function guard_special(workspace, monitor)
    if not workspace or not monitor then return end
    if workspace_key(workspace) ~= parked and has_mapped_windows(workspace) then return end
    hl.timer(function()
        if monitor.active_special_workspace == workspace
                and (workspace_key(workspace) == parked or not has_mapped_windows(workspace)) then
            monitor:set_special_workspace(nil)
        end
    end, { timeout = 15, type = "oneshot" })
end

hl.on("workspace.special_active", guard_special)

function windows.toggle_scratchpad()
    local monitor = hl.get_active_monitor()
    if not monitor then return end
    if workspace_key(monitor.active_special_workspace) == scratchpad then
        monitor:set_special_workspace(nil)
    elseif has_mapped_windows(hl.get_workspace(scratchpad)) then
        hl.dispatch(hl.dsp.workspace.toggle_special())
    else
        local recent
        for _, window in ipairs(hl.get_windows()) do
            if usable(window) and parking_record(window) == scratchpad
                    and (not recent or more_recent(window, recent)) then
                recent = window
            end
        end
        if recent then restore(recent) end
    end
end

function windows.dismiss_overlays()
    local monitor = hl.get_active_monitor()
    if monitor and monitor.active_special_workspace then
        monitor:set_special_workspace(nil)
    end
    hl.exec_cmd("noctalia msg panel-close; noctalia msg window-switcher close")
end

function windows.maximize(window)
    window = window or hl.get_active_window()
    if usable(window) and not protected(window) and not parking_record(window) and window.fullscreen == 0 then
        fullscreen_state(window, 1, 1)
    end
end

function windows.unmaximize(window)
    window = window or hl.get_active_window()
    if usable(window) and not protected(window) and window.fullscreen % 2 == 1 then
        local client = window.fullscreen_client or 0
        fullscreen_state(window, window.fullscreen - 1, client - client % 2)
    end
end

function windows.down()
    local window = hl.get_active_window()
    if not usable(window) then return end
    if window.fullscreen % 2 == 1 then
        windows.unmaximize(window)
    else
        windows.minimize(window)
    end
end

function windows.close(window)
    window = window or hl.get_active_window()
    if not usable(window) then return end
    local id = window.stable_id
    local request = {}
    closing[id] = request
    hl.timer(function()
        if closing[id] == request then closing[id] = nil end
    end, { timeout = 4000, type = "oneshot" })
    hl.dispatch(hl.dsp.window.close({ window = window }))
end

function windows.task_action(output, expected_workspace, id, action, destination)
    local window = find_window(id)
    local monitor = output == "" and hl.get_active_monitor() or hl.get_monitor(output)
    if not window or workspace_key(current_area(monitor)) ~= expected_workspace
            or logical_workspace(window) ~= expected_workspace then
        return
    end
    local origin = parking_record(window)
    if action == "activate" then
        focus_or_restore(window)
    elseif action == "restore" and origin then
        restore(window)
    elseif action == "minimize" then
        windows.minimize(window)
    elseif action == "maximize" then
        windows.maximize(window)
    elseif action == "unmaximize" then
        windows.unmaximize(window)
    elseif action == "move" and not origin and type(destination) == "number" then
        grid.move_to(window, destination)
    elseif action == "close" then
        windows.close(window)
    end
end

local function occupied()
    local areas = {}
    for _, window in ipairs(hl.get_windows()) do
        if usable(window) then
            local area = logical_workspace(window)
            if area ~= parked then
                local workspace = hl.get_workspace(area)
                areas[area] = workspace and workspace.monitor or window.monitor
            end
        end
    end
    for _, record in pairs(unmapped) do areas[record.area] = record.monitor end
    for _, workspace in ipairs(hl.get_workspaces()) do
        if games.is_workspace(workspace.id) then areas[tostring(workspace.id)] = workspace.monitor end
    end
    return areas
end

local function numbered_areas(areas, monitor)
    local numbers = {}
    for key, output in pairs(areas) do
        local number = tonumber(key)
        if number and output == monitor then numbers[#numbers + 1] = number end
    end
    table.sort(numbers)
    return numbers
end

local function focus_workspace(target)
    hl.dispatch(hl.dsp.focus({ workspace = target }))
end

function windows.cycle_workspace(step)
    local workspace = hl.get_active_workspace()
    if not workspace then return end
    local areas = occupied()
    local numbers = numbered_areas(areas, workspace.monitor)
    if #numbers == 0 then return end
    local index = step > 0 and 0 or 1
    for i, target in ipairs(numbers) do
        if target == workspace.id or target == workspace_key(workspace) then index = i; break end
        if workspace.id and type(target) == "number" and target < workspace.id then
            index = step > 0 and i or i + 1
        end
    end
    focus_workspace(numbers[(index - 1 + step) % #numbers + 1])
end

local previous = {}
local pending_cleanup, deferred_cleanup
local last_desktop = {}
local workspace_epoch = 0
local compact_pending, compact_timer, exit_timer = false, nil, nil
local function remember_desktop(workspace)
    if workspace and workspace.id and not games.is_workspace(workspace.id)
            and not games.is_retiring(workspace) and workspace.monitor then
        last_desktop[workspace.monitor.name] = workspace.id
    end
end

local function check_empty(key)
    local workspace = hl.get_active_workspace()
    if workspace_key(workspace) ~= key or not tonumber(key) then return end
    if games.is_workspace(workspace.id) then return end
    local game = games.is_retiring(workspace)
    if not game and workspace.id <= 1 then return end
    if pending_cleanup and pending_cleanup.workspace == workspace and pending_cleanup.epoch == workspace_epoch then return end
    local check = { workspace = workspace, key = key, epoch = workspace_epoch }
    pending_cleanup = check
    hl.timer(function()
        if pending_cleanup == check then pending_cleanup = nil end
        if check.epoch ~= workspace_epoch or workspace ~= hl.get_active_workspace()
                or games.is_workspace(workspace.id)
                or not workspace.is_empty or has_mapped_windows(workspace) then return end
        local areas = occupied()
        if areas[key] then return end
        local numbers = numbered_areas(areas, workspace.monitor)
        if game then
            local last = last_desktop[workspace.monitor.name]
            local target
            for _, number in ipairs(numbers) do
                if not games.is_workspace(number)
                        and (not target or (last and math.abs(number - last) < math.abs(target - last))) then
                    target = number
                end
            end
            focus_workspace(target or 1)
            return
        end
        if #workspace:get_windows() > 0 then return end
        if hl.get_active_special_workspace() then
            deferred_cleanup = check
            return
        end
        if workspace.id == 2 then
            focus_workspace(1)
            return
        end
        local best
        for _, number in ipairs(numbers) do
            if not games.is_workspace(number)
                    and (not best or math.abs(number - workspace.id) < math.abs(best - workspace.id)) then
                best = number
            end
        end
        focus_workspace(best or 1)
    end, { timeout = 90, type = "oneshot" })
end

hl.on("workspace.special_active", function(special, monitor)
    if special or not deferred_cleanup or monitor ~= hl.get_active_monitor() then return end
    local check = deferred_cleanup
    deferred_cleanup = nil
    if check.epoch == workspace_epoch then check_empty(check.key) end
end)

local function update_workspace_references(old, id)
    local from, to = tostring(old), tostring(id)
    for _, window in ipairs(hl.get_windows()) do
        local origin, tag, internal, client = parking_record(window)
        if origin == from then
            tag_window(window, "-" .. tag)
            tag_window(window, "+" .. parking_tag(to, internal, client))
        end
    end
    for _, record in pairs(unmapped) do
        if record.area == from then record.area = to end
    end
    for window, area in pairs(previous) do
        if area == from then previous[window] = to end
    end
    for monitor, area in pairs(last_desktop) do
        if area == old then last_desktop[monitor] = id end
    end
end

local function compact_workspaces()
    local areas = occupied()
    local ordered, spare = {}, 0
    for _, workspace in ipairs(hl.get_workspaces()) do
        local id = workspace.id
        if id and id > 0 then
            spare = math.max(spare, id)
            if id > 1 and areas[tostring(id)] then ordered[#ordered + 1] = workspace end
        end
    end
    table.sort(ordered, function(a, b) return a.id < b.id end)
    for index, workspace in ipairs(ordered) do
        local id = index + 1
        local old = workspace.id
        if old ~= id then
            local placeholder = hl.get_workspace(id)
            if placeholder then
                if placeholder.visible or not placeholder.is_empty or #placeholder:get_windows() > 0
                        or areas[tostring(id)] then return end
                -- Native IDs cannot collide, even with an empty persistent
                -- workspace. Only that empty object is moved out of the way.
                spare = spare + 1
                if not games.renumber(placeholder, spare) then return end
            end
            if not games.renumber(workspace, id) then return end
            update_workspace_references(old, id)
            sync_parked_areas()
        end
    end
    compact_pending = false
end

local function schedule_compaction()
    if not compact_pending or compact_timer then return end
    compact_timer = hl.timer(function()
        compact_timer = nil
        compact_workspaces()
    end, { timeout = 130, type = "oneshot" })
end

local function workspace_closed(area)
    local id = tonumber(area)
    if not id or id <= 1 or occupied()[area] then return end
    compact_pending = true
    check_empty(area)
    schedule_compaction()
end

games.on_retired(function(workspace) workspace_closed(workspace_key(workspace)) end)

local function check_unmapped()
    if exit_timer or not next(unmapped) then return end
    exit_timer = hl.timer(function()
        exit_timer = nil
        local still_unmapped = {}
        for _, window in ipairs(hl.get_windows({ mapped = false })) do
            still_unmapped[window.stable_id] = true
        end
        local closed = {}
        for id, record in pairs(unmapped) do
            local current = games.process_start(record.pid)
            -- After the remap grace period, only a parked window can reserve
            -- its origin. XWayland can keep unparked toplevels alive after close.
            if not record.parked or record.explicit or not still_unmapped[id]
                    or current == false or (record.started and current and current ~= record.started) then
                closed[record.area], unmapped[id] = true, nil
            end
        end
        if next(closed) then sync_parked_areas() end
        for area in pairs(closed) do workspace_closed(area) end
        check_unmapped()
    end, { timeout = 300, type = "oneshot" })
end

hl.on("config.reloaded", function()
    remember_desktop(hl.get_last_workspace())
    remember_desktop(hl.get_active_workspace())
    sync_parked_areas()
    for _, window in ipairs(hl.get_windows()) do
        if usable(window) then previous[window.stable_id] = logical_workspace(window) end
    end
    for _, monitor in ipairs(hl.get_monitors()) do
        guard_special(monitor.active_special_workspace, monitor)
    end
    -- Repair gaps left by closes before this configuration was loaded.
    compact_pending = true
    schedule_compaction()
end)
hl.on("workspace.active", function(workspace)
    workspace_epoch = workspace_epoch + 1
    remember_desktop(workspace)
    schedule_compaction()
end)
hl.on("monitor.focused", function() workspace_epoch = workspace_epoch + 1 end)
hl.on("workspace.removed", schedule_compaction)
hl.on("window.open", function(window)
    switch_session = nil
    local id = window.stable_id
    local old_id = id
    if not unmapped[id] and not games.is_game(window) then
        local started = games.process_start(window.pid)
        for candidate, record in pairs(unmapped) do
            if not record.explicit and started and started == record.started and record.pid == window.pid
                    and record.class == window.initial_class and record.title == window.initial_title then
                if old_id ~= id then old_id = id; break end
                old_id = candidate
            end
        end
    end
    local record = unmapped[old_id]
    if record then
        unmapped[old_id] = nil
        if record.parked then
            local _, old_tag = saved_origin(window)
            if old_tag then tag_window(window, "-" .. old_tag) end
            tag_window(window, "+" .. parking_tag(record.area, record.internal, record.client))
            if workspace_key(window.workspace) ~= parked then
                hl.dispatch(hl.dsp.window.move({ window = window, workspace = parked, follow = false }))
            end
        elseif window.workspace and logical_workspace(window) ~= record.area then
            hl.dispatch(hl.dsp.window.move({ window = window, workspace = record.area, follow = window.active }))
        end
    end
    previous[id] = logical_workspace(window)
    hl.timer(sync_parked_areas, { timeout = 40, type = "oneshot" })
end)
hl.on("window.move_to_workspace", function(window)
    local id = window.stable_id
    local old = previous[id]
    previous[id] = logical_workspace(window)
    if old ~= previous[id] then check_empty(old) end
    hl.timer(sync_parked_areas, { timeout = 40, type = "oneshot" })
    schedule_compaction()
end)
hl.on("window.close", function(window)
    local id = window.stable_id
    local area = logical_workspace(window) or previous[id]
    switch_session = nil
    active_restore_pending[id] = nil
    if tonumber(area) and not games.is_workspace(tonumber(area)) then
        local origin, _, internal, client = parking_record(window)
        unmapped[id] = { area = area, monitor = window.monitor, pid = window.pid,
            started = games.process_start(window.pid), class = window.initial_class,
            title = window.initial_title, explicit = closing[id] ~= nil,
            parked = origin ~= nil, internal = internal, client = client }
        check_unmapped()
    end
    closing[id], previous[id] = nil, nil
    hl.timer(sync_parked_areas, { timeout = 40, type = "oneshot" })
end)

local confirmation
local sequence = 0
function windows.request_close_workspace()
    local workspace = hl.get_active_special_workspace() or hl.get_active_workspace()
    local key = workspace_key(workspace)
    confirmation = nil
    if not key or key == parked then return end
    if games.is_workspace(workspace.id) then
        hl.notification.create({ text = "Game workspaces are protected.", timeout = 3000 })
        return
    end
    local members = {}
    for _, window in ipairs(hl.get_windows()) do
        if usable(window) and not protected(window) and logical_workspace(window) == key then
            members[#members + 1] = window.stable_id
        end
    end
    if #members == 0 then return end
    sequence = sequence + 1
    local token = string.format("%d-%d", os.time(), sequence)
    confirmation = { token = token, key = key, members = members, epoch = workspace_epoch, expires = os.time() + 60 }
    -- The cancel item is first; Escape and all other output are non-destructive.
    hl.exec_cmd(string.format([[choice=$(printf '%%s\n' 'Cancel' 'Close windows' | noctalia dmenu -p 'Close %d windows in the current workspace') &&
        [ "$choice" = 'Close windows' ] &&
        hyprctl eval 'require("config.flowerarch_windows").confirm_close("%s")']], #members, token))
end

function windows.confirm_close(token)
    local pending = confirmation
    if not pending or pending.token ~= token then return end
    confirmation = nil
    local current = hl.get_active_special_workspace() or hl.get_active_workspace()
    if os.time() > pending.expires or workspace_epoch ~= pending.epoch or workspace_key(current) ~= pending.key then return end
    for _, id in ipairs(pending.members) do
        local window = find_window(id)
        if window and not protected(window) and logical_workspace(window) == pending.key then
            windows.close(window)
        end
    end
end

local function json_string(text)
    return '"' .. text:gsub('[%z\1-\31\\"]', function(char)
        if char == '"' or char == "\\" then return "\\" .. char end
        return string.format("\\u%04x", char:byte())
    end) .. '"'
end

-- One compositor-side snapshot avoids combining asynchronously sampled
-- workspace, focus and window lists in the Noctalia widget.
function windows.snapshot(output)
    local monitor = output == "" and hl.get_active_monitor() or hl.get_monitor(output)
    if not monitor then return '{"tasks":[],"current":""}' end
    local workspace = current_area(monitor)
    local current = workspace_key(workspace)
    local tasks = {}
    for _, window in ipairs(hl.get_windows()) do
        if current and usable(window) and logical_workspace(window) == current then
            tasks[#tasks + 1] = string.format(
                '{"id":%s,"class":%s,"initialClass":%s,"title":%s,"active":%s,"minimized":%s,"maximized":%s,"protected":%s}',
                json_string(window.stable_id), json_string(window.class), json_string(window.initial_class),
                json_string(window.title), tostring(window.active), tostring(parking_record(window) ~= nil),
                tostring(window.fullscreen % 2 == 1), tostring(not not (protected(window) or window.pinned)))
        end
    end
    return '{"tasks":[' .. table.concat(tasks, ",") .. '],"current":' .. json_string(current or "") .. '}'
end

function windows.workspace_indicators(output)
    local monitor = output == "" and hl.get_active_monitor() or hl.get_monitor(output)
    local items = {}
    if monitor then
        local areas = occupied()
        local workspaces = hl.get_workspaces()
        table.sort(workspaces, function(left, right)
            if left.id or right.id then
                return (left.id or math.huge) < (right.id or math.huge)
            end
            return left.name < right.name
        end)
        for _, workspace in ipairs(workspaces) do
            local game = games.is_workspace(workspace.id)
            local has_entries = areas[workspace_key(workspace)] ~= nil
            if not workspace.special and workspace.monitor == monitor
                    and (has_entries or not workspace.id or (workspace.active and not games.is_retiring(workspace))) then
                items[#items + 1] = string.format(
                    '{"selector":%s,"name":%s,"active":%s,"occupied":%s,"urgent":%s,"game":%s}',
                    json_string(workspace_key(workspace)), json_string(game and tostring(workspace.id) or workspace.name),
                    tostring(workspace == monitor.active_workspace), tostring(has_entries),
                    tostring(workspace.has_urgent), tostring(game)
                )
            end
        end
    end
    return "[" .. table.concat(items, ",") .. "]"
end

return windows
