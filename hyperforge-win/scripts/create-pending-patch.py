#!/usr/bin/env python3
"""Create a binary-capable patch of tracked and untracked Git changes."""

from __future__ import annotations

import hashlib
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


def git(root: Path, args: list[str], *, env: dict[str, str] | None = None) -> subprocess.CompletedProcess[bytes]:
    return subprocess.run(
        ["git", *args],
        cwd=root,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )


def main() -> int:
    root_result = subprocess.run(
        ["git", "rev-parse", "--show-toplevel"],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=True,
    )
    root = Path(os.fsdecode(root_result.stdout.strip()))
    output_path = root / "hyperforge-win" / "pending-changes.patch"
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path = output_path.resolve()

    index_result = git(root, ["rev-parse", "--git-path", "index"])
    if index_result.returncode:
        raise RuntimeError(os.fsdecode(index_result.stderr).strip())
    index_path = Path(os.fsdecode(index_result.stdout.strip()))
    if not index_path.is_absolute():
        index_path = root / index_path

    with tempfile.TemporaryDirectory(prefix="hyperforge-patch-") as temp_dir:
        temporary_index = Path(temp_dir) / "index"
        shutil.copyfile(index_path, temporary_index)
        env = os.environ.copy()
        env["GIT_INDEX_FILE"] = str(temporary_index)
        env["GIT_OPTIONAL_LOCKS"] = "0"

        listing = git(root, ["ls-files", "--others", "--exclude-standard", "-z"])
        if listing.returncode:
            raise RuntimeError(os.fsdecode(listing.stderr).strip())
        untracked = [
            path
            for path in os.fsdecode(listing.stdout).split("\0")
            if path and (root / path).resolve() != output_path
        ]
        omitted: list[str] = []

        def add_intent(path: str) -> bool:
            result = git(root, ["add", "-N", "--", path], env=env)
            if result.returncode == 0:
                return True
            git(root, ["update-index", "--force-remove", "--", path], env=env)
            omitted.append(path)
            return False

        for start in range(0, len(untracked), 80):
            batch = untracked[start : start + 80]
            result = git(root, ["add", "-N", "--", *batch], env=env)
            if result.returncode:
                for path in batch:
                    add_intent(path)

        while True:
            diff = git(root, ["diff", "--binary", "HEAD"], env=env)
            if diff.returncode in (0, 1):
                break

            error = os.fsdecode(diff.stderr)
            match = re.search(r'error: open\("([^"]+)"\): Permission denied', error)
            if not match:
                raise RuntimeError(error.strip() or "git diff failed")

            path = match.group(1).replace("\\", "/")
            if path not in omitted:
                omitted.append(path)
            git(root, ["update-index", "--force-remove", "--", path], env=env)

        output_path.write_bytes(diff.stdout)

    digest = hashlib.sha256(output_path.read_bytes()).hexdigest()
    included_count = len(untracked) - len(omitted)
    print(f"Created: {output_path}")
    print(f"Untracked files included: {included_count}")
    print(f"Patch size: {output_path.stat().st_size:,} bytes")
    print(f"SHA-256: {digest}")
    if omitted:
        print("Files omitted (unreadable/locked):")
        for path in omitted:
            print(f"  {path}")

    check = git(root, ["apply", "--check", "--reverse", str(output_path)])
    if check.returncode:
        print("Warning: reverse-apply verification failed:")
        print(os.fsdecode(check.stderr).strip())
        return 1
    print("Reverse-apply verification passed.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        raise SystemExit(f"Error: {error}") from error
