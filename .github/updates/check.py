#!/usr/bin/env python3
"""Find newer inputs for Peat's existing engine and renderer recipes."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[2]
ARM = "inputs-arm64.json"
INTEL = "inputs.json"
SIKA = "components/sikarugir.json"
# Stay on the macOS and MoltenVK branches. Upstream DXVK targets different drivers.
SHARED = {
    "DXVK-macOS": ("Gcenx/DXVK-macOS", "1.10.x"),
    "d9vk": ("Sikarugir-App/d9vk", "moltenvk-version"),
}
HEADERS = {
    "include/spirv": ("SPIRV-Headers", "KhronosGroup/SPIRV-Headers"),
    "include/vulkan": ("Vulkan-Headers", "KhronosGroup/Vulkan-Headers"),
}
# JSON field, repository, tag prefix, name, patch directory
PROJECTS = {
    "fex": ("fex-source", "FEX-Emu/FEX", "FEX-", "FEX", "fex/patches"),
    "arm64-dxvk": ("dxvk", "doitsujin/dxvk", "v", "DXVK", "renderers-arm64/dxvk"),
    "vkd3d-proton": ("vkd3d-proton", "HansKristian-Work/vkd3d-proton", "v",
                     "VKD3D-Proton", "renderers-arm64/vkd3d-proton"),
    "moltenvk": ("moltenvk", "KhronosGroup/MoltenVK", "v", "MoltenVK", "moltenvk-arm64/moltenvk"),
    "x87sidecar": ("x87sidecar", "athei/x87sidecar", "", "x87sidecar", "x87sidecar/patches"),
}
COMPONENTS = ["crossover", "sikarugir", "wine-arm64", "shared-dxvk", *PROJECTS]


def read(path):
    return json.loads((ROOT / path).read_text())


def store(path, data):
    (ROOT / path).write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def match(pattern, value):
    if re.fullmatch(pattern, value):
        return value
    raise ValueError(f"Unexpected value for {pattern}: {value!r}")


def version(value):
    return tuple(map(int, re.split("[._]", match(r"\d+(?:[._]\d+)*", value))))


def commit(value):
    return match("[0-9a-f]{40}", value)


def api(repo, endpoint):
    return json.loads(subprocess.check_output(["gh", "api", f"repos/{repo}/{endpoint}"]))


def download(url, output=None):
    cmd = ["curl", "-q", "-fsSL", "--retry", "3", "--max-time", "300", "--proto", "=https",
           "--proto-redir", "=https"]
    if output:
        cmd.extend(["-o", str(output)])
    return subprocess.check_output([*cmd, url])


def checksum(file):
    digest = hashlib.sha256()
    with file.open("rb") as src:
        for chunk in iter(lambda: src.read(1048576), b""):
            digest.update(chunk)
    return digest.hexdigest()


def newer(repo, pinned, ref):
    old = commit(pinned)
    new = commit(api(repo, "commits/" + ref)["sha"])
    if old == new:
        return None
    status = api(repo, f"compare/{old}...{new}?per_page=1")["status"]
    if status == "behind":
        return None
    if status != "ahead":
        raise ValueError(f"{repo} history changed. Review {ref} manually.")
    return new


def source_release(component):
    if component == "crossover":
        pin = read(INTEL)["wine"]
        index = download("https://www.codeweavers.com/crossover/source").decode()
        base = "https://media.codeweavers.com/pub/crossover/source/"
        prefix, suffix = "crossover-sources-", ".tar.gz"
        old = pin["url"].removeprefix(base + prefix).removesuffix(suffix)
        pattern = re.escape(base + prefix) + r"(\d+\.\d+\.\d+)" + re.escape(suffix)
    else:
        pin = read(ARM)["wine"]
        old = pin["subdir"].removeprefix("wine-")
        major = version(old)[0]
        base = f"https://dl.winehq.org/wine/source/{major}.x/"
        prefix, suffix = "wine-", ".tar.xz"
        index = download(base).decode()
        pattern = rf'href="wine-({major}\.\d+(?:\.\d+)?)\.tar\.xz"'
    latest = max(re.findall(pattern, index), key=version)
    if version(latest) > version(old):
        return latest, base + prefix + latest + suffix


def sikarugir():
    # Upstream adds WS12 assets to a long-lived tag. Keep the Wine 10 ABI.
    pin = read(SIKA)
    tag = api("Sikarugir-App/Engines", "releases/tags/v1.0")
    if tag["draft"] or tag["prerelease"]:
        raise ValueError("Unexpected Sikarugir release channel")
    assets = {}
    for asset in tag["assets"]:
        m = re.fullmatch(r"WS12WineSikarugir(10\.0(?:_\d+)?)\.tar\.xz", asset["name"])
        if m:
            assets[m[1]] = asset
    latest = max(assets, key=version)
    if version(latest) > version(pin["version"]):
        asset = assets[latest]
        digest = match(r"sha256:[0-9a-f]{64}", asset["digest"]).split(":")[1]
        url = "https://github.com/Sikarugir-App/Engines/releases/download/v1.0/" + asset["name"]
        if asset["browser_download_url"] != url or asset["state"] != "uploaded":
            raise ValueError("Unexpected Sikarugir download")
        return latest, {"version": latest, "url": url, "sha256": digest}


def dxvk():
    rows = (ROOT / "shared-dxvk/sources.tsv").read_text().splitlines()
    pins = {k: (u, h) for k, u, h in (row.split("\t") for row in rows)}
    if list(pins) != [*SHARED, "SPIRV-Headers", "Vulkan-Headers"]:
        raise ValueError("Check DXVK inputs before changing pins")
    changes = {}
    for key, (repo, branch) in SHARED.items():
        new = newer(repo, pins[key][0].split("/")[-1], branch)
        if new:
            changes[key] = (repo, new)
    if not changes:
        return
    revision = "-".join(sha[:12] for _, sha in changes.values())
    if "d9vk" in changes:
        repo, sha = changes["d9vk"]
        tree = api(repo, f"git/trees/{sha}?recursive=1")
        links = {e["path"]: commit(e["sha"]) for e in tree["tree"] if e["type"] == "commit"}
        if tree["truncated"] or links.keys() != HEADERS.keys():
            raise ValueError("Review the D9VK submodules")
        for path, (key, header) in HEADERS.items():
            changes[key] = (header, links[path])
    return revision, (pins, changes)


def discover(component):
    if component in ("crossover", "wine-arm64"):
        return source_release(component)
    if component == "sikarugir":
        return sikarugir()
    if component == "shared-dxvk":
        return dxvk()
    key, repo, prefix, _, _ = PROJECTS[component]
    pin = read(INTEL if component == "x87sidecar" else ARM)[key]
    if pin.get("repo", pin.get("url")).removesuffix(".git") != "https://github.com/" + repo:
        raise ValueError("Repository changed")
    if prefix:
        release = api(repo, "releases/latest")
        if release["prerelease"] or release["draft"]:
            raise ValueError("Expected stable release")
        ref = match(re.escape(prefix) + r"\d+(?:\.\d+)*", release["tag_name"])
    else:
        ref = "master"
    sha = newer(repo, pin["commit"], ref)
    if sha:
        if pin.get("tag") == ref:
            raise ValueError(f"Upstream tag {ref} has moved")
        return (ref if prefix else sha[:12]), sha


def check_patches(archive, patches, *, wine=False, prefix=""):
    """Check only the files the local patches touch. Never run upstream code."""
    needed = set()
    for patch in patches:
        for line in patch.read_bytes().splitlines():
            if line.startswith((b"--- ", b"+++ ")):
                # Some Wine patches have /dev/fd on the old side. Use both
                # headers with the same -p1 path handling as the actual build.
                name = line[4:].split(b"\t")[0].decode()
                if "/" in name and not name.startswith("/"):
                    needed.add(name.partition("/")[2])
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        with tarfile.open(archive, "r|*") as src:
            for item in src:
                name = item.name.removeprefix("./")
                if prefix and not name.startswith(prefix):
                    continue
                name = name[len(prefix):] if prefix else name.partition("/")[2]
                if name not in needed or not item.isfile():
                    continue
                if Path(name).is_absolute() or ".." in Path(name).parts or item.size > 64 << 20:
                    raise ValueError("Unsafe patch input")
                dst = work / name
                dst.parent.mkdir(exist_ok=True, parents=True)
                dst.write_bytes(src.extractfile(item).read())
        for patch in patches:
            command = ["patch", "-p1", "-f", "-i"] if wine else ["git", "apply", "--whitespace=nowarn"]
            p = subprocess.run([*command, str(patch.resolve())],
                               cwd=work, capture_output=True, stdin=subprocess.DEVNULL,
                               env={**os.environ, "GIT_CEILING_DIRECTORIES": str(work.resolve().parent)})
            if p.returncode:
                return f"**Patch review required.** The first patch that did not apply was {patch.name}."
    return f"All {len(patches)} local patches applied to the source files checked."


def series(archive, directory):
    patches = sorted((ROOT / directory).glob("*.patch"))
    if not patches:
        raise ValueError("No patches in " + directory)
    report = check_patches(archive, patches, wine=directory in ("patches", "patches-arm64"),
                           prefix="sources/wine/" if directory == "patches" else "")
    return f"{directory} — {report}"


def archive_url(repo, sha):
    return f"https://codeload.github.com/{repo}/tar.gz/{commit(sha)}"


def project(component, revision, sha, tmp):
    field, repo, prefix, label, directory = PROJECTS[component]
    path = INTEL if component == "x87sidecar" else ARM
    pins = read(path)
    pin = pins[field]
    version_id = revision.removeprefix(prefix)
    title = f"Update {label} to {version_id}"
    url = f"https://github.com/{repo}/commit/{sha}"
    pin["commit"] = commit(sha)
    pin["tag"] = revision if prefix else sha[:7]
    if prefix:
        title += " for the native Wine preview"
        _, separator, details = pin["name"].partition(" (")
        pin["name"] = f"{label} {version_id}" + separator + details
        if field in ("vkd3d-proton", "dxvk", "moltenvk"):
            pin["note"] = f"Source tag {revision}. Check the Peat patches in {directory} before publishing."
    download(archive_url(repo, sha), tmp / "source")
    reports = [series(tmp / "source", directory)]
    if component == "moltenvk":
        upstream = f"https://raw.githubusercontent.com/{repo}/{sha}"
        spirv = commit(download(upstream + "/ExternalRevisions/SPIRV-Cross_repo_revision").decode().strip())
        pins["spirv-cross"].update(commit=spirv, note=f"SPIRV-Cross pinned by MoltenVK {version_id}.")
        download(archive_url("KhronosGroup/SPIRV-Cross", spirv), tmp / "spirv")
        reports.append(series(tmp / "spirv", "moltenvk-arm64/spirv-cross"))
    if component == "vkd3d-proton":
        tree = api(repo, f"git/trees/{sha}?recursive=1")
        link = next(e for e in tree["tree"] if e["type"] == "commit" and e["path"].endswith("/dxil-spirv"))
        download(archive_url("HansKristian-Work/dxil-spirv", link["sha"]), tmp / "dxil")
        reports.append(series(tmp / "dxil", "renderers-arm64/dxil-spirv"))
    store(path, pins)
    return title, url, "\n\n".join(reports)


def shared_dxvk(data, tmp):
    pins, changes = data
    links, reports = [], []
    for key, (repo, sha) in changes.items():
        url = archive_url(repo, sha)
        if url == pins[key][0]:
            continue
        download(url, tmp / key)
        pins[key] = (url, checksum(tmp / key))
        links.append(f"https://github.com/{repo}/commit/{sha}")
        if key in SHARED:
            patch = "d3d10-wine-dxgi.patch" if key == "DXVK-macOS" else "d9vk-mingw.patch"
            reports.append(check_patches(tmp / key, [ROOT / "shared-dxvk" / patch]))
    script = ROOT / "shared-dxvk/build.sh"
    old = script.read_text()
    m = re.search(r"^version=([\d.]+-async-r)(\d+)$", old, re.M)
    if not m:
        raise ValueError("Check shared DXVK version")
    new_version = m[1] + str(int(m[2]) + 1)
    script.write_text(old.replace(m[0], "version=" + new_version))
    (ROOT / "shared-dxvk/sources.tsv").write_text("".join(
        f"{key}\t{url}\t{digest}\n" for key, (url, digest) in pins.items()))
    return f"Update shared DXVK and D9VK to {new_version}", "\n".join(links), "\n\n".join(reports)


def check_wine_components(archive):
    guards = {
        "bin/wineserver": ("wine10-msync", "SERVER_SHA"),
        "lib/wine/x86_64-unix/winemac.so": ("winemac-focus", "MAC_SHA"),
        "lib/wine/x86_64-unix/ntdll.so": ("wine10-msync", "NTDLL_SHA"),
    }
    found = {}
    with tarfile.open(archive, "r|xz") as source:
        for item in source:
            path = item.name.removeprefix("./").removeprefix("wswine.bundle/")
            if path not in guards or not item.isfile():
                continue
            script, key = guards[path]
            text = (ROOT / f"components/Scripts/build-{script}.sh").read_text()
            checksum = re.search(rf"^{key}=([0-9a-f]{{64}})$", text, re.M)[1]
            h = hashlib.sha256()
            with source.extractfile(item) as src:
                for block in iter(lambda: src.read(1048576), b""):
                    h.update(block)
            found[path] = h.hexdigest() == checksum
    if found.keys() != guards.keys():
        raise ValueError("Sikarugir archive layout changed")
    changed = [Path(p).name for p, same in found.items() if not same]
    if changed:
        return "**Port the Wine-specific fixes before merging.** Changed binaries include " + ", ".join(sorted(changed)) + "."
    return "The three patched input binaries match the existing checksums."


def prepare(component, revision, data):
    with tempfile.TemporaryDirectory() as folder:
        tmp = Path(folder)
        if component == "shared-dxvk":
            return shared_dxvk(data, tmp)
        if component in PROJECTS:
            return project(component, revision, data, tmp)
        archive = tmp / "archive"
        if component == "sikarugir":
            download(data["url"], archive)
            if checksum(archive) != data["sha256"]:
                raise ValueError("Sikarugir digest mismatch")
            report = check_wine_components(archive)
            store(SIKA, data)
            return (f"Review Sikarugir {revision} for Wine 10", data["url"],
                    report + " The existing binary guards are intentionally unchanged. "
                    "Keep the current Peat profile until all matching components have been tested.")
        crossover = component == "crossover"
        path = INTEL if crossover else ARM
        pins = read(path)
        download(data, archive)
        title = "CrossOver" if crossover else "Wine for the FEX preview"
        name = f"CrossOver {revision} sources (LGPL)" if crossover else f"Wine {revision} (WineHQ development release)"
        pins["wine"].update(url=data, size=archive.stat().st_size, sha256=checksum(archive), name=name)
        if not crossover:
            pins["wine"]["subdir"] = "wine-" + revision
        report = series(archive, "patches" if crossover else "patches-arm64")
        store(path, pins)
        return f"Update {title} to {revision}", data, report


def scan():
    updates, notes, errors = [], [], []
    for component in COMPONENTS:
        try:
            candidate = discover(component)
            if candidate:
                revision = candidate[0]
                updates.append({"component": component, "revision": revision})
                notes.append(f"- {component} → {revision}")
            else:
                notes.append(f"- {component} is current.")
        except Exception as exc:
            print(f"{component}: {exc}", file=sys.stderr)
            errors.append(component)
            notes.append(f"- {component} could not be checked. See the run log.")
    report = "\n".join(notes) + "\n"
    if "GITHUB_STEP_SUMMARY" in os.environ:
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
            summary.write(report)
    else:
        sys.stderr.write(report)
    print(json.dumps(updates))
    if errors:
        if os.environ.get("GITHUB_ACTIONS") == "true":
            Path(os.environ["RUNNER_TEMP"], "check-failed").touch()
        else:
            sys.exit(1)


if __name__ == "__main__":
    if len(sys.argv) == 1:
        scan()
    elif len(sys.argv) == 3 and sys.argv[1] in COMPONENTS:
        key, expected = sys.argv[1:]
        found = discover(key)
        if not found or found[0] != expected:
            sys.exit("The source changed since discovery. Run the check again.")
        title, origin, report = prepare(key, *found)
        print(f"{title}\n\n{origin}\n\n{report}\n")
        print("Review the source and patch series, then build and test the affected architectures. "
              "This proposal does not publish binaries or change Peat’s catalog.")
    else:
        sys.exit("Usage: check.py [component revision]")
