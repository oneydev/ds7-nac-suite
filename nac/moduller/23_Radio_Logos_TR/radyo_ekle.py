#!/usr/bin/env python3
"""
DS 7 NAC Wave 4 — Ozel Radyo Logosu Ekleme Araci
Herhangi bir istasyonun resmi PNG logosunu ve 4 haneli RDS PI kodunu pakete ekler:
  python3 radyo_ekle.py --pi 3214 --key KRAL_POP --png kralpop.png
"""
import argparse
import struct
from pathlib import Path
from PIL import Image

HERE = Path(__file__).resolve().parent
TUR_DIR = HERE / "payload" / "TUR"
ROWS_FILE = HERE / "payload" / "extra_tr_rows.txt"
SIZE = 256


def write_tga(rgba: Image.Image, out_path: Path):
    bg = Image.new("RGB", (SIZE, SIZE), (18, 18, 22))
    bg.paste(rgba, (0, 0), rgba)
    rgb = bg.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    r, g, b = rgb.split()
    bgr = Image.merge("RGB", (b, g, r)).tobytes()
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 24, 0x00)
    footer = struct.pack("<II", 0, 0) + b"TRUEVISION-XFILE.\x00"
    out_path.write_bytes(header + bgr + footer)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pi", required=True, help="4 haneli hex RDS PI kodu (orn. 3214)")
    ap.add_argument("--key", required=True, help="Kisa ASCII ad (orn. KRAL_POP)")
    ap.add_argument("--png", required=True, type=Path, help="Kaynak resmi PNG logo dosyasi")
    args = ap.parse_args()

    pi = args.pi.strip().upper()
    assert len(pi) == 4 and all(c in "0123456789ABCDEF" for c in pi), "PI kodu 4 haneli hex olmali!"
    key = args.key.strip().upper().replace(" ", "_")

    im = Image.open(args.png).convert("RGBA")
    im.thumbnail((224, 224), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    canvas.paste(im, ((SIZE - im.width) // 2, (SIZE - im.height) // 2), im)

    TUR_DIR.mkdir(parents=True, exist_ok=True)
    canvas.save(TUR_DIR / f"{pi}.png", "PNG", optimize=True)
    write_tga(canvas, TUR_DIR / f"{pi}.tga")

    lines = ROWS_FILE.read_text(encoding="ascii").splitlines() if ROWS_FILE.exists() else []
    row = f"TR,{pi},TR_{pi}_{key}"
    if not any(ln.split(",")[1].upper() == pi for ln in lines if "," in ln):
        lines.append(row)
        ROWS_FILE.write_bytes(("\n".join(lines) + "\n").encode("ascii"))
    print(f"[OK] {pi} ({key}) eklendi -> {TUR_DIR}")


if __name__ == "__main__":
    main()
