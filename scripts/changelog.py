#!/usr/bin/env python3
"""Puts the notes of a version into the changelog, in place of those it had.

Usage: changelog.py CHANGELOG.md 1.2.0 2027-01-01 notes.md
"""

import re
import sys
from pathlib import Path

TITLE = "# Changelog"


def with_section(changelog: str, version: str, date: str, notes: str) -> str:
    """The changelog with this version's notes. Versions that are new come first."""
    if not notes.strip():
        raise ValueError(f"There are no notes for {version}.")
    section = f"## {version} ({date})\n\n{notes.strip()}"

    # Each part after the first starts with the heading of a version.
    parts = re.split(r"^(?=## )", changelog or TITLE, flags=re.MULTILINE)
    intro, sections = parts[0].strip(), [part.strip() for part in parts[1:]]
    for index, other in enumerate(sections):
        if other.startswith(f"## {version} "):
            sections[index] = section
            break
    else:
        sections.insert(0, section)
    return "\n\n".join([intro, *sections]) + "\n"


def main() -> None:
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    path, version, date, notes = Path(sys.argv[1]), *sys.argv[2:]
    changelog = path.read_text(encoding="utf-8") if path.exists() else ""
    path.write_text(with_section(changelog, version, date, Path(notes).read_text(encoding="utf-8")), encoding="utf-8")


if __name__ == "__main__":
    main()
