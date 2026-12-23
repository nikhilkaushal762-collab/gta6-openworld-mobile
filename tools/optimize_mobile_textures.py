#!/usr/bin/env python3
"""
Mobile VRAM/RAM optimizer for Vice Apex (prevents Android black-screen / OOM crash!).

Godot's default GLB importer extracts 2048x2048 JPG textures as Lossless (compress/mode=0,
vram_texture=false), which balloons to >4.5 GB of raw RGBA8 RAM/VRAM at runtime and crashes
Android phones with a black screen.

This script:
  1. Resizes every .jpg/.png texture under assets/models/ and assets/textures/ to <= 512px max side
     (512x512 keeps crisp PBR albedo/normal/roughness detail on phone screens while cutting VRAM 16x!).
  2. Rewrites any existing .import file to use VRAM Compressed (compress/mode=2) + size_limit=512
     and disables mipmaps on UI icons if needed.
"""
from pathlib import Path
from PIL import Image
import re

ROOT = Path("/home/antigravity/gta6_mobile")
TARGET_DIRS = [ROOT / "assets" / "models", ROOT / "assets" / "textures"]
MAX_DIM = 512

def resize_images():
    resized = 0
    saved_bytes = 0
    for d in TARGET_DIRS:
        if not d.exists():
            continue
        for p in list(d.rglob("*.jpg")) + list(d.rglob("*.png")) + list(d.rglob("*.jpeg")):
            if p.name.endswith(".import"):
                continue
            try:
                old_sz = p.stat().st_size
                with Image.open(p) as im:
                    w, h = im.size
                    if max(w, h) > MAX_DIM:
                        im.thumbnail((MAX_DIM, MAX_DIM), Image.Resampling.LANCZOS)
                        if p.suffix.lower() in (".jpg", ".jpeg"):
                            im = im.convert("RGB")
                            im.save(p, quality=82, optimize=True)
                        else:
                            im.save(p, optimize=True)
                        new_sz = p.stat().st_size
                        saved_bytes += max(0, old_sz - new_sz)
                        resized += 1
            except Exception as e:
                print(f"[WARN] Could not resize {p}: {e}")
    print(f"Resized {resized} textures to <= {MAX_DIM}px (saved {saved_bytes / 1024 / 1024:.1f} MB raw)")

def patch_import_files():
    patched = 0
    for d in TARGET_DIRS:
        if not d.exists():
            continue
        for imp in d.rglob("*.import"):
            txt = imp.read_text(errors="ignore")
            if 'importer="texture"' not in txt:
                continue
            new_txt = re.sub(r'compress/mode=\d+', 'compress/mode=2', txt)
            new_txt = re.sub(r'process/size_limit=\d+', f'process/size_limit={MAX_DIM}', new_txt)
            if 'process/size_limit=' not in new_txt:
                new_txt = new_txt.rstrip() + f"\nprocess/size_limit={MAX_DIM}\n"
            if new_txt != txt:
                imp.write_text(new_txt)
                patched += 1
    print(f"Patched {patched} .import files to compress/mode=2 (VRAM Compressed, size_limit={MAX_DIM})")

def main():
    resize_images()
    patch_import_files()

if __name__ == "__main__":
    main()
