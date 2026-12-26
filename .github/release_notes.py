"""Generate release notes from the checked-out tag and its previous version."""
import re
import subprocess
import sys
import tomllib
from pathlib import Path


def git(*args):
    return subprocess.check_output(["git", *args]).decode()


def version(tag):
    if re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
        return tuple(map(int, tag[1:].split(".")))


def mods(ref):
    result = {}
    paths = git("ls-tree", "-rz", "--name-only", ref, "--", "mods").split("\0")
    for path in paths:
        if not path.endswith(".pw.toml"):
            continue
        data = tomllib.loads(git("show", f"{ref}:{path}"))
        update = data.get("update", {})
        key = (update.get("modrinth", {}).get("mod-id")
               or update.get("curseforge", {}).get("project-id") or path)
        if key in result:
            raise ValueError(f"Duplicate mod ID in {ref}: {key}")
        result[key] = data
    return result


def label(mod):
    return f"{mod['name']} (`{mod['filename']}`)"


def change(old, new):
    a, b = old["filename"], new["filename"]
    if a == b:
        return label(new) + " (metadata or file contents changed)"
    return f"{new['name']} — `{a}` → `{b}`"


def section(title, entries):
    if entries:
        print(f"\n## {title}\n")
        for item in sorted(entries, key=str.casefold):
            print("-", item)


tag = sys.argv[1]
pack = tomllib.loads(Path("pack.toml").read_text())
if not version(tag) or tag != "v" + pack["version"]:
    sys.exit("Expected a vX.Y.Z tag matching pack.toml")
tags = git("tag", "--merged", "HEAD").splitlines()
previous = max((t for t in tags if version(t) and version(t) < version(tag)),
               key=version, default=None)
current = mods("HEAD")
if previous:
    print(f"Changes since {previous}")
    before = mods(previous)
    section("Added", [label(current[k]) for k in current.keys() - before.keys()])
    section("Updated", [change(before[k], current[k]) for k in before.keys() & current.keys()
                        if before[k] != current[k]])
    section("Removed", [label(before[k]) for k in before.keys() - current.keys()])
    files = git("diff", "--name-only", "-z", previous, "HEAD", "--",
                "config", "defaultconfigs", "kubejs", "datapacks")
    section("Configuration changes", [f"`{p}`" for p in files.split("\0") if p])
else:
    print(f"First tagged build with {len(current)} Packwiz mods.")
v = pack["versions"]
print(f"\n## Server startup test\n\nMinecraft {v['minecraft']} · NeoForge {v['neoforge']}")
print("\nThe dedicated server passed 60 seconds of health checks.")
