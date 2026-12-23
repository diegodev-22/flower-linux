local games = {}
local slots, members, rules, retiring = {}, {}, {}, {}
local slot_tag = "flowerarch-game-slot-"
local checking, retire_timer = {}, nil
local retired_callback

local function saved_slot(window)
    for _, tag in ipairs(window.tags or {}) do
        local id = tonumber(tag:match("^flowerarch%-game%-slot%-(%d+)%*?$"))
        if id and id >= 1 then return id end
    end
end

local function helper(class)
    return class == "steam" or class == "steam.exe" or class == "com.valvesoftware.steam"
        or class:find("steamwebhelper", 1, true) or class:find("launcher", 1, true)
        or class:find("bootstrapper", 1, true) or class:find("easyanticheat", 1, true)
        or class:find("_eac", 1, true) or class:find("battleye", 1, true)
        or class == "beservice.exe" or class == "beclient.exe" or class:find("epicwebhelper", 1, true)
        or class == "explorer.exe" or class == "xalia.exe" or class == "wineboot.exe"
        or class:find("crashreport", 1, true) or class:find("discord", 1, true)
        or class == "vesktop" or class:find("lutris", 1, true)
        or class:find("heroic", 1, true) or class:find("bottles", 1, true)
end

local function game_class(window)
    local class = (window.class or ""):lower()
    local initial = (window.initial_class or ""):lower()
    if helper(class) or helper(initial) or class:find("gameoverlayui", 1, true) then return end
    for _, name in ipairs({ initial, class }) do
        if name:match("^steam_app_%d+$") or name:match("^gamescope")
                or name:match("%-win64%-shipping") or name == "risk" or name == "risk.exe"
                or name:match("^risk global domination") then
            return name
        end
    end
    local tag = (window.xdg_tag or ""):lower()
    if window.content_type == "game" or tag == "game" or tag == "gaming" or tag == "desktop-game"
            or tag:match("^steam[._-]app[._-]%d+$") then
        return initial ~= "" and initial or class
    end
end

function games.is_game(window)
    return members[window.stable_id] ~= nil or game_class(window) ~= nil
end

function games.is_workspace(id)
    return id ~= nil and slots[id] ~= nil
end

function games.is_retiring(workspace)
    local id = workspace.id
    return id ~= nil and retiring[id] == workspace
end

function games.on_retired(callback)
    retired_callback = callback
end

local function proc_file(pid, name, limit)
    if type(pid) ~= "number" or pid <= 0 then return "" end
    local file = io.open(("/proc/%d/%s"):format(pid, name), "rb")
    if not file then return "" end
    local content = file:read(limit) or ""
    file:close()
    return content
end

local function identity(window)
    local pid = window.pid
    local class = (window.class or ""):lower()
    local initial = (window.initial_class or ""):lower()
    if helper(class) or helper(initial) then return end

    -- Read only association markers; a Proton prefix identifies the title,
    -- while the launcher, its helpers and the Steam client are never seeds.
    local executable = proc_file(pid, "cmdline", 4096):match("^([^%z]*)"):lower():gsub("\\", "/")
    if helper(executable:match("[^/]+$") or "") then return end
    local env = "\0" .. proc_file(pid, "environ", 131072)
    local steam_tag = initial:match("^steam_app_(%d+)$") or class:match("^steam_app_(%d+)$")
        or (window.xdg_tag or ""):lower():match("^steam[._-]app[._-](%d+)$")
    local steam = steam_tag or env:match("%zSteamAppId=(%d+)%z") or env:match("%zSTEAM_COMPAT_APP_ID=(%d+)%z")
    if steam == "0" then steam = nil end
    local prefix = env:match("%zSTEAM_COMPAT_DATA_PATH=([^%z]+)") or env:match("%zWINEPREFIX=([^%z]+)")
    local epic = prefix and prefix:match("/com%.epicgames%.eglv2/compat/compatdata/([^/]+)")
    local store
    if epic and not steam_tag then
        store = "epic:" .. epic
    elseif steam then
        store = "steam:" .. steam
    end
    local name = game_class(window)
    local overlay = class:find("overlay", 1, true) or executable:find("overlay", 1, true)
    local proton_game = executable:match("^%a:/.*%.exe$")
        and not executable:find("/windows/system32/", 1, true)
        and not executable:find("/com.epicgames.eglv2/compat/", 1, true)
        and (epic or (steam and executable:find("/steamapps/common/", 1, true)
            and not executable:find("/wallpaper_engine/", 1, true)))
    if not overlay and (name or proton_game) then
        if store then return store, true end
        if name and name ~= "" and name ~= "unrealwindow" and not name:match("^gamescope") then
            return "class:" .. name, true
        end
        return "pid:" .. tostring(pid), true
    end
    local dedicated_prefix = prefix and steam and (prefix .. "/"):find("/compatdata/" .. steam .. "/", 1, true)
    if overlay or epic or dedicated_prefix then return store, false end
    return nil, false
end

function games.process_start(pid)
    if type(pid) ~= "number" or pid <= 0 then return end
    local file, _, errno = io.open(("/proc/%d/stat"):format(pid), "r")
    if not file then
        if errno == 2 or errno == 3 then return false end
        return nil
    end
    local stat = file:read("*a") or ""
    file:close()
    -- The command name can contain spaces and parentheses. The fields after
    -- the final ')' begin with process state; start time is field 22.
    local fields = stat:match("^%d+ %(.+%) (.+)$")
    if not fields then return end
    local index = 0
    for field in fields:gmatch("%S+") do
        index = index + 1
        if index == 1 and (field == "Z" or field == "X") then return false end
        if index == 20 then return tonumber(field) end
    end
end
local process_start = games.process_start

local function enable_rules(id, monitor)
    local entry = rules[id]
    if not entry then
        entry = { layouts = {} }
        -- Initial placement only; never move an existing desktop window.
        entry.desktop = hl.window_rule({ match = { workspace = tostring(id) }, workspace = "1 silent" })
        rules[id] = entry
    end
    local layout = entry.layouts[monitor.name]
    if not layout then
        layout = hl.workspace_rule({
            workspace = tostring(id), monitor = monitor.name, layout = "dwindle", persistent = true,
        })
        entry.layouts[monitor.name] = layout
    end
    layout:set_enabled(true)
    entry.desktop:set_enabled(true)
    return layout, entry.desktop
end

local function create_slot(id, monitor)
    local layout, desktop = enable_rules(id, monitor)
    local slot = {
        id = id, monitor = monitor.name, members = {}, identities = {}, processes = {}, layout = layout, desktop = desktop,
    }
    retiring[id] = nil
    slots[id] = slot
    return slot
end

local function find_slot(window, key)
    local pid = window.pid
    for _, slot in pairs(slots) do
        if key and slot.identities[key] then return slot end
        if pid and pid > 0 then
            if slot.processes[pid] and process_start(pid) == slot.processes[pid] then return slot end
            for _, member in pairs(slot.members) do
                if member.pid == pid then return slot end
            end
        end
    end
end

local function update_tag(window, number)
    local old = saved_slot(window)
    if old ~= number then
        if old then
            hl.dispatch(hl.dsp.window.tag({ window = window, tag = "-" .. slot_tag .. old }))
        end
        hl.dispatch(hl.dsp.window.tag({ window = window, tag = "+" .. slot_tag .. number }))
    end
end

local function remember(window, slot, key, primary)
    local id = window.stable_id
    members[id], slot.members[id] = slot, window
    if key then slot.identities[key] = true end
    if primary then
        local started = process_start(window.pid)
        if started then slot.processes[window.pid] = started end
    end
    checking[slot] = nil
    update_tag(window, slot.id)
end

local function release_slot(slot)
    slots[slot.id] = nil
    slot.layout:set_enabled(false)
    slot.desktop:set_enabled(false)
end

function games.renumber(workspace, target)
    local slot = slots[workspace.id]
    if slot and not workspace.monitor then return false end
    hl.dispatch(hl.dsp.workspace.change_id({ workspace = workspace, id = target }))
    if workspace.id ~= target then return false end
    if slot then
        release_slot(slot)
        slot.id = target
        slots[target] = slot
        slot.layout, slot.desktop = enable_rules(target, workspace.monitor)
        for _, window in pairs(slot.members) do update_tag(window, target) end
    end
    return true
end

local function confirm_empty_slots()
    if retire_timer then return end
    retire_timer = hl.timer(function()
        retire_timer = nil
        for slot in pairs(checking) do
            local workspace = hl.get_workspace(slot.id)
            -- Allow transient unmaps, and keep the slot while any window
            -- remains mapped there, including unrecognized game dialogs.
            local has_window = false
            for _, window in ipairs(workspace and workspace:get_windows() or {}) do
                if window.mapped then
                    has_window = true
                    break
                end
            end
            if not has_window then
                checking[slot] = nil
                retiring[slot.id] = workspace
                release_slot(slot)
                if workspace and retired_callback then retired_callback(workspace) end
            end
        end
        if next(checking) then confirm_empty_slots() end
    end, { timeout = 350, type = "oneshot" })
end

local function place(window, attach_only)
    if not window.mapped or not window.workspace or not window.monitor then return end
    local id = window.stable_id
    local slot = members[id]
    local key, primary
    local new_member = not slot
    local opened_slot = false
    if not slot then
        key, primary = identity(window)
        -- A helper explicitly excluded by identity must not join by PID.
        if primary == nil then return end
        slot = find_slot(window, key)
        if not slot and primary and not attach_only then
            local number = 3
            while hl.get_workspace(number) or slots[number] do number = number + 1 end
            slot = create_slot(number, window.monitor)
            opened_slot = true
        end
        if not slot then return end
        members[id], slot.members[id] = slot, window
    end
    if window.workspace.id ~= slot.id then
        hl.dispatch(hl.dsp.window.move({ window = window, workspace = slot.id, follow = window.active }))
    end
    if new_member then
        if window.workspace and window.workspace.id == slot.id then
            remember(window, slot, key, primary)
            return opened_slot
        else
            members[id], slot.members[id] = nil, nil
            if opened_slot then release_slot(slot) end
        end
    end
end

local order, queued, timer = {}, {}, nil
local function queue(window)
    if not window or not window.mapped then return end
    local id = window.stable_id
    if queued[id] then return end
    queued[id] = true
    order[#order + 1] = id
    if timer then return end
    timer = hl.timer(function()
        local pending, wanted = order, queued
        order, queued, timer = {}, {}, nil
        local live = {}
        for _, candidate in ipairs(hl.get_windows()) do
            local candidate_id = candidate.stable_id
            if wanted[candidate_id] then live[candidate_id] = candidate end
        end
        local opened_slot = false
        for _, candidate_id in ipairs(pending) do
            if live[candidate_id] and place(live[candidate_id]) then opened_slot = true end
        end
        -- Splash screens and related dialogs can map before the main window.
        if opened_slot then
            for _, candidate in ipairs(hl.get_windows()) do
                if not members[candidate.stable_id] then place(candidate, true) end
            end
        end
    end, { timeout = 1, type = "oneshot" })
end

hl.on("window.open", queue)
hl.on("window.class", queue)
hl.on("window.update_rules", function(window)
    if window and not members[window.stable_id] and game_class(window) then queue(window) end
end)
hl.on("window.move_to_workspace", function(window)
    local slot = window and members[window.stable_id]
    if slot and window.workspace and window.workspace.id ~= slot.id then queue(window) end
end)

local function checkpoint_path()
    local runtime, instance = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    if runtime and instance then return runtime .. "/hypr/" .. instance .. "/flowerarch-games" end
end

-- A reload can happen while a game has no mapped surface carrying its tag.
-- Keep process evidence only for this compositor instance, not in user state.
hl.on("config.unload", function()
    local path = checkpoint_path()
    if not path or not next(slots) then return end
    local file = io.open(path .. ".new", "w")
    if not file then return end
    for id, slot in pairs(slots) do
        local workspace = hl.get_workspace(id)
        local monitor = workspace and workspace.monitor
        for pid, started in pairs(slot.processes) do
            file:write(id, "\t", monitor and monitor.name or slot.monitor, "\t", pid, "\t", started, "\n")
        end
    end
    if file:close() then os.rename(path .. ".new", path) end
end)

local function restore_processes()
    local path = checkpoint_path()
    local file = path and io.open(path, "r")
    if not file then return end
    for line in file:lines() do
        local number, output, pid, started = line:match("^(%d+)\t([^\t]+)\t(%d+)\t(%d+)$")
        local id = tonumber(number)
        if id and id >= 1 then
            local slot = slots[id]
            local workspace = hl.get_workspace(id)
            local monitor = workspace and workspace.monitor or hl.get_monitor(output)
            if not slot and monitor and (not workspace or workspace.is_empty) then
                slot = create_slot(id, monitor)
            end
            if slot then
                slot.processes[tonumber(pid)] = tonumber(started)
                if not next(slot.members) then checking[slot] = true end
            end
        end
    end
    file:close()
    os.remove(path)
    if next(checking) then confirm_empty_slots() end
end

hl.on("config.reloaded", function()
    local live = hl.get_windows()
    -- Restore the old mapping before routing untagged windows on reload.
    for _, window in ipairs(live) do
        local id = window.mapped and saved_slot(window)
        if id and window.workspace and window.workspace.id == id and window.monitor then
            local key, primary = identity(window)
            remember(window, slots[id] or create_slot(id, window.monitor), key, primary)
        end
    end
    restore_processes()
    for _, window in ipairs(live) do queue(window) end
end)

hl.on("window.close", function(window)
    local id = window.stable_id
    queued[id] = nil
    local slot = members[id]
    if slot then
        members[id], slot.members[id] = nil, nil
        if not next(slot.members) then checking[slot] = true end
    end
    if next(checking) then confirm_empty_slots() end
end)

hl.on("workspace.removed", function()
    for id, workspace in pairs(retiring) do
        if hl.get_workspace(id) ~= workspace then retiring[id] = nil end
    end
end)

return games
