#!/usr/bin/env python3
"""Prepare hash-pinned, CI-only Intel media tools in RUNNER_TEMP."""
from __future__ import annotations
import hashlib
import io
import os
from pathlib import Path
import platform
import shutil
import stat
import subprocess
import tempfile
import zipfile

VERSION = "9.1"
# Publisher: https://evermeet.cx/ffmpeg/ (linked by ffmpeg.org/download.html).
# Initial archives verified with fingerprint 20F6EA3E0CFD6B4C53447A73476C4B611A660874.
TOOLS = {
    "ffmpeg": "9962f7b3c01af9ac89673c91df9ef998343a280ac0857c295e2d2a301820598a",
    "ffprobe": "fe81b028c213d6387a5c6b315692b3ceddcd31eb6dae55bbcae257a862573918"
}


def install_archive(archive: Path, digest: str, tool: str, directory: Path) -> Path:
    if archive.stat().st_size > 40 * 1024 * 1024:
        raise RuntimeError("CI tool archive exceeds the size limit")
    data = archive.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        raise RuntimeError("CI tool archive SHA-256 mismatch")
    with zipfile.ZipFile(io.BytesIO(data)) as contents:
        if contents.namelist() != [tool]:
            raise RuntimeError("Unexpected CI tool archive members")
        entry = contents.getinfo(tool)
        kind = stat.S_IFMT(entry.external_attr >> 16)
        if kind not in (0, stat.S_IFREG) or entry.file_size > 100 * 1024 * 1024:
            raise RuntimeError("Invalid CI tool archive member")
        payload = contents.read(entry)
    destination = directory / tool
    with destination.open("xb") as output:
        output.write(payload)
    destination.chmod(0o755)
    return destination


def main():
    if platform.system() != "Darwin" or platform.machine() != "x86_64":
        raise RuntimeError("The pinned CI tools require Intel macOS")
    if set(TOOLS) != {"ffmpeg", "ffprobe"}:
        raise RuntimeError("Incomplete CI tool pins")
    runner_temp, github_path = os.environ["RUNNER_TEMP"], Path(os.environ["GITHUB_PATH"])
    directory = Path(tempfile.mkdtemp(prefix="chengwen-media-", dir=runner_temp))
    try:
        for tool, digest in TOOLS.items():
            archive = directory / (tool + ".zip")
            subprocess.run(["curl", "--fail", "--location", "--retry", "2", "--max-time", "300",
                            "--silent", "--show-error", "--output", str(archive),
                            "https://evermeet.cx/ffmpeg/" + tool + "-" + VERSION + ".zip"],
                           check=True, timeout=950)
            install_archive(archive, digest, tool, directory)
            archive.unlink()
        for tool in TOOLS:
            result = subprocess.run([str(directory / tool), "-version"], check=True,
                                    capture_output=True, text=True, timeout=10)
            if not result.stdout.startswith(tool + " version " + VERSION + "-tessus "):
                raise RuntimeError("Unexpected CI tool version")
        with github_path.open("a") as output:
            output.write(str(directory) + "\n")
        print("Pinned CI audio tools ready: " + VERSION)
    except BaseException:
        shutil.rmtree(directory)
        raise


if __name__ == "__main__":
    main()
