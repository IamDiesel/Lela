# Erzeugt jpeg_fixtures.h fuer test_jpeg_end_finder.cpp: kleine echte JPEGs aus
# Pillow (Baseline, Baseline mit Neustartmarken, progressiv).
# Aufruf im Projektordner:  python3 tools/tests/jpeg_end_finder/make_fixtures.py
import io, os, random
from PIL import Image

random.seed(20261213)

def picture(w, h):
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        for x in range(w):
            px[x, y] = ((x * 7 + random.randrange(64)) % 256, (y * 9 + random.randrange(64)) % 256, random.randrange(256))
    return img

def jpeg(img, **options):
    out = io.BytesIO()
    img.save(out, "JPEG", **options)
    return out.getvalue()

fixtures = [
    ("kBaseline",    jpeg(picture(48, 32), quality=60)),
    ("kRestart",     jpeg(picture(64, 48), quality=85, restart_marker_blocks=2)),
    ("kProgressive", jpeg(picture(40, 40), quality=70, progressive=True)),
]

lines = ["// Von make_fixtures.py erzeugt - nicht von Hand aendern.", "#pragma once", "#include <stddef.h>", "#include <stdint.h>", ""]
for name, data in fixtures:
    assert data[:2] == b"\xff\xd8" and data[-2:] == b"\xff\xd9"
    lines.append("static const uint8_t %s[] = {" % name)
    for i in range(0, len(data), 16):
        lines.append("    " + " ".join("0x%02X," % b for b in data[i:i + 16]))
    lines.append("};")
    lines.append("")
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "jpeg_fixtures.h")
open(path, "w", newline="\n").write("\n".join(lines))
print("geschrieben:", path, [(n, len(d)) for n, d in fixtures])
