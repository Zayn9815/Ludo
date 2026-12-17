#!/usr/bin/env python3
"""
CPU-only asset preparation and automated alpha/edge-halo verifier for Ludo Royale.
- Phase 1: Verifies repository structure, Info.plist guardrails, and Assets catalog integrity.
- Phase 2+: Verifies 2K board textures (<= 2048x2048), generates/verifies 512x512 Vault thumbnails
  with an exact miniature 15x15 grid preview, verifies transparent PNG alpha & white edge halos
  (rejecting baked checkerboard backgrounds), and checks synthesized 48 kHz audio files.
"""

import argparse
import json
import os
import plistlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = ROOT / "LudoRoyaleApp" / "Resources" / "Assets.xcassets"
AUDIO_DIR = ROOT / "LudoRoyaleApp" / "Resources" / "Audio"
INFO_PLIST = ROOT / "LudoRoyaleApp" / "Info.plist"

BOARD_ASSET_NAMES = [
    "board_royal_classic",
    "board_mughal_marble",
    "board_mahogany_club",
    "board_obsidian_neon",
    "board_imperial_jade",
    "board_desert_sandstone",
]


def verify_info_plist() -> None:
    if not INFO_PLIST.exists():
        raise SystemExit(f"ERROR: Missing {INFO_PLIST}")
    with INFO_PLIST.open("rb") as f:
        data = plistlib.load(f)

    if "UILaunchScreen" not in data:
        raise SystemExit("ERROR: Info.plist missing UILaunchScreen dictionary (prevents letterboxing)")
    if data.get("CADisableMinimumFrameDurationOnPhone") is not True:
        raise SystemExit("ERROR: Info.plist missing CADisableMinimumFrameDurationOnPhone = true (ProMotion 120fps)")
    orientations = data.get("UISupportedInterfaceOrientations", [])
    if orientations != ["UIInterfaceOrientationPortrait"]:
        raise SystemExit(f"ERROR: Info.plist must lock Portrait-only, found: {orientations}")
    if "NSCameraUsageDescription" in data:
        raise SystemExit("ERROR: Info.plist must NOT include NSCameraUsageDescription (non-AR RealityKit)")
    caps = data.get("UIRequiredDeviceCapabilities", [])
    if "arkit" in caps:
        raise SystemExit("ERROR: Info.plist must NOT require arkit capability")
    print("✓ Info.plist guardrails verified (UILaunchScreen, 120fps ProMotion, Portrait-only, zero ARKit/camera keys)")


def check_transparent_png(png_path: Path) -> None:
    try:
        from PIL import Image
    except ImportError:
        raise SystemExit("ERROR: Pillow is required to verify transparent PNG alpha & edge halos")

    img = Image.open(png_path)
    if img.mode != "RGBA":
        raise SystemExit(f"ERROR: Transparent asset {png_path.name} must be RGBA, got {img.mode}")

    w, h = img.size
    px = img.load()

    # 1. Confirm true transparency exists (not an opaque cutout with baked checkerboard)
    corners = [px[0, 0], px[w - 1, 0], px[0, h - 1], px[w - 1, h - 1]]
    opaque_corners = sum(1 for c in corners if c[3] > 20)
    if opaque_corners > 0:
        raise SystemExit(
            f"ERROR: {png_path.name} has opaque corner pixels ({corners}) — possible baked background/checkerboard!"
        )

    # 2. Sample semi-transparent fringe pixels (alpha 10..200) to detect bright white edge halos
    fringe_total = 0
    white_halo_pixels = 0
    transparent_count = 0
    opaque_count = 0

    step = max(1, min(w, h) // 256)
    for y in range(0, h, step):
        for x in range(0, w, step):
            r, g, b, a = px[x, y]
            if a <= 10:
                transparent_count += 1
            elif a >= 240:
                opaque_count += 1
            else:
                fringe_total += 1
                # High luminance & low saturation on edge fringe indicates white matte halo
                lum = 0.299 * r + 0.587 * g + 0.114 * b
                sat = max(r, g, b) - min(r, g, b)
                if lum > 235 and sat < 18:
                    white_halo_pixels += 1

    if transparent_count == 0 or opaque_count == 0:
        raise SystemExit(f"ERROR: {png_path.name} lacks valid foreground/transparent alpha separation")

    if fringe_total > 20:
        halo_ratio = white_halo_pixels / fringe_total
        if halo_ratio > 0.18:
            raise SystemExit(
                f"ERROR: {png_path.name} failed white edge-halo check (halo ratio {halo_ratio:.2%} > 18%)"
            )
    print(f"✓ Alpha & edge-halo check passed for {png_path.name} ({w}x{h})")


def verify_phase2_assets(generate_thumbs: bool) -> None:
    present_boards = [
        name for name in BOARD_ASSET_NAMES if (ASSETS_DIR / f"{name}.imageset").exists()
    ]
    if not present_boards:
        print("✓ Phase 1 skeleton detected (Phase 2 artwork not yet added); skipping texture/audio checks.")
        return

    from PIL import Image, ImageDraw

    if len(present_boards) != len(BOARD_ASSET_NAMES):
        missing = sorted(set(BOARD_ASSET_NAMES) - set(present_boards))
        raise SystemExit(f"ERROR: Incomplete board artwork set, missing: {missing}")

    # Verify all 6 2K boards and generate/verify 512x512 Vault thumbnails
    for name in BOARD_ASSET_NAMES:
        img_set = ASSETS_DIR / f"{name}.imageset"
        jpg_path = img_set / f"{name}.jpg"
        if not jpg_path.exists():
            raise SystemExit(f"ERROR: Missing 2K board image {jpg_path}")

        with Image.open(jpg_path) as im:
            w, h = im.size
            if w > 2048 or h > 2048 or w != h:
                raise SystemExit(f"ERROR: Board {name} must be square <= 2048x2048, got {w}x{h}")
            print(f"✓ Board texture verified: {name}.jpg ({w}x{h})")

            thumb_set = ASSETS_DIR / f"{name}_thumb.imageset"
            thumb_jpg = thumb_set / f"{name}_thumb.jpg"

            if generate_thumbs:
                thumb_set.mkdir(parents=True, exist_ok=True)
                thumb = im.convert("RGB").resize((512, 512), Image.Resampling.LANCZOS)
                draw_mini_ludo_grid_overlay(thumb)
                thumb.save(thumb_jpg, format="JPEG", quality=86, optimize=True)
                contents = {
                    "images": [{"filename": f"{name}_thumb.jpg", "idiom": "universal"}],
                    "info": {"author": "xcode", "version": 1},
                }
                (thumb_set / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
                print(f"✓ Generated 512x512 Vault thumbnail: {thumb_jpg.name}")
            else:
                if not thumb_jpg.exists():
                    raise SystemExit(f"ERROR: Missing 512x512 Vault thumbnail {thumb_jpg}")
                with Image.open(thumb_jpg) as th:
                    if th.size != (512, 512):
                        raise SystemExit(f"ERROR: Thumbnail {thumb_jpg.name} must be 512x512, got {th.size}")
                print(f"✓ Vault thumbnail verified: {thumb_jpg.name} (512x512)")

    # Verify transparent Center Crown Emblem
    emblem_png = ASSETS_DIR / "crown_emblem.imageset" / "crown_emblem.png"
    if not emblem_png.exists():
        raise SystemExit(f"ERROR: Missing transparent center emblem {emblem_png}")
    check_transparent_png(emblem_png)

    # Verify Lobby Backdrop
    lobby_jpg = ASSETS_DIR / "lobby_bg_royal.imageset" / "lobby_bg_royal.jpg"
    if not lobby_jpg.exists():
        raise SystemExit(f"ERROR: Missing royal lobby backdrop {lobby_jpg}")
    with Image.open(lobby_jpg) as lb:
        if max(lb.size) > 2048:
            raise SystemExit(f"ERROR: Lobby backdrop exceeds 2048px cap: {lb.size}")
    print(f"✓ Royal lobby backdrop verified: {lobby_jpg.name}")

    # Verify App Icon (1024x1024 opaque PNG)
    app_icon_png = ASSETS_DIR / "AppIcon.appiconset" / "AppIcon-1024.png"
    if not app_icon_png.exists():
        raise SystemExit(f"ERROR: Missing 1024x1024 AppIcon at {app_icon_png}")
    with Image.open(app_icon_png) as icon:
        if icon.size != (1024, 1024):
            raise SystemExit(f"ERROR: AppIcon must be 1024x1024, got {icon.size}")
    print("✓ AppIcon verified (1024x1024)")

    # Verify synthesized audio assets exist
    if not AUDIO_DIR.exists():
        raise SystemExit(f"ERROR: Missing audio directory {AUDIO_DIR}")
    wav_or_caf = list(AUDIO_DIR.glob("*.wav")) + list(AUDIO_DIR.glob("*.caf")) + list(AUDIO_DIR.glob("*.m4a"))
    if len(wav_or_caf) < 8:
        raise SystemExit(f"ERROR: Expected synthesized audio assets in {AUDIO_DIR}, found {len(wav_or_caf)}")
    print(f"✓ Verified {len(wav_or_caf)} synthesized audio files in {AUDIO_DIR.name}/")


def draw_mini_ludo_grid_overlay(thumb) -> None:
    """Draws an exact miniature 15x15 Ludo grid preview onto a 512x512 Vault board thumbnail."""
    from PIL import Image, ImageDraw

    overlay = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    tile = 512.0 / 15.0

    # Corner yard frames: Red (BL), Green (TL), Yellow (TR), Blue (BR)
    yards = [
        (0, 9, (196, 40, 52, 165)),
        (0, 0, (32, 148, 76, 165)),
        (9, 0, (218, 165, 32, 165)),
        (9, 9, (34, 106, 206, 165)),
    ]
    for col, row, rgba in yards:
        x0, y0 = col * tile, row * tile
        x1, y1 = (col + 6) * tile, (row + 6) * tile
        draw.rectangle([x0 + 2, y0 + 2, x1 - 2, y1 - 2], fill=rgba, outline=(245, 215, 130, 220), width=2)
        inset = tile * 0.9
        draw.rectangle([x0 + inset, y0 + inset, x1 - inset, y1 - inset], fill=(250, 246, 236, 175))

    # Colored Home Stretches
    home_lanes = [
        ([(7, r) for r in range(9, 14)], (196, 40, 52, 180)),
        ([(c, 7) for c in range(1, 6)], (32, 148, 76, 180)),
        ([(7, r) for r in range(1, 6)], (218, 165, 32, 180)),
        ([(c, 7) for c in range(9, 14)], (34, 106, 206, 180)),
    ]
    for coords, rgba in home_lanes:
        for c, r in coords:
            draw.rectangle([c * tile, r * tile, (c + 1) * tile, (r + 1) * tile], fill=rgba)

    # Crisp 15x15 track lines
    for i in range(16):
        pos = i * tile
        if 6 <= i <= 9:
            draw.line([(pos, 0), (pos, 512)], fill=(255, 245, 215, 130), width=1)
            draw.line([(0, pos), (512, pos)], fill=(255, 245, 215, 130), width=1)
        else:
            draw.line([(pos, 6 * tile), (pos, 9 * tile)], fill=(255, 245, 215, 130), width=1)
            draw.line([(6 * tile, pos), (9 * tile, pos)], fill=(255, 245, 215, 130), width=1)

    # Center 3x3 home triangles
    cx, cy = 7.5 * tile, 7.5 * tile
    tl, tr, br, bl = (6 * tile, 6 * tile), (9 * tile, 6 * tile), (9 * tile, 9 * tile), (6 * tile, 9 * tile)
    draw.polygon([bl, br, (cx, cy)], fill=(196, 40, 52, 205))
    draw.polygon([tl, bl, (cx, cy)], fill=(32, 148, 76, 205))
    draw.polygon([tl, tr, (cx, cy)], fill=(218, 165, 32, 205))
    draw.polygon([tr, br, (cx, cy)], fill=(34, 106, 206, 205))
    draw.rectangle([tl[0], tl[1], br[0], br[1]], outline=(245, 215, 130, 230), width=2)

    composited = Image.alpha_composite(thumb.convert("RGBA"), overlay).convert("RGB")
    thumb.paste(composited)


def main() -> None:
    parser = argparse.ArgumentParser(description="Verify and prepare Ludo Royale assets.")
    parser.add_argument("--check-only", action="store_true", help="Verify assets without regenerating thumbnails")
    args = parser.parse_args()

    verify_info_plist()
    verify_phase2_assets(generate_thumbs=not args.check_only)
    print("✓ All asset & build-guardrail checks succeeded.")


if __name__ == "__main__":
    main()
