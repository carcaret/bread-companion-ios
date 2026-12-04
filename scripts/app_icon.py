#!/usr/bin/env python3
"""El icono provisional de la app: un PNG de 1024 × 1024 del marrón de la maqueta (#9A5B2E), sin
transparencia (iOS no la admite en el icono). Sin dependencias: zlib y struct.

    python3 scripts/app_icon.py [salida]   (por defecto, App/Assets.xcassets/AppIcon.appiconset/AppIcon.png)
"""
import struct
import sys
import zlib

SIZE = 1024
COLOR = bytes((0x9A, 0x5B, 0x2E))


def chunk(kind: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)


def png() -> bytes:
    # Cada fila: el filtro 0 (ninguno) y los píxeles RGB.
    row = b"\x00" + COLOR * SIZE
    header = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0)  # 8 bits, RGB, sin entrelazar
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(row * SIZE, 9)) + chunk(b"IEND", b""))


if __name__ == "__main__":
    path = sys.argv[1] if len(sys.argv) > 1 else "App/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    with open(path, "wb") as out:
        out.write(png())
