"""Fetch just the SFZ instruments and WAV takes the music uses."""

import hashlib
import json
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import quote

import chamber

REVISIONS = {
    "VSCO-2-CE": "6dd651d55dde97fd4028699be9d4481f26917891",
    "VCSL": "dfcf4a4918771eee884b96ad4493de82ef84daf6",
}


def download(url: str) -> bytes:
    return subprocess.check_output(["curl", "-fsSL", "--retry", "3", "--max-time", "90", url])


def index(root: Path, repo: str) -> dict[str, str]:
    """Cache the upstream blob IDs so a repeat setup also works offline."""
    revision = REVISIONS[repo]
    path = root / f"{repo}-{revision}.json"
    if not path.exists():
        url = f"https://api.github.com/repos/sgossner/{repo}/git/trees/{revision}?recursive=1"
        tree = json.loads(download(url))
        if tree["truncated"]:
            raise RuntimeError(f"Incomplete file list for {repo}")
        entries = {f["path"]: f["sha"] for f in tree["tree"] if f["type"] == "blob"}
        path.write_text(json.dumps(entries))
    return json.loads(path.read_text())


def blob_id(data: bytes) -> str:
    # Git includes the object type and byte count in the blob ID.
    return hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()


def samples(patch: Path) -> set[Path]:
    # VSCO puts a Windows-style default_path before the regions.
    # VCSL includes the subdirectory in each sample field.
    text = patch.read_text(encoding="utf-8-sig").replace("\\", "/")
    prefix = re.search(r"^default_path=(.+)$", text, re.MULTILINE)
    base = patch.parent / prefix[1].strip() if prefix else patch.parent
    files = {base / name.strip() for name in re.findall(r"^sample=(.+)$", text, re.MULTILINE)}
    if not files:
        raise ValueError(f"No samples listed in {patch}")
    return files


def install(root: Path) -> None:
    root.mkdir(exist_ok=True, parents=True)
    entries = {repo: index(root, repo) for repo in REVISIONS}

    def fetch(path: Path) -> None:
        relative = path.relative_to(root)
        repo = relative.parts[0]
        name = relative.relative_to(repo).as_posix()
        expected = entries[repo][name]
        if path.exists() and blob_id(path.read_bytes()) == expected:
            return
        url = f"https://raw.githubusercontent.com/sgossner/{repo}/{REVISIONS[repo]}/{quote(name)}"
        data = download(url)
        if blob_id(data) != expected:
            raise ValueError(f"Sample verification failed for {relative}")
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
            tmp.write(data)
        Path(tmp.name).replace(path)

    names = set(chamber.DEFAULTS.values())
    for overrides in chamber.INSTRUMENTS.values():
        names.update(overrides.values())
    patches = [chamber.patch_path(root, name) for name in sorted(names)]
    with ThreadPoolExecutor(8) as pool:
        list(pool.map(fetch, patches + [root / "VSCO-2-CE/LICENSE", root / "VCSL/README.md"]))
        takes = set().union(*(samples(patch) for patch in patches))
        list(pool.map(fetch, sorted(takes)))
    # Three plucked string patches choose takes at random. Alternate
    # their two groups so a rebuild keeps the same attacks at the loop.
    for name in names:
        patch = chamber.patch_path(root, name)
        target = chamber.playback_path(root, name)
        if target != patch:
            text = patch.read_text()
            text = text.replace("lorand=0.0 hirand=0.5", "seq_length=2 seq_position=1")
            text = text.replace("lorand=0.5 hirand=1.0", "seq_length=2 seq_position=2")
            target.write_text(text)
    print(f"Verified {len(patches)} SFZ instruments and {len(takes)} recordings in {root}")


if __name__ == "__main__":
    install(Path(sys.argv[1]))
