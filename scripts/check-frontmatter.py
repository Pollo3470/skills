#!/usr/bin/env python3
"""Fail when a skills/<name>/SKILL.md lacks frontmatter, `name`, or `description`,
or when `name` differs from its directory. The skills CLI skips such skills silently."""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent.parent / "skills"
errors = []
skill_files = sorted(root.glob("*/SKILL.md"))
if not skill_files:
    errors.append(f"no skills found under {root}")
for path in skill_files:
    text = path.read_text(encoding="utf-8")
    match = re.match(r"---\n(.*?)\n---\n", text, re.S)
    if not match:
        errors.append(f"{path}: missing frontmatter")
        continue
    fields = dict(
        line.split(":", 1) for line in match.group(1).splitlines() if re.match(r"^[a-z-]+:", line)
    )
    fields = {k.strip(): v.strip() for k, v in fields.items()}
    for key in ("name", "description"):
        if not fields.get(key):
            errors.append(f"{path}: missing `{key}`")
    if fields.get("name") and fields["name"] != path.parent.name:
        errors.append(f"{path}: name `{fields['name']}` != directory `{path.parent.name}`")
for error in errors:
    print(f"FAIL: {error}", file=sys.stderr)
if errors:
    sys.exit(1)
print(f"ok: {len(skill_files)} skills")
