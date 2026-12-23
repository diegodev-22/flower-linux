"""Stream a live amplitude envelope from Spotify's PipeWire output."""

from array import array
from collections import deque
import json
import math
import os
import select
import subprocess
import sys
import time


def playing():
    result = subprocess.run(
        ["busctl", "--user", "--auto-start=no", "get-property",
         "org.mpris.MediaPlayer2.spotify", "/org/mpris/MediaPlayer2",
         "org.mpris.MediaPlayer2.Player", "PlaybackStatus"],
        capture_output=True, timeout=1,
    )
    return result.returncode == 0 and result.stdout.strip() == b's "Playing"'


def spotify_serial():
    objects = json.loads(subprocess.check_output(["pw-dump"], timeout=2))
    matches = []
    for entry in objects:
        props = entry.get("info", {}).get("props", {})
        if (entry["type"] == "PipeWire:Interface:Node"
                and props.get("media.class") == "Stream/Output/Audio"
                and props.get("application.name") == "Spotify"
                and props.get("node.name") == "spotify"):
            matches.append(props["object.serial"])
    # Fail closed if the stream is ambiguous. The serial is not a reusable node ID.
    return str(matches[0]) if len(matches) == 1 else None


def capture(serial):
    options = (
        "{node.name=flowerarch_spotify_waveform node.passive=true "
        "node.dont-fallback=true node.dont-reconnect=true stream.capture.sink=true}"
    )
    recorder = subprocess.Popen(
        ["pw-record", "--raw", "--rate", "16000", "--channels", "2", "--format", "s16",
         "--latency", "40ms", "--target", serial, "-P", options, "-"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
    )
    try:
        # Keep nine consecutive 25 ms stereo measurements; emit two new bins at a time.
        samples_per_bin = 400 * 2
        frame_size = 2 * samples_per_bin * 2
        levels = deque(maxlen=9)
        chunk = bytearray()
        last_audio = time.monotonic()
        next_check = last_audio + 1
        while recorder.poll() is None:
            now = time.monotonic()
            if now >= next_check:
                if not playing():
                    return
                next_check = now + 1
            if select.select([recorder.stdout], [], [], 0.25)[0]:
                data = os.read(recorder.stdout.fileno(), frame_size - len(chunk))
                if not data:
                    return
                last_audio = now
                chunk.extend(data)
                if len(chunk) == frame_size:
                    samples = array("h", chunk)
                    for start in range(0, len(samples), samples_per_bin):
                        block = samples[start:start + samples_per_bin]
                        rms = math.sqrt(sum(value * value for value in block) / len(block)) / 32768
                        levels.append(round(rms ** 0.65, 3))
                    if len(levels) == levels.maxlen:
                        print(json.dumps(list(levels)), flush=True)
                    chunk.clear()
            elif now - last_audio > 2:
                return
    finally:
        if recorder.poll() is None:
            recorder.kill()
        recorder.wait()
        recorder.stdout.close()


if __name__ == "__main__":
    while True:
        try:
            if playing():
                serial = spotify_serial()
                if serial:
                    capture(serial)
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            print(f"Spotify waveform: {error}", file=sys.stderr)
        print("[]", flush=True)
        time.sleep(1)
