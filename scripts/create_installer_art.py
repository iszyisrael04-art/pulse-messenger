"""Generate branded BMP artwork for the Pulse Inno Setup wizard.

Uses only Python's standard library so it works on GitHub's Windows runner.
"""
from pathlib import Path
import struct


def make_bmp(path: Path, width: int, height: int, small: bool = False) -> None:
    pixels = bytearray(width * height * 3)

    def put(x: int, y: int, color: tuple[int, int, int]) -> None:
        if 0 <= x < width and 0 <= y < height:
            # Store RGB; BMP rows are emitted bottom-up in BGR order below.
            i = (y * width + x) * 3
            pixels[i:i + 3] = bytes(color)

    def disk(cx: int, cy: int, radius: int, color: tuple[int, int, int]) -> None:
        for y in range(cy - radius, cy + radius + 1):
            for x in range(cx - radius, cx + radius + 1):
                if (x - cx) ** 2 + (y - cy) ** 2 <= radius ** 2:
                    put(x, y, color)

    def line(a: tuple[int, int], b: tuple[int, int], thickness: int,
             color: tuple[int, int, int]) -> None:
        x0, y0 = a
        x1, y1 = b
        dx, dy = abs(x1 - x0), abs(y1 - y0)
        sx = 1 if x0 < x1 else -1
        sy = 1 if y0 < y1 else -1
        error = dx - dy
        while True:
            disk(x0, y0, thickness // 2, color)
            if x0 == x1 and y0 == y1:
                break
            twice = 2 * error
            if twice > -dy:
                error -= dy
                x0 += sx
            if twice < dx:
                error += dx
                y0 += sy

    # Deep navy-to-violet gradient with a subtle cyan glow at the top.
    for y in range(height):
        for x in range(width):
            t = y / max(1, height - 1)
            glow = max(0.0, 1.0 - ((x / width - .72) ** 2 + (y / height - .12) ** 2) ** .5 * 1.5)
            r = int(9 + 20 * t + 7 * glow)
            g = int(14 + 4 * t + 40 * glow)
            b = int(35 + 45 * t + 48 * glow)
            put(x, y, (r, g, b))

    if small:
        scale = min(width, height) / 100
        ox = (width - 100 * scale) / 2
        oy = (height - 100 * scale) / 2
    else:
        scale = min(width / 164, height / 314)
        ox = (width - 100 * scale) / 2
        oy = height * .30

    def p(x: float, y: float) -> tuple[int, int]:
        return round(ox + x * scale), round(oy + y * scale)

    thickness = max(2, round(8 * scale))
    cyan = (54, 232, 205)
    violet = (174, 148, 255)
    # Pulse's P mark, drawn as a clean luminous stroke.
    points = [(30, 79), (30, 24), (53, 24), (70, 24), (79, 32),
              (79, 45), (79, 58), (69, 64), (53, 64), (30, 64)]
    for index in range(len(points) - 1):
        color = cyan if index < 5 else violet
        line(p(*points[index]), p(*points[index + 1]), thickness, color)
    disk(*p(77, 80), max(2, round(5 * scale)), violet)

    if not small:
        # Decorative fine light trails, deliberately kept behind the mark.
        for offset in (0, 1, 2):
            y = int(height * (.76 + offset * .035))
            for x in range(int(width * .10), int(width * .90)):
                if (x + offset * 7) % 19 < 2:
                    put(x, y, (34, 73, 101))

    row_bytes = ((width * 3 + 3) // 4) * 4
    image_data = bytearray()
    for y in range(height - 1, -1, -1):
        row = bytearray()
        for x in range(width):
            i = (y * width + x) * 3
            r, g, b = pixels[i:i + 3]
            row.extend((b, g, r))
        row.extend(b"\x00" * (row_bytes - width * 3))
        image_data.extend(row)

    header = b"BM" + struct.pack("<IHHI", 54 + len(image_data), 0, 0, 54)
    dib = struct.pack("<IiiHHIIiiII", 40, width, height, 1, 24, 0,
                      len(image_data), 2835, 2835, 0, 0)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(header + dib + image_data)


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    output = root / "dist"
    make_bmp(output / "Pulse-Wizard.bmp", 164, 314)
    make_bmp(output / "Pulse-Wizard-Small.bmp", 55, 55, small=True)
