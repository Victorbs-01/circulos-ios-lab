"""Generate the two synthetic RGB originals for a new iOS simulator's photo library."""

import sys
import zlib
from pathlib import Path
from struct import pack


def chunk(tag: bytes, data: bytes) -> bytes:
    return pack(">I", len(data)) + tag + data + pack(">I", zlib.crc32(tag + data))


def png(path: Path, row: bytes, height: int) -> None:
    header = pack(">IIBBBBB", len(row) // 3, height, 8, 2, 0, 0, 0)
    with path.open("xb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", header))
        f.write(chunk(b"sRGB", b"\0"))
        f.write(chunk(b"IDAT", zlib.compress((b"\0" + row) * height)))
        f.write(chunk(b"IEND", b""))


if __name__ == "__main__":
    out = Path(sys.argv[1])
    bands = b"\xdc\x28\x28" * 480 + b"\x14\xb4\x50" * 240 + b"\x28\x46\xdc" * 480
    png(out / "LabA.png", bands, 800)
    png(out / "LabB.png", b"\xf0\x8c\x14" * 800, 1200)
