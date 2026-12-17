"""Export only tracked sources, with the submodule's files at their build paths."""
from pathlib import Path
import subprocess
import sys
import zipfile


def tracked(directory):
    data = subprocess.check_output(["git", "-C", str(directory), "ls-files", "-z"])
    return [directory / name.decode() for name in data.split(b"\0") if name]


def bundle(destination):
    root = Path("LiveContainer-Home")
    files = [p for p in tracked(Path(".")) if p != Path("litehook")]
    files += tracked(Path("litehook"))
    if Path("litehook/src/litehook.c") not in files or Path("LICENSE") not in files:
        raise RuntimeError("Source checkout is incomplete")
    with zipfile.ZipFile(destination, "x", compression=zipfile.ZIP_DEFLATED) as out:
        for path in sorted(files):
            if path.is_symlink() or not path.is_file():
                raise RuntimeError(f"Unexpected source entry {path}")
            out.write(path, root / path)
    with zipfile.ZipFile(destination) as out:
        if out.testzip() is not None:
            raise RuntimeError("Source archive CRC check failed")


if __name__ == "__main__":
    bundle(Path(sys.argv[1]))
