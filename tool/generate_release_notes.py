#!/usr/bin/env python3
"""Generate GitHub Release notes for Yukari stable and canary releases."""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

FRONTMATTER_RE = re.compile(r"\A---\r?\n[\s\S]*?\r?\n---\r?\n?")
SHORTCODE_PREFIX_RE = re.compile(r"^(?::[a-z0-9_+-]+:\s*)+", re.IGNORECASE)
CONVENTIONAL_RE = re.compile(r"^([a-zA-Z]+)(?:\(([^)]+)\))?(!)?:\s*(.+)$")
ZERO_SHA_RE = re.compile(r"^0+$")
IGNORED_NON_RELEASE_TAGS_RE = re.compile(r"^(?:canary-|natives$|flutter-linux-engine$)")

SECTIONS = [
    ("feat", "✨ Features"),
    ("fix", "🐛 Fixes"),
    ("improve", "🛠️ Performance & Refactors"),
    ("other", "🔧 Other changes"),
]


def strip_frontmatter(raw: str) -> str:
    normalized = raw.replace("\r\n", "\n").replace("\r", "\n")
    return FRONTMATTER_RE.sub("", normalized, count=1).strip()


def warn(message: str) -> None:
    if os.environ.get("GITHUB_ACTIONS") == "true":
        print(f"::warning::{message}", file=sys.stderr)
    else:
        print(f"warning: {message}", file=sys.stderr)


def strip_leading_emoji(subject: str) -> str:
    cleaned = SHORTCODE_PREFIX_RE.sub("", subject.strip()).strip()
    # Also strip common unicode emoji / variation selectors before the type token.
    i = 0
    while i < len(cleaned):
        ch = cleaned[i]
        code = ord(ch)
        if ch.isspace() or code in (0xFE0F, 0x200D) or code >= 0x2000:
            i += 1
            continue
        break
    return cleaned[i:].strip()


def classify_commit(subject: str) -> tuple[str, str]:
    stripped = strip_leading_emoji(subject)
    match = CONVENTIONAL_RE.match(stripped)
    if not match:
        return "other", stripped or subject.strip()
    commit_type, scope, breaking, text = match.groups()
    ctype = commit_type.lower()
    prefix = f"**{scope}**: " if scope else ""
    if breaking:
        prefix = f"**[BREAKING]** {prefix}"
    formatted = f"{prefix}{text.strip()}"
    if ctype == "feat":
        return "feat", formatted
    if ctype == "fix":
        return "fix", formatted
    if ctype in ("perf", "refactor"):
        return "improve", formatted
    return "other", f"{ctype}: {formatted}"


def render_canary_notes(
    commits: list[tuple[str, str]],
    repo: str,
    base_ref: str | None,
    head_ref: str | None,
) -> str:
    lines: list[str] = [
        "> Automated canary build generated from recent commits. "
        "> Canary build can be very unstable and may contain breaking changes,",
        "> Be cautious before downloading.",
        "",
    ]
    grouped: dict[str, list[str]] = {key: [] for key, _ in SECTIONS}
    for sha, subject in commits:
        cleaned_subject = subject.strip()
        if not cleaned_subject:
            continue
        short_sha = sha[:7]
        bucket, formatted = classify_commit(cleaned_subject)
        commit_link = (
            f"[`{short_sha}`](https://github.com/{repo}/commit/{sha})"
            if repo and sha
            else f"`{short_sha}`"
        )
        grouped[bucket].append(f"* {formatted} ({commit_link})")

    has_any = False
    for key, heading in SECTIONS:
        entries = grouped[key]
        if not entries:
            continue
        has_any = True
        if key == "other":
            lines.append("<details>")
            lines.append(f"<summary>{heading} ({len(entries)})</summary>")
            lines.append("")
            lines.extend(entries)
            lines.append("")
            lines.append("</details>")
            lines.append("")
        else:
            lines.append(f"## {heading}")
            lines.append("")
            lines.extend(entries)
            lines.append("")

    if not has_any:
        lines.append("No new commits since the previous build.")
        lines.append("")

    if repo and base_ref and head_ref:
        lines.append(
            f"**Full changelog**: https://github.com/{repo}/compare/{base_ref}...{head_ref}"
        )

    return "\n".join(lines).strip() + "\n"


def generate_stable_notes(version: str, changelogs_dir: Path) -> str:
    if not re.match(r"^[0-9A-Za-z][0-9A-Za-z._-]*$", version) or ".." in version:
        warn(f"Skipping release notes for unsafe version segment: {version}")
        return ""
    version_dir = changelogs_dir / version
    en_file = version_dir / "en.md"
    zh_file = version_dir / "zh.md"
    if not zh_file.is_file():
        warn(f"Missing Chinese changelog: {zh_file}")
    if not en_file.is_file():
        warn(f"Missing English changelog: {en_file}; keeping existing GitHub Release body")
        return ""
    return strip_frontmatter(en_file.read_text(encoding="utf-8")) + "\n"


def read_git_commits(base_ref: str | None, head_ref: str) -> list[tuple[str, str]]:
    args = ["git", "log", "--no-merges", "--format=%H\x1f%s"]
    if base_ref and not ZERO_SHA_RE.match(base_ref):
        args.append(f"{base_ref}..{head_ref}")
    else:
        args.extend(["-n", "30", head_ref])
    result = subprocess.run(args, check=True, capture_output=True, text=True)
    commits: list[tuple[str, str]] = []
    for line in result.stdout.splitlines():
        if "\x1f" not in line:
            continue
        sha, subject = line.split("\x1f", 1)
        commits.append((sha.strip(), subject.strip()))
    return commits


def resolve_canary_base(repo: str, release_tag: str) -> str | None:
    base: str | None = None
    try:
        res = subprocess.run(
            ["gh", "api", f"repos/{repo}/releases?per_page=30"],
            capture_output=True,
            text=True,
            check=True,
        )
        releases = json.loads(res.stdout)
        if isinstance(releases, list):
            for rel in releases:
                tag = rel.get("tag_name", "")
                if (
                    not rel.get("draft")
                    and rel.get("prerelease")
                    and tag.startswith("canary-")
                    and tag != release_tag
                ):
                    base = tag
                    break
    except (subprocess.SubprocessError, OSError, json.JSONDecodeError):
        pass

    if not base:
        try:
            res = subprocess.run(
                ["git", "tag", "--sort=-creatordate"],
                capture_output=True,
                text=True,
                check=True,
            )
            for tag in res.stdout.splitlines():
                tag = tag.strip()
                if tag and not IGNORED_NON_RELEASE_TAGS_RE.match(tag):
                    base = tag
                    break
        except (subprocess.SubprocessError, OSError):
            return None

    if not base:
        return None
    check = subprocess.run(["git", "cat-file", "-e", f"{base}^{{commit}}"], capture_output=True)
    return base if check.returncode == 0 else None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=["stable", "canary"], required=True)
    parser.add_argument("--version", default="")
    parser.add_argument("--changelogs-dir", default="changelogs")
    parser.add_argument("--base", default="")
    parser.add_argument("--release-tag", default="")
    parser.add_argument("--head", default="HEAD")
    parser.add_argument("--repo", default="SimonShiki/yukari")
    parser.add_argument("--output", required=True)
    args = parser.parse_args(argv)

    if args.mode == "stable":
        notes = generate_stable_notes(args.version, Path(args.changelogs_dir))
    else:
        base_ref = args.base.strip() or None
        if not base_ref and args.release_tag.strip():
            base_ref = resolve_canary_base(args.repo, args.release_tag.strip())
        commits = read_git_commits(base_ref, args.head)
        notes = render_canary_notes(commits, args.repo, base_ref, args.head)

    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(notes, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
