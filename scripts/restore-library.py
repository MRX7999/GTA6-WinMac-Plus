#!/usr/bin/env python3
"""Build a fresh, offline Items folder from the 20 known community ZIPs.

Only data matching both the archive hash and a catalogued pair is accepted.
Never extract paths supplied by an archive or write to a game profile.
"""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import stat
import tempfile
import zipfile


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "save-editor"
BUILD = ROOT / "build"
OUTPUT = BUILD / "SaveLibrary"
MAX_ZIP = 32 * 1024 * 1024
PAIR = re.compile(r"(?:^|/)SARC([0-9]{4})~[0-9a-f]{16}/v([1-9][0-9]*)/([01])$")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def archives(folder, sources):
    found = {}
    for file in sorted(folder.iterdir()):
        if (file.suffix.lower() != ".zip" or file.is_symlink()
                or not file.is_file() or file.stat().st_size > MAX_ZIP):
            continue
        key = digest(file.read_bytes())
        if key in sources:
            found.setdefault(key, file)
    missing = sorted(src["ref"] for key, src in sources.items() if key not in found)
    require(not missing, "Missing or changed archive(s), see Sources.json: " + ", ".join(missing))
    return found


def pairs(file, key, rows):
    blob = file.read_bytes()
    require(len(blob) <= MAX_ZIP and digest(blob) == key, "Archive changed while reading")
    with zipfile.ZipFile(io.BytesIO(blob)) as z:
        files = z.infolist()
        require(0 < len(files) < 4096 and sum(i.file_size for i in files) < 160 * 1024**2,
                "Unexpected ZIP size")
        table = {}
        for info in files:
            name = info.filename.replace("\\", "/")
            require(not name.startswith("/") and not re.match(r"^\w:", name)
                    and ".." not in name.split("/") and not (info.flag_bits & 1)
                    and stat.S_IFMT(info.external_attr >> 16) in (0, stat.S_IFDIR, stat.S_IFREG),
                    "Unsupported ZIP entry")
            m = PAIR.search(name)
            if not m:
                continue
            coord = tuple(map(int, m.groups()))
            require(coord not in table and info.file_size <= 8 * 1024**2, "Ambiguous save entry")
            table[coord] = info
        for row in rows:
            coord = row["slot"], row["version"]
            info = [table[coord + (n,)] for n in (0, 1)]
            info.sort(key=lambda entry: entry.file_size, reverse=True)
            require(100_000 <= row["bytes"] <= 8 * 1024**2
                    and [x.file_size for x in info] == [row["bytes"], 296], "Bad pair size")
            data, header = map(z.read, info)
            require(data[:4] == b"ASAV" and digest(data) == row["id"]
                    and digest(header) == row["header"], "Catalog mismatch for " + row["ref"])
            yield row["id"], data, header


def restore(folder, check):
    sources = json.loads((SOURCE / "Sources.json").read_text(encoding="utf-8"))
    catalog = json.loads((SOURCE / "Catalog.json").read_text(encoding="utf-8"))
    by_sha = {s["sha"]: s for s in sources}
    require(len(by_sha) == len(sources) == 20 and len(catalog) == 133
            and len({row["id"] for row in catalog}) == len(catalog)
            and {row["sha"] for row in catalog} == set(by_sha)
            and all(row["ref"] == by_sha[row["sha"]]["ref"] for row in catalog),
            "Unexpected catalog or archive index")
    found = archives(folder, by_sha)
    stage = None
    if not check:
        require(not BUILD.is_symlink() and not OUTPUT.is_symlink() and not OUTPUT.exists(),
                "Refusing to overwrite build/SaveLibrary or follow a link")
        BUILD.mkdir(exist_ok=True)
        stage = Path(tempfile.mkdtemp(prefix=".library-", dir=BUILD))
    count = 0
    try:
        for key, file in found.items():
            rows = [row for row in catalog if row["sha"] == key]
            for identity, data, header in pairs(file, key, rows):
                if stage:
                    item = stage / "Items" / identity
                    item.mkdir(parents=True)
                    (item / "0").write_bytes(data)
                    (item / "1").write_bytes(header)
                count += 1
        require(count == len(catalog), "Incomplete output")
        if stage:
            OUTPUT.mkdir()
            (stage / "Items").rename(OUTPUT / "Items")
            print("Created build/SaveLibrary/Items only. The active library was not touched.")
    finally:
        if stage:
            shutil.rmtree(stage)
    print(f"OK: {len(found)} archives, {count} verified data/header pairs.")


if __name__ == "__main__":
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="local directory containing the original ZIPs")
    parser.add_argument("--check", action="store_true", help="validate only, write nothing")
    args = parser.parse_args()
    try:
        restore(args.folder, args.check)
    except (OSError, ValueError, KeyError, zipfile.BadZipFile) as exc:
        parser.exit(1, f"Stopped: {exc}\n")
