#!/usr/bin/env python3
"""
Clean-room arcade artwork processor for Ludo Royale.
Converts freshly generated studio-white isolated game icons into crisp,
halo-free RGBA PNGs inside LudoRoyaleApp/Resources/Assets.xcassets using
edge-connected flood-fill + fringe color decontamination (preserving internal
white dice faces and specular highlights 100% intact).
"""

import json
import math
from collections import deque
from pathlib import Path
from PIL import Image

ARTIFACT_DIR = Path(
    "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/67af6286-6b86-4836-9641-0ed890c42acd"
)
ASSETS_DIR = Path("/home/antigravity/Zayn9815/Ludo/LudoRoyaleApp/Resources/Assets.xcassets")

TRANSPARENT_ICONS = [
    ("mode_1on1_art", "arcade_mode_1on1", 768),
    ("mode_4player_art", "arcade_mode_4player", 768),
    ("mode_teamup_art", "arcade_mode_teamup", 768),
    ("mode_friends_art", "arcade_mode_friends", 768),
    ("mode_offline_art", "arcade_mode_offline", 768),
    ("clubs_castle_art", "arcade_mode_clubs", 768),
    ("tournament_trophy_art", "arcade_trophy_cup", 768),
    ("lucky_wheel_art", "arcade_lucky_wheel", 768),
    ("royal_crown_crest_art", "arcade_royal_crown", 768),
    ("royal_crown_crest_art", "crown_emblem", 512),
    ("chest_wooden_art", "arcade_chest_wooden", 640),
    ("chest_silver_art", "arcade_chest_silver", 640),
    ("chest_gold_art", "arcade_chest_gold", 640),
    ("chest_diamond_art", "arcade_chest_diamond", 640),
    ("chest_titan_art", "arcade_chest_titan", 640),
    ("coin_pile_art", "arcade_coin_pile", 640),
    ("gem_cluster_art", "arcade_gem_cluster", 640),
    ("avatar_lion_king_art", "arcade_avatar_lion", 512),
]


def latest_artifact(prefix: str) -> Path:
    matches = sorted(ARTIFACT_DIR.glob(f"{prefix}_*.jpg"))
    if not matches:
        matches = sorted(ARTIFACT_DIR.glob(f"{prefix}*.png"))
    if not matches:
        raise FileNotFoundError(f"Missing generated artifact matching {prefix}_*")
    return matches[-1]


def remove_white_studio_bg(img: Image.Image) -> Image.Image:
    """
    Edge-connected flood-fill background removal + fringe color decontamination.
    Only removes exterior near-white background connected to the image border,
    leaving interior white dice, highlights, and jewels completely opaque.
    """
    rgb = img.convert("RGB")
    w, h = rgb.size
    src = rgb.load()

    # Background test: bright and very low saturation (white studio + faint grey drop shadow)
    def is_bg_pixel(r: int, g: int, b: int) -> bool:
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        sat = max(r, g, b) - min(r, g, b)
        return lum >= 232 and sat <= 24

    visited = [[False] * w for _ in range(h)]
    bg_mask = [[False] * w for _ in range(h)]
    q: deque[tuple[int, int]] = deque()

    for x in range(w):
        for y in (0, h - 1):
            r, g, b = src[x, y]
            if is_bg_pixel(r, g, b) and not visited[y][x]:
                visited[y][x] = True
                bg_mask[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b = src[x, y]
            if is_bg_pixel(r, g, b) and not visited[y][x]:
                visited[y][x] = True
                bg_mask[y][x] = True
                q.append((x, y))

    while q:
        cx, cy = q.popleft()
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h and not visited[ny][nx]:
                visited[ny][nx] = True
                r, g, b = src[nx, ny]
                if is_bg_pixel(r, g, b):
                    bg_mask[ny][nx] = True
                    q.append((nx, ny))

    # Build crisp RGBA with 1-pixel eroded fringe decontamination (zero white matte halo)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    dst = out.load()

    for y in range(h):
        for x in range(w):
            if bg_mask[y][x]:
                dst[x, y] = (0, 0, 0, 0)
                continue

            r, g, b = src[x, y]
            # Count how many 8-neighbors are transparent background
            bg_neighbors = 0
            fg_r = fg_g = fg_b = fg_n = 0
            for dy in (-1, 0, 1):
                ny = y + dy
                if ny < 0 or ny >= h:
                    continue
                for dx in (-1, 0, 1):
                    if dx == 0 and dy == 0:
                        continue
                    nx = x + dx
                    if nx < 0 or nx >= w:
                        continue
                    if bg_mask[ny][nx]:
                        bg_neighbors += 1
                    else:
                        nr, ng, nb = src[nx, ny]
                        nlum = 0.299 * nr + 0.587 * ng + 0.114 * nb
                        if nlum < 225:
                            fg_r += nr
                            fg_g += ng
                            fg_b += nb
                            fg_n += 1

            if bg_neighbors == 0:
                dst[x, y] = (r, g, b, 255)
            else:
                lum = 0.299 * r + 0.587 * g + 0.114 * b
                sat = max(r, g, b) - min(r, g, b)
                # Strip pale white halo pixels directly on the silhouette boundary
                if lum > 220 and sat < 26:
                    dst[x, y] = (0, 0, 0, 0)
                else:
                    # Anti-aliased edge with color pulled from solid interior neighbor
                    alpha = max(60, min(255, int(255 * (1.0 - bg_neighbors * 0.14))))
                    if fg_n > 0 and lum > 185 and sat < 35:
                        dst[x, y] = (fg_r // fg_n, fg_g // fg_n, fg_b // fg_n, alpha)
                    else:
                        dst[x, y] = (r, g, b, alpha)

    # Second pass: kill any isolated 1px light fringe touching newly-cleared pixels
    px = out.load()
    to_clear = []
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            lum = 0.299 * r + 0.587 * g + 0.114 * b
            sat = max(r, g, b) - min(r, g, b)
            if lum > 225 and sat < 24:
                if any(px[x + dx, y + dy][3] == 0 for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1))):
                    to_clear.append((x, y))
    for x, y in to_clear:
        px[x, y] = (0, 0, 0, 0)

    # Auto-crop to tight bounding box with 5% square padding
    bbox = out.getbbox()
    if bbox:
        cropped = out.crop(bbox)
        cw, ch = cropped.size
        side = int(math.ceil(max(cw, ch) * 1.08))
        canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        canvas.paste(cropped, ((side - cw) // 2, (side - ch) // 2), cropped)
        return canvas
    return out


def save_imageset(img: Image.Image, imageset_name: str, filename: str, fmt: str = "PNG") -> None:
    folder = ASSETS_DIR / f"{imageset_name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    # Remove stale files
    for old in folder.iterdir():
        if old.is_file() and old.name != "Contents.json":
            old.unlink()
    target = folder / filename
    if fmt == "PNG":
        img.save(target, format="PNG", optimize=True)
    else:
        img.convert("RGB").save(target, format="JPEG", quality=92, optimize=True)
    contents = {
        "images": [{"filename": filename, "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
    }
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
    print(f"✓ Wrote {imageset_name}.imageset/{filename} ({img.size[0]}x{img.size[1]})")


def main() -> None:
    # 1. Process all transparent painted arcade icons
    for artifact_prefix, asset_name, target_px in TRANSPARENT_ICONS:
        src_path = latest_artifact(artifact_prefix)
        with Image.open(src_path) as im:
            rgba = remove_white_studio_bg(im)
            if rgba.size[0] != target_px or rgba.size[1] != target_px:
                rgba = rgba.resize((target_px, target_px), Image.Resampling.LANCZOS)
            save_imageset(rgba, asset_name, f"{asset_name}.png", fmt="PNG")

    # 2. Process full-bleed Royal Plum-Magenta Damask Lobby Backdrop
    bg_path = latest_artifact("lobby_plum_damask_bg")
    with Image.open(bg_path) as bg:
        save_imageset(bg, "arcade_plum_damask_bg", "arcade_plum_damask_bg.jpg", fmt="JPEG")
        save_imageset(bg, "lobby_bg_royal", "lobby_bg_royal.jpg", fmt="JPEG")


if __name__ == "__main__":
    main()
