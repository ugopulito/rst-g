#!/usr/bin/env python3
"""Download the CC0 sounds and turn them into seamless mono loops in assets/sounds.

Standard library only (audioop: Python 3.12 or older). Long recordings are only
fetched for the few seconds needed.
"""
import array
import audioop
import io
import json
import pathlib
import urllib.request
import wave
import zipfile

OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "sounds"
RATE = 32000
FADE = 2.5  # seconds of cross-fade between the end and the start of a loop


def get(url: str, limit: int = 0) -> bytes:
    headers = {"User-Agent": "asset-fetcher/1.0"}
    if limit:
        headers["Range"] = f"bytes=0-{limit - 1}"
    with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=60) as r:
        return r.read(limit) if limit else r.read()


def samples(raw: bytes) -> array.array:
    """Mono 16-bit samples of a possibly truncated WAV file."""
    w = wave.open(io.BytesIO(raw))
    width, channels, rate = w.getsampwidth(), w.getnchannels(), w.getframerate()
    data = b""
    while len(chunk := w.readframes(rate)) == rate * width * channels:
        data += audioop.lin2lin(chunk, width, 2) if width == 2 else audioop.lin2lin(audioop.mul(chunk, width, 4.0), width, 2)
    if channels == 2:
        data = audioop.tomono(data, 2, 0.5, 0.5)
    data, _ = audioop.ratecv(data, 2, 1, rate, RATE, None)
    return array.array("h", data)


def loop(s: array.array, peak: float) -> array.array:
    n = int(FADE * RATE)
    out = s[: len(s) - n]
    for i in range(n):
        t = i / n
        out[i] = int(s[i] * t ** 0.5 + s[len(s) - n + i] * (1 - t) ** 0.5) if abs(s[i]) + abs(s[len(s) - n + i]) < 23000 else s[i]
    gain = peak * 32767 / max(1, max(abs(v) for v in out))
    return array.array("h", (int(v * gain) for v in out))


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, item in json.loads((OUT.parent / "manifest.json").read_text())["sounds"].items():
        raw = get(item["url"], item.get("bytes", 0))
        if "members" in item:
            z = zipfile.ZipFile(io.BytesIO(raw))
            for m in item["members"]:
                hit = next(n for n in z.namelist() if pathlib.PurePosixPath(n).name == m)
                (OUT / m).write_bytes(z.read(hit))
        elif item["url"].endswith(".wav") and not item.get("raw"):
            with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
                w.setparams((1, 2, RATE, 0, "NONE", ""))
                w.writeframes(loop(samples(raw), 0.8).tobytes())
        else:
            (OUT / f"{name}{pathlib.PurePosixPath(item['url']).suffix}").write_bytes(raw)
        print(name, "ok")
    # Raw takes for tools/build_ride_sounds.gd, kept out of the project files.
    cache = OUT.parent.parent / ".godot" / "recordings"
    cache.mkdir(parents=True, exist_ok=True)
    for name, item in json.loads((OUT.parent / "manifest.json").read_text())["recordings"].items():
        (cache / f"{name}.mp3").write_bytes(get(item["url"]))
        print(name, "ok")


if __name__ == "__main__":
    main()
