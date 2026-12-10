from __future__ import annotations

import argparse
from pathlib import Path
import zipfile


def create_archive(source: Path, destination: Path) -> None:
    if not source.is_dir():
        raise NotADirectoryError(source)
    if destination.exists():
        raise FileExistsError(destination)

    archive = zipfile.ZipFile(destination, "x", zipfile.ZIP_DEFLATED, compresslevel=6)
    completed = False
    try:
        with archive:
            for path in sorted(source.rglob("*")):
                if path.is_file():
                    archive.write(path, Path(source.name) / path.relative_to(source))
        completed = True
    finally:
        if not completed and destination.exists():
            destination.unlink()


def main() -> int:
    parser = argparse.ArgumentParser(description="Create a portable Chat Notepad ZIP.")
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    arguments = parser.parse_args()
    create_archive(arguments.source.resolve(), arguments.destination.resolve())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
