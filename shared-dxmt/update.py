#!/usr/bin/env python3
"""Refresh the renderer and both gitlinks together. Only release tags can become stable pins."""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
REPO = "3Shain/dxmt"
HEADERS = {
    "external/nvapi": ("nvapi", "NVIDIA/nvapi"),
    "include/native/directx": ("directx", "misyltoad/mingw-directx-headers"),
}


def github(endpoint):
    return json.loads(subprocess.check_output(["gh", "api", f"repos/{REPO}/{endpoint}"]))


def commit(value):
    if not re.fullmatch(r"[a-f0-9]{40}", value):
        raise ValueError(f"Expected a full Git commit, got {value!r}")
    return value


def release_number(tag):
    if not re.fullmatch(r"v[0-9]+\.[0-9]+(?:\.[0-9]+)?", tag):
        raise ValueError(f"Unexpected release tag {tag!r}")
    return tuple(map(int, tag[1:].split(".")))


def header_pins(sha):
    tree = github(f"git/trees/{sha}?recursive=1")
    links = {e["path"]: e["sha"] for e in tree["tree"] if e["type"] == "commit"}
    if tree["truncated"] or links.keys() != HEADERS.keys():
        raise ValueError("DXMT submodules changed. Review upstream before updating the recipe.")
    return {key: (repo, commit(links[path])) for path, (key, repo) in HEADERS.items()}


def digest(url):
    data = subprocess.check_output([
        "curl", "-q", "-fsSL", "--retry", "3", "--proto", "=https", "--proto-redir", "=https", url,
    ])
    return hashlib.sha256(data).hexdigest()


def refresh(ref, root=ROOT):
    version_file = root / "version"
    sources = root / "sources.tsv"
    old_version = version_file.read_text().strip()
    if not re.fullmatch(r"[0-9.]+-r[1-9][0-9]*", old_version):
        raise ValueError("Start from a stable recipe")
    tag = "v" + old_version.split("-")[0]
    rows = [line.split("\t") for line in sources.read_text().splitlines()]
    if [r[0] for r in rows] != ["dxmt", "nvapi", "directx", "llvm", "llvm-darwin", "wine"]:
        raise ValueError("Unexpected source list")
    pinned = commit(rows[0][1].split("/")[-1])

    if ref == "release":
        latest = github("releases/latest")
        new_tag = latest["tag_name"]
        if latest["draft"] or latest["prerelease"] or release_number(new_tag) < release_number(tag):
            raise ValueError("Expected a stable, non-older release")
        sha = commit(github(f"commits/{new_tag}")["sha"])
        if tag == new_tag:
            if sha != pinned:
                raise ValueError(f"{tag} has moved. Review the change manually.")
            return old_version
        version = new_tag[1:] + "-r1"
    else:
        sha = commit(github("commits/main")["sha"] if ref == "main" else ref)
        version = f"{old_version}-dev-{sha[:12]}"

    pins = {"dxmt": (REPO, sha), **header_pins(sha)}
    for row in rows:
        key = row[0]
        if key in pins:
            repo, rev = pins[key]
            url = f"https://codeload.github.com/{repo}/tar.gz/{rev}"
            if url != row[1]:
                row[1:] = [url, digest(url)]
    sources.write_text("".join("\t".join(row) + "\n" for row in rows))
    version_file.write_text(version + "\n")
    return version


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: update.py release|main|<full commit>")
    print(refresh(sys.argv[1]))
