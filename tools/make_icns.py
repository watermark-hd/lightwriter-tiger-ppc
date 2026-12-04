#!/usr/bin/env python3
# resources/icon_1024.png から、Tiger でも新しい macOS でも読める .icns を作る（手元の新しい Mac で実行）
#   python3 tools/make_icns.py  →  resources/LightWriter.icns
# Tiger が読めるのは古い形（16・32・48・128 の is32/il32/ih32/it32 と、その透明度の s8mk など）。
# 新しい macOS の大きな表示用に、256・512・1024 の PNG（ic08/ic09/ic10）も入れる（Tiger はこれを読み飛ばす）。
import io, struct
from PIL import Image

src = Image.open("resources/icon_1024.png").convert("RGBA")

def packbits(data):
    # icns 用の簡単な圧縮（同じ値が 3 つ以上続けば「繰り返し」、それ以外はそのまま並べる）
    out = bytearray()
    i, n = 0, len(data)
    while i < n:
        run = 1
        while i + run < n and run < 130 and data[i + run] == data[i]:
            run += 1
        if run >= 3:
            out += bytes([0x80 + run - 3, data[i]])
            i += run
            continue
        start = i
        while i < n and i - start < 128:
            if i + 2 < n and data[i] == data[i + 1] == data[i + 2]:
                break
            i += 1
        out += bytes([i - start - 1]) + data[start:i]
    return bytes(out)

def rgb_element(img):
    r, g, b, a = img.split()
    return b"".join(packbits(ch.tobytes()) for ch in (r, g, b))

def element(kind, payload):
    return kind + struct.pack(">I", len(payload) + 8) + payload

parts = []
for size, rgb_kind, mask_kind in ((16, b"is32", b"s8mk"), (32, b"il32", b"l8mk"),
                                  (48, b"ih32", b"h8mk"), (128, b"it32", b"t8mk")):
    img = src.resize((size, size), Image.LANCZOS)
    payload = rgb_element(img)
    if rgb_kind == b"it32":
        payload = b"\0\0\0\0" + payload   # 128 の形だけ、頭に 4 バイトの 0 が要る
    parts.append(element(rgb_kind, payload))
    parts.append(element(mask_kind, img.split()[3].tobytes()))

for size, kind in ((256, b"ic08"), (512, b"ic09"), (1024, b"ic10")):
    buf = io.BytesIO()
    src.resize((size, size), Image.LANCZOS).save(buf, "PNG")
    parts.append(element(kind, buf.getvalue()))

body = b"".join(parts)
with open("resources/LightWriter.icns", "wb") as f:
    f.write(b"icns" + struct.pack(">I", len(body) + 8) + body)
print("resources/LightWriter.icns", len(body) + 8, "bytes")
