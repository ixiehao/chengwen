#!/usr/bin/env python3
"""Build hash-pinned, CI-only audio tools from upstream sources in RUNNER_TEMP."""
from __future__ import annotations
import hashlib
import os
from pathlib import Path, PurePosixPath
import platform
import shutil
import subprocess
import sys
import tarfile
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from macos.build_support import run_checked, termination_handlers

VERSION = "9.1"
# Release archives and SHA-256 reviewed against the upstream release pages and
# official Homebrew formula metadata. These tools are never bundled or uploaded.
SOURCES = {
    "lame-4.1": ("https://downloads.sourceforge.net/project/lame/lame/4.1/lame-4.1.tar.gz",
                 "9e429838b6f7d222c1c8b13aba22adf51a3dbb5e85ef835a1a9dc3d17967bb11"),
    "ffmpeg-9.1": ("https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz",
                   "1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433"),
}


def extract_source(archive: Path, digest: str, root_name: str, directory: Path) -> Path:
    if archive.stat().st_size > 40 * 1024 * 1024:
        raise RuntimeError("CI source archive exceeds the size limit")
    if hashlib.sha256(archive.read_bytes()).hexdigest() != digest:
        raise RuntimeError("CI source archive SHA-256 mismatch")
    with tarfile.open(archive) as contents:
        members = contents.getmembers()
        names = set()
        for entry in members:
            path = PurePosixPath(entry.name)
            if (path.is_absolute() or ".." in path.parts or not path.parts
                    or path.parts[0] != root_name or path in names
                    or not (entry.isdir() or entry.isfile())
                    or entry.size > 32 * 1024 * 1024):
                raise RuntimeError("Invalid CI source archive member")
            names.add(path)
        if sum(entry.size for entry in members) > 400 * 1024 * 1024:
            raise RuntimeError("CI source archive expands beyond the size limit")
        root = directory / root_name
        root.mkdir(mode=0o700)  # Refuse existing directories, including symlinks.
        for entry in members:
            destination = directory / entry.name
            if entry.isdir():
                destination.mkdir(parents=True, exist_ok=True)
            else:
                destination.parent.mkdir(parents=True, exist_ok=True)
                with contents.extractfile(entry) as source, destination.open("xb") as output:
                    shutil.copyfileobj(source, output)
                destination.chmod(0o755 if entry.mode & 0o111 else 0o644)
    return root


def build_tools(directory: Path, sources: dict[str, Path]) -> Path:
    prefix = directory / "installed"
    jobs = str(min(8, os.cpu_count() or 2))
    log = directory / "build.log"
    with log.open("xb") as output:
        def run(arguments, cwd, timeout):
            run_checked(arguments, cwd=cwd, stdout=output, stderr=subprocess.STDOUT,
                        timeout=timeout)
        run(["./configure", "--prefix=" + str(prefix), "--disable-shared", "--enable-static",
             "--disable-frontend", "--disable-decoder"], sources["lame-4.1"], 120)
        run(["make", "-j" + jobs], sources["lame-4.1"], 600)
        run(["make", "install"], sources["lame-4.1"], 120)
        run(["./configure", "--prefix=" + str(prefix), "--disable-doc", "--disable-ffplay",
             "--disable-debug", "--disable-autodetect", "--disable-x86asm", "--enable-libmp3lame",
             "--extra-cflags=-I" + str(prefix / "include"),
             "--extra-ldflags=-L" + str(prefix / "lib")], sources["ffmpeg-9.1"], 120)
        run(["make", "-j" + jobs], sources["ffmpeg-9.1"], 900)
        run(["make", "install"], sources["ffmpeg-9.1"], 120)
    for tool in ("ffmpeg", "ffprobe"):
        result = run_checked([str(prefix / "bin" / tool), "-version"],
                                capture_output=True, text=True, timeout=10)
        if not result.stdout.startswith(tool + " version " + VERSION + " "):
            raise RuntimeError("Unexpected CI tool version")
    return prefix / "bin"


def main():
    if platform.system() != "Darwin":
        raise RuntimeError("The CI audio source build requires macOS")
    directory = Path(tempfile.mkdtemp(prefix="chengwen-media-", dir=os.environ["RUNNER_TEMP"]))
    try:
        sources = {}
        for name, (url, digest) in SOURCES.items():
            archive = directory / Path(url).name
            run_checked(["curl", "--fail", "--location", "--connect-timeout", "20",
                            "--max-time", "120", "--silent", "--show-error",
                            "--output", str(archive), url], timeout=130)
            sources[name] = extract_source(archive, digest, name, directory)
            archive.unlink()
        print("Verified upstream source archives; building isolated audio tools.", flush=True)
        binaries = build_tools(directory, sources)
        with Path(os.environ["GITHUB_PATH"]).open("a") as output:
            output.write(str(binaries) + "\n")
        print("Pinned upstream-source CI audio tools ready: " + VERSION)
    except BaseException:
        # Full build output remains only in the runner's controlled temporary path.
        print("::error::CI audio source preparation failed; no validation tests were run.")
        raise SystemExit(1) from None


if __name__ == "__main__":
    with termination_handlers():
        main()
