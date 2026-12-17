"""UE2 (.ut2 / .utx / .uz2) decompression, package parsing, and texture extraction.

Supports Unreal Engine 2 packages (versions 64..130, tested on UT2004 v126-128)
to locate LevelSummary/LevelInfo Screenshot materials and decode mipmap 0
textures (P8, RGBA7, DXT1, RGBA8, DXT3, DXT5, L8) into RGB PNG images.
"""

from __future__ import annotations

import os
import struct
import zlib
from pathlib import Path
from typing import Callable, Optional, Tuple, Any

import numpy as np
from PIL import Image


UE2_SIGNATURE = 0x9E2A83C1
RF_HAS_STACK = 0x02000000

# ETextureFormat values in UE2 / UT2004
TEXF_P8 = 0
TEXF_RGBA7 = 1
TEXF_RGB16 = 2
TEXF_DXT1 = 3
TEXF_RGB8 = 4
TEXF_RGBA8 = 5
TEXF_NODATA = 6
TEXF_DXT3 = 7
TEXF_DXT5 = 8
TEXF_L8 = 9
TEXF_G16 = 10

TEXF_NAMES = {
    TEXF_P8: "P8",
    TEXF_RGBA7: "RGBA7",
    TEXF_RGB16: "RGB16",
    TEXF_DXT1: "DXT1",
    TEXF_RGB8: "RGB8",
    TEXF_RGBA8: "RGBA8",
    TEXF_NODATA: "NODATA",
    TEXF_DXT3: "DXT3",
    TEXF_DXT5: "DXT5",
    TEXF_L8: "L8",
    TEXF_G16: "G16",
}


def decompress_uz2(uz2_path: str | Path, out_ut2_path: str | Path) -> int:
    """Decompress a UT2004 .uz2 file to a .ut2 file atomically.

    A .uz2 file consists of sequential chunks:
      [uint32 LE compressed_size][uint32 LE uncompressed_size][zlib bytes]
    Returns total decompressed bytes written.
    """
    uz2_path = Path(uz2_path)
    out_ut2_path = Path(out_ut2_path)
    out_ut2_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = out_ut2_path.with_suffix(out_ut2_path.suffix + ".tmp")

    total_written = 0
    with open(uz2_path, "rb") as fin, open(tmp_path, "wb") as fout:
        while True:
            hdr = fin.read(8)
            if not hdr:
                break
            if len(hdr) < 8:
                raise ValueError(f"Truncated UZ2 chunk header in {uz2_path}")
            comp_size, uncomp_size = struct.unpack("<II", hdr)
            comp_data = fin.read(comp_size)
            if len(comp_data) != comp_size:
                raise ValueError(
                    f"Truncated UZ2 chunk data in {uz2_path}: expected {comp_size}, got {len(comp_data)}"
                )
            raw = zlib.decompress(comp_data)
            if len(raw) != uncomp_size:
                raise ValueError(
                    f"UZ2 uncompressed size mismatch in {uz2_path}: expected {uncomp_size}, got {len(raw)}"
                )
            fout.write(raw)
            total_written += len(raw)

    os.replace(tmp_path, out_ut2_path)
    return total_written


def read_compact_index(data: bytes, pos: int) -> Tuple[int, int]:
    """Read a UE1/UE2 CompactIndex signed integer starting at pos."""
    b0 = data[pos]
    pos += 1
    neg = b0 & 0x80
    val = b0 & 0x3F
    if b0 & 0x40:
        b1 = data[pos]
        pos += 1
        val |= (b1 & 0x7F) << 6
        if b1 & 0x80:
            b2 = data[pos]
            pos += 1
            val |= (b2 & 0x7F) << 13
            if b2 & 0x80:
                b3 = data[pos]
                pos += 1
                val |= (b3 & 0x7F) << 20
                if b3 & 0x80:
                    b4 = data[pos]
                    pos += 1
                    val |= b4 << 27
    return (-val if neg else val), pos


def read_fstring(data: bytes, pos: int, version: int) -> Tuple[str, int]:
    """Read a UE2 FString (CompactIndex length, negative means UTF-16-LE)."""
    if version < 64:
        end = data.index(b"\x00", pos)
        return data[pos:end].decode("latin1", errors="replace"), end + 1
    length, pos = read_compact_index(data, pos)
    if length < 0:
        n = -length * 2
        s = data[pos : pos + n].decode("utf-16-le", errors="replace").rstrip("\x00")
        return s, pos + n
    if length == 0:
        return "", pos
    s = data[pos : pos + length].decode("latin1", errors="replace").rstrip("\x00")
    return s, pos + length


class UE2Package:
    """Read-only parser for Unreal Engine 2 package files (.ut2, .utx, .u)."""

    def __init__(self, path: str | Path):
        self.path = Path(path)
        with open(self.path, "rb") as f:
            self.data = f.read()

        if len(self.data) < 36:
            raise ValueError(f"File too small to be UE2 package: {self.path}")

        (
            sig,
            self.version,
            self.license_mode,
            self.package_flags,
            name_cnt,
            name_off,
            exp_cnt,
            exp_off,
            imp_cnt,
            imp_off,
        ) = struct.unpack_from("<IHHIIIIIII", self.data, 0)

        if sig != UE2_SIGNATURE:
            raise ValueError(f"Invalid UE2 signature 0x{sig:08X} in {self.path}")

        self.names: list[str] = []
        pos = name_off
        for _ in range(name_cnt):
            s, pos = read_fstring(self.data, pos, self.version)
            pos += 4  # ObjectFlags uint32
            self.names.append(s)

        # (pkg_name, cls_name, outer_ref, obj_name)
        self.imports: list[tuple[str, str, int, str]] = []
        pos = imp_off
        for _ in range(imp_cnt):
            pkg_i, pos = read_compact_index(self.data, pos)
            cls_i, pos = read_compact_index(self.data, pos)
            outer = struct.unpack_from("<i", self.data, pos)[0]
            pos += 4
            obj_i, pos = read_compact_index(self.data, pos)
            self.imports.append(
                (self.names[pkg_i], self.names[cls_i], outer, self.names[obj_i])
            )

        # (cls_idx, sup_idx, outer_ref, obj_name, obj_flags, ser_size, ser_off)
        self.exports: list[tuple[int, int, int, str, int, int, int]] = []
        pos = exp_off
        for _ in range(exp_cnt):
            cls_i, pos = read_compact_index(self.data, pos)
            sup_i, pos = read_compact_index(self.data, pos)
            outer = struct.unpack_from("<i", self.data, pos)[0]
            pos += 4
            obj_i, pos = read_compact_index(self.data, pos)
            obj_flags = struct.unpack_from("<I", self.data, pos)[0]
            pos += 4
            ser_size, pos = read_compact_index(self.data, pos)
            ser_off = 0
            if ser_size > 0:
                ser_off, pos = read_compact_index(self.data, pos)
            self.exports.append(
                (cls_i, sup_i, outer, self.names[obj_i], obj_flags, ser_size, ser_off)
            )

    def class_name(self, cls_idx: int) -> str:
        if cls_idx == 0:
            return "Class"
        if cls_idx < 0:
            return self.imports[-cls_idx - 1][3]
        return self.exports[cls_idx - 1][3]

    def export_class(self, exp_idx_1based: int) -> str:
        return self.class_name(self.exports[exp_idx_1based - 1][0])

    def find_exports_by_class(self, cls_name: str) -> list[int]:
        target = cls_name.lower()
        return [
            i + 1
            for i, e in enumerate(self.exports)
            if self.class_name(e[0]).lower() == target
        ]

    def find_export_by_name(
        self, obj_name: str, cls_hint: Optional[str] = None
    ) -> Optional[int]:
        target = obj_name.lower()
        matches = [
            i + 1
            for i, e in enumerate(self.exports)
            if e[3].lower() == target
        ]
        if not matches:
            return None
        if cls_hint:
            ch = cls_hint.lower()
            for idx in matches:
                if self.export_class(idx).lower() == ch:
                    return idx
        return matches[0]

    def import_root_package_and_name(self, imp_ref: int) -> Tuple[str, str]:
        """Resolve a negative import reference to (root_package_name, object_name)."""
        idx = -imp_ref - 1
        _, _, outer, obj_name = self.imports[idx]
        cur_outer = outer
        root_pkg = ""
        steps = 0
        while cur_outer < 0 and steps < 32:
            steps += 1
            o_idx = -cur_outer - 1
            _, o_cls, o_outer, o_name = self.imports[o_idx]
            if o_outer == 0 or o_cls.lower() == "package":
                root_pkg = o_name
                if o_outer == 0:
                    break
            cur_outer = o_outer
        if not root_pkg:
            # Fallback to package field of the import itself
            root_pkg = self.imports[idx][0]
        return root_pkg, obj_name

    def read_properties(
        self, pos: int, end: int, obj_flags: int = 0
    ) -> Tuple[dict[str, list[tuple[int, Any]]], int]:
        """Parse UE2 FPropertyTag sequence starting at pos up to end."""
        data = self.data
        names = self.names

        if obj_flags & RF_HAS_STACK:
            _, pos = read_compact_index(data, pos)  # Node
            _, pos = read_compact_index(data, pos)  # StateNode
            pos += 8  # ProbeMask uint64
            pos += 4  # LatentAction uint32
            _, pos = read_compact_index(data, pos)  # Offset

        props: dict[str, list[tuple[int, Any]]] = {}
        size_table = {0: 1, 1: 2, 2: 4, 3: 12, 4: 16}

        while pos < end:
            name_idx, pos = read_compact_index(data, pos)
            if name_idx < 0 or name_idx >= len(names):
                break
            pname = names[name_idx]
            if pname == "None":
                break
            if pos >= end:
                break

            info = data[pos]
            pos += 1
            ptype = info & 0x0F
            psize_code = (info >> 4) & 0x07
            array_flag = (info >> 7) & 0x01

            struct_name = None
            if ptype == 10:  # StructProperty
                sname_idx, pos = read_compact_index(data, pos)
                struct_name = names[sname_idx] if 0 <= sname_idx < len(names) else ""

            if psize_code in size_table:
                psize = size_table[psize_code]
            elif psize_code == 5:
                psize = data[pos]
                pos += 1
            elif psize_code == 6:
                psize = struct.unpack_from("<H", data, pos)[0]
                pos += 2
            elif psize_code == 7:
                psize = struct.unpack_from("<I", data, pos)[0]
                pos += 4
            else:
                break

            arr_idx = 0
            if array_flag and ptype != 3:
                b = data[pos]
                pos += 1
                if b < 0x80:
                    arr_idx = b
                elif b < 0xC0:
                    arr_idx = ((b & 0x3F) << 8) | data[pos]
                    pos += 1
                else:
                    arr_idx = (
                        ((b & 0x3F) << 24)
                        | (data[pos] << 16)
                        | (data[pos + 1] << 8)
                        | data[pos + 2]
                    )
                    pos += 3

            if ptype == 3:  # BoolProperty: bit 7 IS the value, payload size is 0
                val: Any = bool(array_flag)
                psize = 0
            else:
                raw = data[pos : pos + psize]
                if ptype == 1:  # ByteProperty
                    val = raw[0] if len(raw) >= 1 else 0
                elif ptype == 2:  # IntProperty
                    val = struct.unpack_from("<i", raw, 0)[0] if len(raw) >= 4 else 0
                elif ptype == 4:  # FloatProperty
                    val = struct.unpack_from("<f", raw, 0)[0] if len(raw) >= 4 else 0.0
                elif ptype == 5:  # ObjectProperty
                    val, _ = read_compact_index(raw, 0)
                elif ptype == 6:  # NameProperty
                    ni, _ = read_compact_index(raw, 0)
                    val = names[ni] if 0 <= ni < len(names) else ""
                elif ptype == 13:  # StrProperty
                    val, _ = read_fstring(raw, 0, self.version)
                else:
                    val = (ptype, struct_name, raw)
                pos += psize

            props.setdefault(pname, []).append((arr_idx, val))

        return props, pos


def _decode_dxt_color_blocks(
    raw: bytes, width: int, height: int, block_bytes: int, color_offset: int, force_4color: bool
) -> np.ndarray:
    """Vectorized DXT1/DXT3/DXT5 color decoder returning (height, width, 3) uint8."""
    bx = max(1, (width + 3) // 4)
    by = max(1, (height + 3) // 4)
    needed = bx * by * block_bytes
    if len(raw) < needed:
        raw = raw + b"\x00" * (needed - len(raw))

    arr = np.frombuffer(raw[:needed], dtype=np.uint8).reshape(by, bx, block_bytes)
    c_bytes = arr[:, :, color_offset : color_offset + 8]

    c0 = c_bytes[:, :, 0].astype(np.uint16) | (c_bytes[:, :, 1].astype(np.uint16) << 8)
    c1 = c_bytes[:, :, 2].astype(np.uint16) | (c_bytes[:, :, 3].astype(np.uint16) << 8)

    # Expand RGB565 -> RGB888
    r0 = ((c0 >> 11) & 0x1F).astype(np.int32)
    g0 = ((c0 >> 5) & 0x3F).astype(np.int32)
    b0 = (c0 & 0x1F).astype(np.int32)
    r0 = (r0 << 3) | (r0 >> 2)
    g0 = (g0 << 2) | (g0 >> 4)
    b0 = (b0 << 3) | (b0 >> 2)

    r1 = ((c1 >> 11) & 0x1F).astype(np.int32)
    g1 = ((c1 >> 5) & 0x3F).astype(np.int32)
    b1 = (c1 & 0x1F).astype(np.int32)
    r1 = (r1 << 3) | (r1 >> 2)
    g1 = (g1 << 2) | (g1 >> 4)
    b1 = (b1 << 3) | (b1 >> 2)

    use_4 = np.ones_like(c0, dtype=bool) if force_4color else (c0 > c1)

    r2 = np.where(use_4, (2 * r0 + r1) // 3, (r0 + r1) // 2)
    g2 = np.where(use_4, (2 * g0 + g1) // 3, (g0 + g1) // 2)
    b2 = np.where(use_4, (2 * b0 + b1) // 3, (b0 + b1) // 2)

    r3 = np.where(use_4, (r0 + 2 * r1) // 3, 0)
    g3 = np.where(use_4, (g0 + 2 * g1) // 3, 0)
    b3 = np.where(use_4, (b0 + 2 * b1) // 3, 0)

    # Palette shape: (by, bx, 4, 3)
    pal = np.stack(
        [
            np.stack([r0, g0, b0], axis=-1),
            np.stack([r1, g1, b1], axis=-1),
            np.stack([r2, g2, b2], axis=-1),
            np.stack([r3, g3, b3], axis=-1),
        ],
        axis=2,
    ).astype(np.uint8)

    lut = (
        c_bytes[:, :, 4].astype(np.uint32)
        | (c_bytes[:, :, 5].astype(np.uint32) << 8)
        | (c_bytes[:, :, 6].astype(np.uint32) << 16)
        | (c_bytes[:, :, 7].astype(np.uint32) << 24)
    )
    # Extract 16 2-bit indices per block -> (by, bx, 16)
    shifts = np.arange(0, 32, 2, dtype=np.uint32)
    idx = (lut[:, :, None] >> shifts[None, None, :]) & 0x03

    # Gather colors: (by, bx, 16, 3)
    by_idx = np.arange(by)[:, None, None]
    bx_idx = np.arange(bx)[None, :, None]
    pixels = pal[by_idx, bx_idx, idx]  # (by, bx, 16, 3)
    pixels = pixels.reshape(by, bx, 4, 4, 3).transpose(0, 2, 1, 3, 4).reshape(by * 4, bx * 4, 3)
    return pixels[:height, :width, :]


def _read_palette_colors(pkg: UE2Package, pal_ref: int) -> np.ndarray:
    """Read a UE2 Palette export into (256, 3) uint8 RGB array."""
    if pal_ref <= 0 or pal_ref > len(pkg.exports):
        raise ValueError(f"Invalid palette export ref: {pal_ref}")
    exp = pkg.exports[pal_ref - 1]
    start, end = exp[6], exp[6] + exp[5]
    _, pos = pkg.read_properties(start, end, exp[4])
    cnt, pos = read_compact_index(pkg.data, pos)
    cnt = max(0, min(cnt, 256))
    raw = pkg.data[pos : pos + cnt * 4]
    arr = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 4)
    out = np.zeros((256, 3), dtype=np.uint8)
    out[: len(arr)] = arr[:, :3]
    return out


def decode_texture_export(pkg: UE2Package, exp_idx_1based: int) -> Tuple[Image.Image, dict]:
    """Decode mipmap 0 of a UE2 Texture export into an RGB PIL.Image."""
    exp = pkg.exports[exp_idx_1based - 1]
    cls = pkg.class_name(exp[0])
    if cls.lower() != "texture":
        raise ValueError(f"Export #{exp_idx_1based} is {cls}, not Texture")

    start, end = exp[6], exp[6] + exp[5]
    props, pos = pkg.read_properties(start, end, exp[4])

    fmt = int(props["Format"][0][1]) if "Format" in props else TEXF_P8
    mip_cnt, pos = read_compact_index(pkg.data, pos)
    if mip_cnt <= 0:
        raise ValueError(f"Texture #{exp_idx_1based} ({exp[3]}) has 0 mipmaps")

    chosen = None
    for _ in range(mip_cnt):
        if pos >= end:
            break
        if pkg.version >= 63:
            _lazy_off = struct.unpack_from("<I", pkg.data, pos)[0]
            pos += 4
        data_size, pos = read_compact_index(pkg.data, pos)
        raw = pkg.data[pos : pos + max(0, data_size)]
        pos += max(0, data_size)
        w, h, ub, vb = struct.unpack_from("<IIBB", pkg.data, pos)
        pos += 10
        if data_size > 0 and w > 0 and h > 0 and chosen is None:
            chosen = (w, h, raw)
            break

    if chosen is None:
        raise ValueError(f"Texture #{exp_idx_1based} ({exp[3]}) has no valid mipmap data")

    w, h, raw = chosen
    if fmt == TEXF_DXT1:
        rgb = _decode_dxt_color_blocks(raw, w, h, block_bytes=8, color_offset=0, force_4color=False)
    elif fmt == TEXF_DXT3:
        rgb = _decode_dxt_color_blocks(raw, w, h, block_bytes=16, color_offset=8, force_4color=True)
    elif fmt == TEXF_DXT5:
        rgb = _decode_dxt_color_blocks(raw, w, h, block_bytes=16, color_offset=8, force_4color=True)
    elif fmt == TEXF_RGBA8:
        expected = w * h * 4
        buf = raw[:expected] if len(raw) >= expected else raw + b"\x00" * (expected - len(raw))
        bgra = np.frombuffer(buf, dtype=np.uint8).reshape(h, w, 4)
        rgb = bgra[:, :, [2, 1, 0]]
    elif fmt == TEXF_RGBA7:
        expected = w * h * 4
        buf = raw[:expected] if len(raw) >= expected else raw + b"\x00" * (expected - len(raw))
        bgra7 = np.frombuffer(buf, dtype=np.uint8).reshape(h, w, 4)
        rgb = np.clip(bgra7[:, :, [2, 1, 0]].astype(np.uint16) << 1, 0, 255).astype(np.uint8)
    elif fmt == TEXF_RGB8:
        expected = w * h * 3
        buf = raw[:expected] if len(raw) >= expected else raw + b"\x00" * (expected - len(raw))
        bgr = np.frombuffer(buf, dtype=np.uint8).reshape(h, w, 3)
        rgb = bgr[:, :, [2, 1, 0]]
    elif fmt == TEXF_P8:
        if "Palette" not in props:
            raise ValueError(f"P8 texture #{exp_idx_1based} missing Palette property")
        pal_ref = int(props["Palette"][0][1])
        pal = _read_palette_colors(pkg, pal_ref)
        expected = w * h
        buf = raw[:expected] if len(raw) >= expected else raw + b"\x00" * (expected - len(raw))
        indices = np.frombuffer(buf, dtype=np.uint8).reshape(h, w)
        rgb = pal[indices]
    elif fmt == TEXF_L8:
        expected = w * h
        buf = raw[:expected] if len(raw) >= expected else raw + b"\x00" * (expected - len(raw))
        gray = np.frombuffer(buf, dtype=np.uint8).reshape(h, w)
        rgb = np.stack([gray, gray, gray], axis=-1)
    elif fmt == TEXF_G16:
        expected = w * h * 2
        buf = raw[:expected] if len(raw) >= expected else raw + b"\x00" * (expected - len(raw))
        gray16 = np.frombuffer(buf, dtype=np.uint16).reshape(h, w)
        gray = (gray16 >> 8).astype(np.uint8)
        rgb = np.stack([gray, gray, gray], axis=-1)
    else:
        raise ValueError(f"Unsupported texture format {fmt} ({TEXF_NAMES.get(fmt, '?')}) in {exp[3]}")

    img = Image.fromarray(rgb, mode="RGB")
    meta = {
        "texture_name": exp[3],
        "format": TEXF_NAMES.get(fmt, str(fmt)),
        "width": w,
        "height": h,
    }
    return img, meta


def analyze_image_quality(img: Image.Image) -> dict:
    """Compute basic quality metrics to flag blank, solid, or tiny previews."""
    rgb = img.convert("RGB")
    w, h = rgb.size
    arr = np.asarray(rgb, dtype=np.float32)
    rgb_std = float(np.mean(np.std(arr, axis=(0, 1))))

    # Quantize colors to 4-bit/channel to detect mostly-solid banners/blanks
    q = (arr.astype(np.uint8) >> 4).reshape(-1, 3)
    packed = (q[:, 0].astype(np.uint16) << 8) | (q[:, 1].astype(np.uint16) << 4) | q[:, 2].astype(np.uint16)
    _, counts = np.unique(packed, return_counts=True)
    dominant_ratio = float(counts.max() / max(1, packed.size))

    issue = None
    if min(w, h) < 128:
        issue = f"tiny_resolution ({w}x{h})"
    elif rgb_std < 8.0:
        issue = f"blank_or_solid (std={rgb_std:.2f})"

    return {
        "width": w,
        "height": h,
        "rgb_std": round(rgb_std, 2),
        "dominant_ratio": round(dominant_ratio, 3),
        "quality_ok": issue is None,
        "quality_issue": issue,
    }


def _resolve_material_to_image(
    pkg: UE2Package,
    ref: int,
    external_pkg_resolver: Optional[Callable[[str], Optional[UE2Package]]],
    visited: Optional[set[tuple[str, int]]] = None,
) -> Optional[Tuple[Image.Image, dict]]:
    """Recursively resolve a UE2 Material reference to a decoded Texture image."""
    if ref == 0:
        return None
    if visited is None:
        visited = set()

    if ref < 0:
        if external_pkg_resolver is None:
            return None
        pkg_name, obj_name = pkg.import_root_package_and_name(ref)
        ext_pkg = external_pkg_resolver(pkg_name)
        if ext_pkg is None:
            return None
        ext_idx = ext_pkg.find_export_by_name(obj_name)
        if ext_idx is None:
            return None
        res = _resolve_material_to_image(ext_pkg, ext_idx, external_pkg_resolver, visited)
        if res is not None:
            res[1]["external_package"] = pkg_name
        return res

    key = (str(pkg.path), ref)
    if key in visited:
        return None
    visited.add(key)

    if ref > len(pkg.exports):
        return None

    exp = pkg.exports[ref - 1]
    cls = pkg.class_name(exp[0]).lower()

    if cls == "texture":
        try:
            img, meta = decode_texture_export(pkg, ref)
            return img, meta
        except Exception:
            return None

    props, _ = pkg.read_properties(exp[6], exp[6] + exp[5], exp[4])

    if cls == "materialsequence":
        if "SequenceItems" in props:
            raw = props["SequenceItems"][0][1][2]
            cnt, p = read_compact_index(raw, 0)
            best_fallback = None
            for _ in range(max(0, cnt)):
                # Read FPropertyTag list directly from raw ArrayProperty buffer
                item_props, p = _read_props_from_buf(raw, p, len(raw), pkg.names, pkg.version)
                if "Material" in item_props:
                    mat_ref = int(item_props["Material"][0][1])
                    res = _resolve_material_to_image(pkg, mat_ref, external_pkg_resolver, visited)
                    if res is not None:
                        q = analyze_image_quality(res[0])
                        if q["quality_ok"]:
                            return res
                        if best_fallback is None:
                            best_fallback = res
            if best_fallback is not None:
                return best_fallback

    if cls == "materialswitch":
        if "Materials" in props:
            raw = props["Materials"][0][1][2]
            cnt, p = read_compact_index(raw, 0)
            for _ in range(max(0, cnt)):
                if p >= len(raw):
                    break
                mat_ref, p = read_compact_index(raw, p)
                res = _resolve_material_to_image(pkg, mat_ref, external_pkg_resolver, visited)
                if res is not None:
                    return res

    candidate_keys = {
        "shader": ("Diffuse", "SelfIllumination", "FallbackMaterial"),
        "combiner": ("Material1", "Material2", "FallbackMaterial"),
    }.get(cls, ("Material", "FallbackMaterial", "Diffuse"))

    for k in candidate_keys:
        if k in props:
            sub_ref = int(props[k][0][1])
            res = _resolve_material_to_image(pkg, sub_ref, external_pkg_resolver, visited)
            if res is not None:
                return res

    return None


def _read_props_from_buf(
    buf: bytes, pos: int, end: int, names: list[str], version: int
) -> Tuple[dict[str, list[tuple[int, Any]]], int]:
    """Helper to read an inline FPropertyTag struct list (e.g. inside MaterialSequenceItem)."""
    props: dict[str, list[tuple[int, Any]]] = {}
    size_table = {0: 1, 1: 2, 2: 4, 3: 12, 4: 16}
    while pos < end:
        name_idx, pos = read_compact_index(buf, pos)
        if name_idx < 0 or name_idx >= len(names):
            break
        pname = names[name_idx]
        if pname == "None":
            break
        info = buf[pos]
        pos += 1
        ptype = info & 0x0F
        psize_code = (info >> 4) & 0x07
        array_flag = (info >> 7) & 0x01
        if ptype == 10:
            _, pos = read_compact_index(buf, pos)
        if psize_code in size_table:
            psize = size_table[psize_code]
        elif psize_code == 5:
            psize = buf[pos]
            pos += 1
        elif psize_code == 6:
            psize = struct.unpack_from("<H", buf, pos)[0]
            pos += 2
        elif psize_code == 7:
            psize = struct.unpack_from("<I", buf, pos)[0]
            pos += 4
        else:
            break
        arr_idx = 0
        if array_flag and ptype != 3:
            b = buf[pos]
            pos += 1
            if b < 0x80:
                arr_idx = b
            elif b < 0xC0:
                arr_idx = ((b & 0x3F) << 8) | buf[pos]
                pos += 1
            else:
                arr_idx = (
                    ((b & 0x3F) << 24)
                    | (buf[pos] << 16)
                    | (buf[pos + 1] << 8)
                    | buf[pos + 2]
                )
                pos += 3
        if ptype == 3:
            val: Any = bool(array_flag)
            psize = 0
        else:
            raw = buf[pos : pos + psize]
            if ptype == 1:
                val = raw[0] if len(raw) >= 1 else 0
            elif ptype == 2:
                val = struct.unpack_from("<i", raw, 0)[0] if len(raw) >= 4 else 0
            elif ptype == 5:
                val, _ = read_compact_index(raw, 0)
            elif ptype == 6:
                ni, _ = read_compact_index(raw, 0)
                val = names[ni] if 0 <= ni < len(names) else ""
            else:
                val = (ptype, raw)
            pos += psize
        props.setdefault(pname, []).append((arr_idx, val))
    return props, pos


def extract_map_screenshot(
    ut2_path: str | Path,
    external_pkg_resolver: Optional[Callable[[str], Optional[UE2Package]]] = None,
) -> Optional[Tuple[Image.Image, dict]]:
    """Extract embedded map preview screenshot from a .ut2 file."""
    pkg = UE2Package(ut2_path)

    # 1. Primary: LevelSummary.Screenshot, fallback LevelInfo.Screenshot
    for cls_name in ("LevelSummary", "LevelInfo"):
        for idx in pkg.find_exports_by_class(cls_name):
            exp = pkg.exports[idx - 1]
            props, _ = pkg.read_properties(exp[6], exp[6] + exp[5], exp[4])
            if "Screenshot" in props:
                sc_ref = int(props["Screenshot"][0][1])
                res = _resolve_material_to_image(pkg, sc_ref, external_pkg_resolver)
                if res is not None:
                    img, meta = res
                    meta["extraction_method"] = (
                        "embedded_external_tex" if "external_package" in meta else "embedded"
                    )
                    meta["source_class"] = cls_name
                    return img, meta

    # 2. Secondary heuristic: look in MyLevel exports for screenshot/preview material/texture
    exact_names = {"screenshot", "screenie", "preview", "mapshot", "shot1"}
    candidates: list[tuple[int, int]] = []
    for i, exp in enumerate(pkg.exports):
        cls = pkg.class_name(exp[0]).lower()
        if cls not in ("texture", "materialsequence", "shader", "combiner", "finalblend"):
            continue
        ename = exp[3].lower()
        if ename in exact_names:
            candidates.append((0, i + 1))
        elif "screenshot" in ename or "preview" in ename or "screenie" in ename:
            candidates.append((1, i + 1))

    candidates.sort(key=lambda x: x[0])
    for _, idx in candidates:
        res = _resolve_material_to_image(pkg, idx, external_pkg_resolver)
        if res is not None:
            img, meta = res
            w, h = img.size
            if w >= 128 and h >= 128:
                meta["extraction_method"] = "mylevel_heuristic"
                return img, meta

    return None
