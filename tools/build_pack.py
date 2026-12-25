"""Build modular UT2004 thumbnail atlas packages (.dds + .uc) from manifest.json or a folder of PNGs."""

import argparse
import json
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont


def make_thumb_icons(ui_tex_dir: Path) -> None:
    """Render anti-aliased RGBA white Thumbs Up & Thumbs Down icons as DXT5 DDS."""
    s = 256
    # Transparent white RGB prevents dark DXT5 interpolation fringes along edges
    canvas = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    draw = ImageDraw.Draw(canvas)
    white = (255, 255, 255, 255)

    # Left cuff / wrist block
    draw.rounded_rectangle([24, 108, 66, 224], radius=12, fill=white)

    # Main palm silhouette (flat base y=222, smooth slanted right edge, knuckle top y=96)
    draw.polygon(
        [
            (84, 114),
            (142, 96),
            (218, 96),
            (230, 110),
            (208, 212),
            (194, 222),
            (84, 222),
        ],
        fill=white,
    )
    # Smoothly round the palm corners & right contour
    draw.ellipse([84, 198, 108, 222], fill=white)
    draw.ellipse([204, 96, 232, 124], fill=white)
    draw.ellipse([182, 196, 212, 222], fill=white)

    # Raised thumb with smooth curved base & rounded tip
    draw.polygon(
        [
            (84, 114),
            (126, 34),
            (156, 38),
            (148, 100),
            (84, 134),
        ],
        fill=white,
    )
    draw.ellipse([125, 26, 157, 58], fill=white)
    draw.ellipse([84, 104, 114, 134], fill=white)

    up_icon = canvas.resize((64, 64), Image.Resampling.BILINEAR)
    up_icon.save(ui_tex_dir / "ThumbUpIcon.dds", format="DDS", pixel_format="DXT5")

    down_canvas = canvas.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    down_icon = down_canvas.resize((64, 64), Image.Resampling.BILINEAR)
    down_icon.save(ui_tex_dir / "ThumbDownIcon.dds", format="DDS", pixel_format="DXT5")


def make_ui_textures(ui_tex_dir: Path, tile_w: int, tile_h: int) -> None:
    ui_tex_dir.mkdir(parents=True, exist_ok=True)

    # Solid 8x8 white texture for Canvas.DrawTile rects/borders/bars
    white = Image.new("RGB", (8, 8), (255, 255, 255))
    white.save(ui_tex_dir / "WhiteTex.dds", format="DDS", pixel_format="DXT1")

    # Dark styled placeholder when a map has no preview entry
    no_prev = Image.new("RGB", (tile_w, tile_h), (15, 19, 28))
    draw = ImageDraw.Draw(no_prev)
    # Subtle diagonal / border frame
    draw.rectangle([2, 2, tile_w - 3, tile_h - 3], outline=(44, 53, 71), width=2)
    draw.line([(16, 16), (tile_w - 17, tile_h - 17)], fill=(28, 35, 48), width=2)
    draw.line([(tile_w - 17, 16), (16, tile_h - 17)], fill=(28, 35, 48), width=2)
    label = "NO PREVIEW"
    try:
        font = ImageFont.truetype("segoeui.ttf", max(14, tile_h // 10))
    except Exception:
        font = ImageFont.load_default()
    bbox = draw.textbbox((0, 0), label, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    draw.text(((tile_w - tw) // 2, (tile_h - th) // 2), label, fill=(130, 145, 170), font=font)
    no_prev.save(ui_tex_dir / "NoPreviewTex.dds", format="DDS", pixel_format="DXT1")

    make_thumb_icons(ui_tex_dir)


def load_entries_from_manifest(manifest_path: Path):
    data = json.loads(manifest_path.read_text(encoding="utf-8"))
    base_dir = manifest_path.parent
    seen = set()
    entries = []
    for item in data.get("maps", []):
        rf = item.get("resolved_filename")
        pf = item.get("preview_file")
        if not rf or not pf:
            continue
        map_name = rf[:-4] if rf.lower().endswith(".ut2") else rf
        key = map_name.lower()
        if key in seen:
            continue
        img_path = base_dir / pf
        if not img_path.exists():
            continue
        seen.add(key)
        entries.append((map_name, img_path))
    return entries


def load_entries_from_dir(images_dir: Path):
    seen = set()
    entries = []
    for p in sorted(images_dir.iterdir()):
        if p.suffix.lower() not in (".png", ".jpg", ".jpeg", ".bmp", ".tga"):
            continue
        map_name = p.stem
        key = map_name.lower()
        if key in seen:
            continue
        seen.add(key)
        entries.append((map_name, p))
    return entries


def escape_uc_str(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"')


def build_pack(
    entries,
    pack_name: str,
    class_name: str,
    output_root: Path,
    tile_w: int,
    tile_h: int,
    atlas_size: int,
) -> dict:
    cols = atlas_size // tile_w
    rows = atlas_size // tile_h
    if cols < 1 or rows < 1:
        raise ValueError(f"Tile {tile_w}x{tile_h} does not fit inside {atlas_size}x{atlas_size}")
    per_sheet = cols * rows

    pack_dir = output_root / pack_name
    tex_dir = pack_dir / "Textures"
    cls_dir = pack_dir / "Classes"
    tex_dir.mkdir(parents=True, exist_ok=True)
    cls_dir.mkdir(parents=True, exist_ok=True)

    # Remove stale Atlas*.dds so old sheets aren't left around if shrinking
    for old in tex_dir.glob("Atlas*.dds"):
        old.unlink()

    atlas_names = []
    uc_entries = []

    num_sheets = (len(entries) + per_sheet - 1) // per_sheet
    for sheet_idx in range(num_sheets):
        sheet_img = Image.new("RGB", (atlas_size, atlas_size), (12, 15, 22))
        batch = entries[sheet_idx * per_sheet : (sheet_idx + 1) * per_sheet]
        for slot_idx, (map_name, img_path) in enumerate(batch):
            col = slot_idx % cols
            row = slot_idx // cols
            u = col * tile_w
            v = row * tile_h
            with Image.open(img_path) as src:
                rgb = src.convert("RGB")
                if rgb.size != (tile_w, tile_h):
                    rgb = rgb.resize((tile_w, tile_h), Image.Resampling.LANCZOS)
                sheet_img.paste(rgb, (u, v))
            uc_entries.append((map_name, sheet_idx, u, v, tile_w, tile_h))

        atlas_name = f"Atlas{sheet_idx:02d}"
        atlas_names.append(atlas_name)
        sheet_img.save(tex_dir / f"{atlas_name}.dds", format="DDS", pixel_format="DXT1")

    lines = [
        f"class {class_name} extends SHMapPackBase.SHMapPreviewPack;",
        "",
    ]
    for atlas_name in atlas_names:
        lines.append(
            f"#exec TEXTURE IMPORT NAME={atlas_name} GROUP=Previews FILE=Textures\\{atlas_name}.dds MIPS=OFF ALPHA=0 DXT=1 LODSET=LODSET_Interface"
        )
    lines.extend(["", "defaultproperties", "{"])
    for idx, atlas_name in enumerate(atlas_names):
        lines.append(f"    Atlases({idx})=Texture'{pack_name}.Previews.{atlas_name}'")
    for idx, (map_name, aidx, u, v, ul, vl) in enumerate(uc_entries):
        safe_name = escape_uc_str(map_name)
        lines.append(
            f'    Entries({idx})=(MapName="{safe_name}",AtlasIdx={aidx},U={u},V={v},UL={ul},VL={vl})'
        )
    lines.append("}")
    lines.append("")

    uc_path = cls_dir / f"{class_name}.uc"
    uc_path.write_text("\r\n".join(lines), encoding="ascii", errors="strict")

    return {
        "pack_name": pack_name,
        "class_name": class_name,
        "entries": len(uc_entries),
        "sheets": len(atlas_names),
        "tile_size": f"{tile_w}x{tile_h}",
        "atlas_size": atlas_size,
        "uc_path": str(uc_path),
    }


def main():
    parser = argparse.ArgumentParser(description="Build UT2004 SHMapVote thumbnail pack")
    src_group = parser.add_mutually_exclusive_group(required=False)
    src_group.add_argument("--manifest", type=Path, help="Path to manifest.json")
    src_group.add_argument("--images-dir", type=Path, help="Directory of map images named by map")
    parser.add_argument("--pack-name", default="SHMapPack_Bow_v2")
    parser.add_argument("--class-name", default="BowPreviewPack")
    parser.add_argument("--output-root", type=Path, default=Path(r"C:\UnrealTournament2004"))
    parser.add_argument("--tile-width", type=int, default=512)
    parser.add_argument("--tile-height", type=int, default=256)
    parser.add_argument("--atlas-size", type=int, default=1024)
    parser.add_argument("--skip-ui-tex", action="store_true")
    parser.add_argument("--ui-tex-only", action="store_true")
    args = parser.parse_args()

    if args.ui_tex_only:
        ui_dir = args.output_root / "SHMapVote_v5" / "Textures"
        make_ui_textures(ui_dir, args.tile_width, args.tile_height)
        print(json.dumps({"ui_tex_dir": str(ui_dir), "status": "ok"}, indent=2))
        return

    if not args.manifest and not args.images_dir:
        parser.error("one of --manifest, --images-dir, or --ui-tex-only is required")

    if args.manifest:
        entries = load_entries_from_manifest(args.manifest)
    else:
        entries = load_entries_from_dir(args.images_dir)

    if not args.skip_ui_tex:
        make_ui_textures(args.output_root / "SHMapVote_v5" / "Textures", args.tile_width, args.tile_height)

    summary = build_pack(
        entries=entries,
        pack_name=args.pack_name,
        class_name=args.class_name,
        output_root=args.output_root,
        tile_w=args.tile_width,
        tile_h=args.tile_height,
        atlas_size=args.atlas_size,
    )
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
