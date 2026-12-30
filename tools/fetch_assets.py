#!/usr/bin/env python3
"""Download the CC0 assets listed in assets/manifest.json from Poly Haven.

Standard library only. Files already present with the right size are skipped.
"""
import json
import pathlib
import urllib.request
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parent.parent / "assets"
API = "https://api.polyhaven.com"
HEADERS = {"User-Agent": "asset-fetcher/1.0"}
MAPS = {"Diffuse": "diff", "nor_gl": "nor", "arm": "arm"}


def get(url: str) -> bytes:
    with urllib.request.urlopen(urllib.request.Request(url, headers=HEADERS), timeout=120) as r:
        return r.read()


def jobs_for(kind: str, name: str, res: str):
    files = json.loads(get(f"{API}/files/{name}"))
    base = ROOT / kind / name
    if kind == "models":
        entry = files["gltf"][res]["gltf"]
        yield entry["url"], base / f"{name}.gltf", entry["size"]
        for rel, inc in entry["include"].items():
            target = (base / rel).resolve()
            if not target.is_relative_to(base):
                raise ValueError(f"unsafe path in {name}: {rel}")
            yield inc["url"], target, inc["size"]
    else:
        for key, short in MAPS.items():
            entry = files[key][res]["jpg"]
            yield entry["url"], base / f"{name}_{short}.jpg", entry["size"]


def map_jobs(name: str, maps: dict):
    """Single texture maps taken from a model whose mesh is not used."""
    files = json.loads(get(f"{API}/files/{name}"))
    for key, res in maps.items():
        entry = files[key][res]["jpg"]
        yield entry["url"], ROOT / "maps" / f"{name}_{key.lower()}.jpg", entry["size"]


def write_import_stub(path: pathlib.Path) -> None:
    """Preset the Godot import of normal maps (RGTC); Godot fills in the rest."""
    stub = path.with_name(path.name + ".import")
    if "_nor" in path.name and not stub.exists():
        stub.write_text('[remap]\n\nimporter="texture"\n\n[params]\n\n'
                        "compress/mode=2\ncompress/normal_map=1\nmipmaps/generate=true\n")


def fetch(job) -> int:
    url, target, size = job
    if target.exists() and target.stat().st_size == size:
        return 0
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(get(url))
    return size


def main() -> None:
    manifest = json.loads((ROOT / "manifest.json").read_text())
    jobs = [j for kind in ("models", "textures")
            for name, res in manifest[kind].items()
            for j in jobs_for(kind, name, res)]
    jobs += [j for name, maps in manifest["maps"].items() for j in map_jobs(name, maps)]
    with ThreadPoolExecutor(8) as pool:
        done = sum(pool.map(fetch, jobs))
    for _, target, _ in jobs:
        write_import_stub(target)
    print(f"{len(jobs)} files checked, {done / 1e6:.0f} MB downloaded")


if __name__ == "__main__":
    main()
