#!/usr/bin/env python3
"""Lists the recipes of Bloodcast that Oxyglobin can run, for "Recipes" in store/: scripts/recipes.py

Gets the newest https://github.com/ChloeVPin/Bloodcast-extensions, and writes store/recipes/files/catalog.txt. Run it before a release. The
app installs exactly the version in the first line, so what is offered is what was looked through here."""
import pathlib
import re
import subprocess
import tempfile

SOURCE = "https://github.com/ChloeVPin/Bloodcast-extensions"
ROOT = pathlib.Path(__file__).resolve().parent.parent
# What `lacks_in` in store/recipes/book.blood refuses. The app looks again before it installs one.
UNKNOWN = set("run script talk image save into most send attach part input method body header answer-header wallpaper copy-picture copy-secret remind show".split())


def lines(text):
    for line in text.lstrip("\ufeff").splitlines():
        line = line.strip()
        if line.startswith("[data "):
            return
        if line and line[0] not in "#[":
            word, _, said = line.partition(" ")
            yield word, said.strip()


def offer(folder):
    """Its line, or None if Oxyglobin cannot run it."""
    about = list(lines((folder / "about.txt").read_text(errors="replace")))
    recipe = list(lines((folder / "recipe.txt").read_text(errors="replace")))
    if any(word in UNKNOWN or (word == "also" and said.startswith("run ")) for word, said in recipe):
        return None
    hosts = []
    for word, said in about:
        if word == "kind" and said in ("secret", "account"):
            return None
        if word == "needs":
            what, _, where = said.partition(" ")
            if what not in ("internet", "clipboard") or "{" in where or ":" in where:
                return None
            if what == "internet":
                hosts.append(where.strip())
    first = {}
    for word, said in about:
        first.setdefault(word, said)
    if not (folder / "license.txt").exists() or "command" not in first:
        return None
    return "\t".join([folder.name, first.get("version", ""), first["name"], first.get("about", ""), " ".join(hosts)])


with tempfile.TemporaryDirectory() as place:
    subprocess.run(["git", "clone", "--quiet", "--depth", "1", SOURCE, place], check=True)
    version = subprocess.run(["git", "-C", place, "rev-parse", "HEAD"], check=True, capture_output=True, text=True).stdout.strip()
    folders = sorted(path.parent for path in pathlib.Path(place, "extensions").glob("*/recipe.txt"))
    offers = [line for line in map(offer, folders) if line and re.match(r"[a-z0-9-]{1,60}\t", line)]
out = ROOT / "store/recipes/files/catalog.txt"
out.parent.mkdir(exist_ok=True)
out.write_text("\n".join([version, *offers]) + "\n")
print(f"{len(offers)} of {len(folders)} recipes")
