local spotify = require("./mpris.luau")
local playback = { title = "" }
local samples
local waveformChanged = false
local lastFrame = 0
local lastAttempt = 0
local requestPending = false
local nextPoll = 0
local appOpen = false
local appProbePending = false
local nextAppProbe = 0
local titleWidth = 0
local titleStarted = 0
local lastOffset = 0
local titleLimit = 136
local titleFontSize = 13
local titleSpeed = 0.018 -- 18 px/s; phase values below are milliseconds.
local artwork = noctalia.appIconPath("spotify", 18)

local function titleOffset()
    local travel = titleWidth - titleLimit
    if travel <= 0 then return 0 end
    local forward = travel / titleSpeed
    local rewind = math.min(650, math.max(320, travel / 0.32))
    local elapsed = math.max(0, noctalia.nowMs() - titleStarted)
    local phase = elapsed % (850 + forward + 750 + rewind)
    if phase < 850 then return 0 end
    if phase < 850 + forward then return math.floor((phase - 850) * titleSpeed) end
    if phase < 1600 + forward then return travel end
    local position = (phase - 1600 - forward) / rewind
    local eased = position * position * (3 - 2 * position)
    return math.floor(travel * (1 - eased) + 0.5)
end

local function render()
    waveformChanged = false
    local icon = artwork and ui.image({ path = artwork, width = 18, height = 18, colorize = false })
        or ui.glyph({ name = "brand-spotify", color = "primary", size = 18 })
    local info = { icon }
    if playback.title ~= "" then
        lastOffset = playback.playing and titleOffset() or 0
        info[#info + 1] = ui.row({
            key = "title-viewport",
            width = titleWidth > 0 and math.min(titleWidth, titleLimit) or titleLimit,
            height = 20, clip = true, align = "center",
        }, {
            ui.label({
                text = playback.title, fontFamily = "Noto Sans", fontWeight = "medium",
                fontSize = titleFontSize, maxLines = 1, baseline = "inkCentered",
                translateX = -lastOffset,
            }),
        })
    end
    if playback.playing and samples then
        local bars = {}
        for index, amplitude in ipairs(samples) do
            bars[index] = ui.box({
                width = 3, height = 3 + 14 * math.min(1, math.sqrt(amplitude * 1.35)),
                radius = 1.5, fill = "primary",
            })
        end
        info[#info + 1] = ui.row({ gap = 1, height = 18, align = "center" }, bars)
    end
    local row = {
        ui.row({
            gap = 6, height = 24, align = "center",
            tooltip = playback.playing and playback.title or "Open playback",
            onClick = function() noctalia.togglePanel("flowerarch/spotify:playback") end,
        }, info),
    }
    if appOpen then
        row[2] = spotify.buttons(playback, 23, 24)
    end
    barWidget.render(ui.row({ gap = 4, height = 24, align = "center" }, row))
    barWidget.setVisible(appOpen)
end

local function measureTitle(title)
    titleWidth, lastOffset = 0, 0
    noctalia.setUpdateInterval(650)
    if title == "" then return end
    -- Measure the shaped text once per title instead of guessing from its bytes.
    noctalia.runAsync({ "python3", "-c", [[
import sys
import gi
gi.require_version("Pango", "1.0")
gi.require_version("PangoCairo", "1.0")
from gi.repository import Pango, PangoCairo
layout = Pango.Layout.new(PangoCairo.FontMap.get_default().create_context())
font = Pango.FontDescription.from_string("Noto Sans Medium")
font.set_absolute_size(float(sys.argv[1]) * Pango.SCALE)
layout.set_font_description(font)
layout.set_text(sys.argv[2], -1)
ink, logical = layout.get_pixel_extents()
print(max(logical.width, ink.x + ink.width))
    ]], tostring(titleFontSize), title }, function(result)
        if playback.title ~= title then return end
        titleWidth = result.exitCode == 0 and ((tonumber(result.stdout) or 0) + 1) or 0
        titleStarted = noctalia.nowMs()
        if playback.playing and titleWidth > titleLimit then noctalia.setUpdateInterval(33) end
        render()
    end, 1500)
end

local function updateAppOpen()
    local now = noctalia.nowMs()
    if appProbePending or now < nextAppProbe then return end
    nextAppProbe = now + 1000
    appProbePending = true
    noctalia.runAsync({ "pgrep", "-x", "spotify" }, function(result)
        appProbePending = false
        local nextOpen
        if result.exitCode == 0 then
            nextOpen = true
        elseif result.exitCode == 1 then
            nextOpen = false
        else
            return
        end
        if appOpen ~= nextOpen then
            appOpen = nextOpen
            if not appOpen then
                samples = nil
                playback = { title = "" }
                noctalia.state.set("playback", playback)
                noctalia.runAsync({ "noctalia", "msg", "panel-close", "flowerarch/spotify:playback" })
            end
            render()
        end
    end, 1000)
end

local function updateWaveform()
    local now = os.time()
    if samples and now - lastFrame >= 2 then
        samples = nil
        render()
    end
    if not playback.playing or now - math.max(lastAttempt, lastFrame) < 8 then return end
    if not (noctalia.commandExists("python3") and noctalia.commandExists("pw-dump")
            and noctalia.commandExists("pw-record")) then return end
    lastAttempt = now
    -- runStream takes a shell command. Quote the local plugin path.
    local script = (noctalia.pluginDir() .. "/waveform.py"):gsub("'", "'\\''")
    noctalia.runStream("exec python3 '" .. script .. "'", function(line)
        lastFrame = os.time()
        local values = noctalia.json.decode(line)
        local nextSamples = playback.playing and type(values) == "table" and #values == 9 and values or nil
        if nextSamples or samples then
            samples = nextSamples
            waveformChanged = true
            if titleWidth <= titleLimit then render() end
        end
    end)
end

function update()
    updateAppOpen()
    if playback.playing and titleWidth > titleLimit and (waveformChanged or titleOffset() ~= lastOffset) then
        render()
    end
    local now = noctalia.nowMs()
    if now < nextPoll and nextPoll - now < 650 then return end
    if requestPending then return end
    nextPoll = now + 620
    requestPending = spotify.read(function(nextPlayback)
        requestPending = false
        if not nextPlayback.available or (nextPlayback.title == "" and playback.title ~= "") then
            nextPlayback.title = playback.title
            nextPlayback.artist = playback.artist
            nextPlayback.artUrl = playback.artUrl
            if not nextPlayback.available then nextPlayback.duration = playback.duration end
        end
        local titleChanged = playback.playing ~= nextPlayback.playing or playback.title ~= nextPlayback.title
        local changed = titleChanged or playback.canPlay ~= nextPlayback.canPlay
            or playback.canPause ~= nextPlayback.canPause or playback.canNext ~= nextPlayback.canNext
            or playback.canPrevious ~= nextPlayback.canPrevious
        playback = nextPlayback
        if not playback.playing then samples = nil end
        noctalia.state.set("playback", playback)
        if titleChanged then measureTitle(playback.title) end
        if changed then render() end
        updateWaveform()
    end)
end

noctalia.setUpdateInterval(650)
render()
update()
