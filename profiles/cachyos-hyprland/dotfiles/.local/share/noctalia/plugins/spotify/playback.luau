local spotify = require("./mpris.luau")
local playback = {}
local open = false
local preview
local sliderValue
local pendingSeek
local clockPosition
local clockTime = 0
local subscription
local coverUrl
local coverPath
local cachedCover

local function position(now)
    local anchor = pendingSeek and pendingSeek.position or clockPosition
    local time = pendingSeek and pendingSeek.time or clockTime
    if anchor and playback.playing then
        return anchor + math.max(0, now - time) / 1000 * (playback.rate or 1)
    end
    return anchor
end

local function timestamp(seconds)
    seconds = math.floor(seconds)
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function render()
    local duration = playback.duration or 0
    local elapsed = preview or position(noctalia.nowMs())
    if elapsed and duration > 0 then elapsed = math.min(duration, elapsed) end
    local canSeek = playback.canSeek and playback.trackId and duration > 0 and elapsed ~= nil
    local title = playback.title
    local subtitle = playback.artist
    if not title or title == "" then title = "No track" end
    if not subtitle or subtitle == "" then
        subtitle = playback.available and "" or "Player unavailable"
    end
    local cover = coverPath and ui.image({ path = coverPath, width = 42, height = 42, fit = "cover", radius = 6 })
        or ui.row({ width = 42, height = 42, align = "center", justify = "center",
            fill = "surface_container", radius = 6 }, {
            ui.glyph({ name = "brand-spotify", color = "primary", size = 21 }),
        })
    local items = {
        ui.row({ gap = 8, align = "center" }, {
            cover,
            ui.column({ gap = 2, flexGrow = 1 }, {
                ui.label({ text = title, fontWeight = "semibold", fontSize = 14, maxWidth = 166, maxLines = 1 }),
                ui.label({ text = subtitle, color = "on_surface_variant", fontSize = 12, maxWidth = 166, maxLines = 1 }),
            }),
            ui.button({
                glyph = "x", width = 24, height = 26, variant = "ghost", tooltip = "Close",
                onClick = function() panel.close() end,
            }),
        }),
    }
    if playback.trackId and duration > 0 then
        local maximum = math.max(duration, 1)
        if not preview then
            sliderValue = math.min(maximum, math.floor((elapsed or 0) * 10 + 0.5) / 10)
        end
        items[2] = ui.slider({
            key = playback.trackId, min = 0, max = maximum,
            step = 0.1, value = preview or sliderValue, controlSize = "sm", enabled = canSeek == true,
            onChange = "previewSeek", onDragEnd = "commitSeek",
        })
        items[3] = ui.row({ justify = "space_between", align = "center" }, {
            ui.label({ text = elapsed and timestamp(elapsed) or "—", color = "on_surface_variant", fontSize = 11 }),
            ui.label({ text = timestamp(duration), color = "on_surface_variant", fontSize = 11 }),
        })
    end
    if playback.available then items[#items + 1] = spotify.buttons(playback, 34, 28, true) end
    panel.render(ui.column({ gap = 4, padding = 8, align = "stretch" }, items))
end

local function updateCover(url)
    if coverUrl == url then return end
    coverUrl, coverPath = url, nil
    local imageId = type(url) == "string" and url:match("^https://i%.scdn%.co/image/(%x+)$")
    if not imageId or #imageId ~= 40 then return end
    local cache = noctalia.pluginDataDir()
    if not cache then return end
    local path = cache .. "/cover-" .. imageId .. ".jpg"
    if path == cachedCover then
        coverPath = path
        return
    end
    noctalia.http({ url = url, follow_redirects = false }, function(response)
        if coverUrl ~= url or not response.ok or type(response.body) ~= "string"
                or #response.body > 3000000 or response.body:sub(1, 3) ~= "\255\216\255" then return end
        if noctalia.writeFile(path, response.body) then
            if cachedCover and cachedCover ~= path then noctalia.removeFile(cachedCover) end
            cachedCover, coverPath = path, path
            if open then render() end
        end
    end)
end

function previewSeek(value)
    local requested = tonumber(value)
    if not open or not requested then return end
    -- Stock Noctalia 5.8 also echoes reconciled values; the local build
    -- leaves the callback disconnected during programmatic updates.
    if not preview and sliderValue and math.abs(requested - sliderValue) < 0.00001 then return end
    if playback.canSeek and playback.trackId then
        preview = requested
        render()
    end
end

function commitSeek()
    if not open then return end
    if preview and playback.canSeek and playback.trackId then
        local request = { position = math.clamp(preview, 0, playback.duration), time = noctalia.nowMs() }
        pendingSeek = request
        if not spotify.seek(playback.trackId, request.position, function(result)
            if pendingSeek ~= request then return end
            if result.exitCode == 0 then
                request.resyncAfter = noctalia.nowMs()
            else
                pendingSeek = nil
                if open then render() end
            end
        end) then
            pendingSeek = nil
        end
    end
    preview = nil
    render()
end

local function sync(nextPlayback)
    local now = noctalia.nowMs()
    local trackChanged = playback.trackId ~= nextPlayback.trackId
    local reset = trackChanged or playback.playing ~= nextPlayback.playing
    if trackChanged then preview, pendingSeek = nil, nil end
    if pendingSeek and pendingSeek.resyncAfter and (nextPlayback.requestedAt or 0) >= pendingSeek.resyncAfter then
        pendingSeek, reset = nil, true
    end
    local reported = nextPlayback.elapsed
    if reset or not nextPlayback.playing or clockPosition == nil
            or (reported and reported ~= playback.elapsed and math.abs(reported - position(now)) >= 0.65) then
        clockPosition, clockTime = reported, now
    end
    if pendingSeek and playback.playing ~= nextPlayback.playing then
        pendingSeek.position, pendingSeek.time = position(now), now
    end
    playback = nextPlayback
    updateCover(playback.artUrl)
end

noctalia.state.watch("playback", function(nextPlayback)
    if not open then return end
    sync(nextPlayback or {})
    if not preview then render() end
end)

function update()
    if not open then return end
    if pendingSeek and noctalia.nowMs() - pendingSeek.time > 2500 then
        pendingSeek = nil
        clockPosition, clockTime = playback.elapsed, noctalia.nowMs()
        if not preview then render() end
    elseif playback.playing and clockPosition and not preview then
        render()
    end
end

function onOpen()
    open = true
    clockPosition, sliderValue = nil, nil
    sync(noctalia.state.get("playback") or {})
    subscription = noctalia.compositor.subscribe(nil, function(event)
        if event == "workspacev2" or event == "activespecialv2" or event == "focusedmonv2" or event == "reset" then
            panel.close()
        end
    end)
    render()
end

function onClose()
    open = false
    preview, pendingSeek = nil, nil
    if subscription then
        noctalia.compositor.unsubscribe(subscription)
        subscription = nil
    end
end

-- Panels opt in to their lightweight timer; the host stops it on close.
panel.setWantsSecondTicks(true)
