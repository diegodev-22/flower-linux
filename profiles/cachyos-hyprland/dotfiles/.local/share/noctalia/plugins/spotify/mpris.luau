-- Address only Spotify's MPRIS service, including when another player is active.
local spotify = {}
local bus = "org.mpris.MediaPlayer2.spotify"
local path = "/org/mpris/MediaPlayer2"
local player = "org.mpris.MediaPlayer2.Player"

local function property(properties, key)
    local field = properties[key]
    return field and field.data
end

local function text(value)
    return type(value) == "string" and value:gsub("%s+", " ") or ""
end

function spotify.read(callback)
    local requestedAt = noctalia.nowMs()
    return noctalia.runAsync({
        "busctl", "--user", "--auto-start=no", "--json=short", "call",
        bus, path, "org.freedesktop.DBus.Properties", "GetAll", "s", player,
    }, function(result)
        local response = result.exitCode == 0 and noctalia.json.decode(result.stdout)
        local properties = response and response.data and response.data[1] or {}
        local metadata = property(properties, "Metadata") or {}
        local status = property(properties, "PlaybackStatus")
        local artists = property(metadata, "xesam:artist")
        local trackId = property(metadata, "mpris:trackid")
        if trackId == "/org/mpris/MediaPlayer2/TrackList/NoTrack" or trackId == "" then trackId = nil end
        local hasTrack = status ~= nil and status ~= "Stopped" and trackId ~= nil
        local position = tonumber(property(properties, "Position"))
        callback({
            available = status ~= nil,
            playing = hasTrack and status == "Playing",
            title = hasTrack and text(property(metadata, "xesam:title")) or "",
            artist = hasTrack and type(artists) == "table" and text(table.concat(artists, ", ")) or "",
            trackId = hasTrack and trackId or nil,
            artUrl = hasTrack and property(metadata, "mpris:artUrl") or nil,
            duration = hasTrack and math.max(0, (tonumber(property(metadata, "mpris:length")) or 0) / 1000000) or 0,
            elapsed = hasTrack and position and math.max(0, position / 1000000) or nil,
            rate = tonumber(property(properties, "Rate")) or 1,
            requestedAt = requestedAt,
            canSeek = property(properties, "CanSeek") == true,
            canPlay = property(properties, "CanPlay") == true,
            canPause = property(properties, "CanPause") == true,
            canPrevious = property(properties, "CanGoPrevious") == true,
            canNext = property(properties, "CanGoNext") == true,
        })
    end, 600)
end

local function command(method, signature, arguments, callback)
    local args = { "busctl", "--user", "--auto-start=no", "--quiet", "call", bus, path, player, method }
    if signature then
        args[#args + 1] = signature
        for _, value in ipairs(arguments) do args[#args + 1] = value end
    end
    return noctalia.runAsync(args, callback, 1000)
end

function spotify.seek(trackId, seconds, callback)
    return command("SetPosition", "ox", { trackId, tostring(math.floor(seconds * 1000000)) }, callback)
end

function spotify.buttons(playback, width, height, emphasizePlay)
    local function button(glyph, tooltip, method, enabled, variant)
        return ui.button({
            glyph = glyph, glyphSize = 15, width = width, height = height,
            variant = variant or "ghost", contentAlign = "center", tooltip = tooltip, enabled = enabled == true,
            onClick = function() command(method) end,
        })
    end
    local playing = playback.playing
    return ui.row({ gap = 1, height = height, align = "center", justify = "center" }, {
        button("player-skip-back", "Previous track", "Previous", playback.canPrevious),
        button(playing and "player-pause" or "player-play", playing and "Pause" or "Play",
            "PlayPause", (playing and playback.canPause) or (not playing and playback.canPlay),
            emphasizePlay and "primary" or nil),
        button("player-skip-forward", "Next track", "Next", playback.canNext),
    })
end

return spotify
