#!/usr/bin/env python3
"""Writes RELEASE-NOTES.md: one version's section of CHANGELOG.md, headed "# Changelog" like the GitHub releases.

.pkgmeta's manual-changelog points at RELEASE-NOTES.md, so CurseForge shows only the released version's notes instead
of the whole history; the same file is the GitHub release's notes. Run it for the release commit (the packager reads
the file at the tag, so it has to be committed). It is left out of .pkgmeta's ignore list on purpose: a packager may
read the changelog from the packaged files, and a small notes file in the zip does no harm.

Usage: tools/release_notes.py [version]   (the newest version in CHANGELOG.md when left out)
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHANGELOG = ROOT / "CHANGELOG.md"
OUT = ROOT / "RELEASE-NOTES.md"


def main():
    text = CHANGELOG.read_text(encoding="utf-8")
    versions = re.findall(r"^## (\S+)\s*$", text, re.M)
    if not versions:
        sys.exit("CHANGELOG.md has no ## version headings")
    version = sys.argv[1] if len(sys.argv) > 1 else versions[0]
    m = re.search(r"^## " + re.escape(version) + r"\s*$(.*?)(?=^## |\Z)", text, re.M | re.S)
    if not m:
        sys.exit(f"CHANGELOG.md has no ## {version} section")
    OUT.write_text(f"# Changelog\n## {version}\n{m.group(1).rstrip()}\n", encoding="utf-8")
    print(f"{OUT.name}: {version}")


if __name__ == "__main__":
    main()
