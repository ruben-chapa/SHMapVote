"""One-click add-on map screenshot packager for SHMapVote_v1.

Scans a drop folder (or a server Maps/ directory) for .ut2, .ut2.uz2, and
image files (.png/.jpg/.bmp/.tga), extracts embedded map screenshots where
needed, compiles a versioned SHMapPack_Addon_vN.u + .u.uz2 package, and
generates a self-contained SHMapPack_Addon_vN_Bundle.zip with automated
Windows and Linux installers.
"""

from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

from ue2_extract import UE2Package, decompress_uz2, extract_map_screenshot  # noqa: E402
from build_pack import build_pack  # noqa: E402

IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".bmp", ".tga"}


def detect_ut2004_root(explicit_root: Path | None) -> Path:
    if explicit_root is not None:
        if not (explicit_root / "System" / "UCC.exe").is_file():
            raise FileNotFoundError(f"System/UCC.exe not found under {explicit_root}")
        return explicit_root.resolve()

    candidates: list[Path] = []
    for p in [Path.cwd(), SCRIPT_DIR, *SCRIPT_DIR.parents]:
        candidates.append(p)
    candidates.append(Path(r"C:\UnrealTournament2004"))

    for c in candidates:
        if (c / "System" / "UCC.exe").is_file():
            return c.resolve()

    raise FileNotFoundError("Could not locate UT2004 root containing System/UCC.exe. Pass --ut2004-root <path>.")


def default_input_dir() -> Path:
    # Bundle Tools/ layout: AddMaps lives next to add_maps.py
    if (SCRIPT_DIR / "AddMaps").is_dir():
        return SCRIPT_DIR / "AddMaps"
    # Dev layout: AddMaps lives in parent SHMapVote/AddMaps
    return SCRIPT_DIR.parent / "AddMaps"


def default_dist_dir() -> Path:
    # Bundle Tools/ layout: output into Bundle/AddonBundles or Tools/out
    if (SCRIPT_DIR / "make.ini").is_file() and (SCRIPT_DIR.parent / "install.ps1").is_file():
        return SCRIPT_DIR / "out"
    return SCRIPT_DIR.parent / "dist"


def find_make_ini() -> Path:
    for cand in [SCRIPT_DIR / "make.ini", SCRIPT_DIR.parent / "make.ini"]:
        if cand.is_file():
            return cand
    raise FileNotFoundError("Could not locate make.ini next to add_maps.py or in parent directory.")


def collect_existing_pack_maps(root: Path) -> set[str]:
    """Read MapName entries already compiled into existing SHMapPack_* sources or .u files."""
    existing: set[str] = set()
    pat = re.compile(r'Entries\(\d+\)=\(MapName="([^"]+)"', re.IGNORECASE)
    for pack_dir in root.glob("SHMapPack_*"):
        if not pack_dir.is_dir():
            continue
        cls_dir = pack_dir / "Classes"
        if not cls_dir.is_dir():
            continue
        for uc in cls_dir.glob("*.uc"):
            txt = uc.read_text(encoding="latin1", errors="ignore")
            for m in pat.finditer(txt):
                existing.add(m.group(1).lower())

    sys_dir = root / "System"
    if sys_dir.is_dir():
        bin_pat = re.compile(rb'[A-Za-z]{1,6}-[^\x00\r\n]{2,90}')
        for ufile in sys_dir.glob("SHMapPack_*.u"):
            raw = ufile.read_bytes()
            for m in bin_pat.finditer(raw):
                s = m.group(0).decode("latin1", errors="ignore").strip()
                if s:
                    existing.add(s.lower())
    return existing


def next_addon_pack_name(root: Path, sys_dir: Path, dist_dir: Path) -> str:
    idx = 1
    while True:
        cand = f"SHMapPack_Addon_v{idx}"
        if (
            not (root / cand).exists()
            and not (sys_dir / f"{cand}.u").exists()
            and not (dist_dir / f"{cand}_Bundle.zip").exists()
        ):
            return cand
        idx += 1


def make_utx_resolver(root: Path):
    tex_dirs = [root / "Textures", root / "Cache"]
    cache: dict[str, UE2Package | None] = {}
    utx_index: dict[str, Path] = {}
    for td in tex_dirs:
        if td.is_dir():
            for p in td.glob("*.utx"):
                utx_index.setdefault(p.stem.lower(), p)

    def resolver(pkg_name: str):
        key = pkg_name.lower()
        if key in cache:
            return cache[key]
        path = utx_index.get(key)
        if path is None:
            cache[key] = None
            return None
        try:
            pkg = UE2Package(path)
        except Exception:
            pkg = None
        cache[key] = pkg
        return pkg

    return resolver


def map_stem_from_path(p: Path) -> tuple[str, str]:
    """Return (kind, map_name) for .png/.ut2/.ut2.uz2 files."""
    name = p.name
    low = name.lower()
    if low.endswith(".ut2.uz2"):
        return ("uz2", name[:-8])
    if low.endswith(".ut2"):
        return ("ut2", name[:-4])
    if p.suffix.lower() in IMAGE_EXTS:
        return ("img", p.stem)
    return ("other", "")


def generate_addon_installers(
    bundle_dir: Path,
    pack_name: str,
    class_name: str,
    map_names: list[str],
) -> None:
    preview_ref = f"{pack_name}.{class_name}"
    srv_pkg_line = f"ServerPackages={pack_name}"
    preview_line = f"PreviewPacks={preview_ref}"

    install_bat = """@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
if "%~1"=="" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%install.ps1"
    echo.
    pause
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%install.ps1" %*
)
endlocal
"""
    (bundle_dir / "install.bat").write_text(install_bat, encoding="ascii", newline="\r\n")

    install_ps1 = f"""param(
    [string]$ServerDir = "",
    [string]$IniName = "UT2004.ini",
    [string]$RedirectDir = "",
    [switch]$Uninstall,
    [switch]$DryRun,
    [switch]$Yes
)

$ErrorActionPreference = "Stop"

$BundleRoot = $PSScriptRoot
$BundleSys = Join-Path $BundleRoot "System"
$BundleRedirect = Join-Path $BundleRoot "Redirect"

$PackName = "{pack_name}"
$PackFile = "{pack_name}.u"
$UzFile = "{pack_name}.u.uz2"
$SrvPkgLine = "{srv_pkg_line}"
$PreviewLine = "{preview_line}"

function Resolve-ServerDir {{
    param([string]$InputDir, [string]$IniFile)
    if ($InputDir -ne "") {{ return (Resolve-Path $InputDir).Path }}
    foreach ($c in @((Get-Location).Path, (Split-Path -Parent $BundleRoot), "C:\\UnrealTournament2004")) {{
        if ($c -and (Test-Path (Join-Path $c "System\\$IniFile"))) {{ return (Resolve-Path $c).Path }}
    }}
    if ($Yes) {{ throw "Could not auto-detect UT2004 server directory. Pass -ServerDir <path>." }}
    $p = Read-Host "Enter your UT2004 server root folder (containing System\\$IniFile)"
    if (-not $p) {{ throw "No server directory provided." }}
    return (Resolve-Path $p).Path
}}

function Update-IniSectionLine {{
    param(
        [string]$IniPath,
        [string]$SectionHeader,
        [string]$TargetLine,
        [bool]$RemoveMode,
        [bool]$PreviewOnly
    )
    $raw = [System.IO.File]::ReadAllText($IniPath, [System.Text.Encoding]::GetEncoding(1252))
    $newline = if ($raw.Contains("`r`n")) {{ "`r`n" }} else {{ "`n" }}
    $lines = $raw -split "\\r?\\n"
    $out = New-Object System.Collections.Generic.List[string]
    $inSec = $false
    $foundSec = $false
    $seenTarget = $false

    for ($i = 0; $i -lt $lines.Length; $i++) {{
        $line = $lines[$i]
        if ($i -eq ($lines.Length - 1) -and $line -eq "" -and $raw.EndsWith("`n")) {{ continue }}
        $trimmed = $line.Trim()
        if ($trimmed -match '^\\[.*\\]$') {{
            if ($inSec) {{
                if (-not $RemoveMode -and -not $seenTarget) {{ $out.Add($TargetLine) }}
                $inSec = $false
            }}
            if ($trimmed -ieq $SectionHeader) {{
                $inSec = $true
                $foundSec = $true
            }}
            $out.Add($line)
            continue
        }}
        if ($inSec -and $trimmed -ieq $TargetLine) {{
            $seenTarget = $true
            if ($RemoveMode) {{ continue }}
        }}
        $out.Add($line)
    }}

    if ($inSec) {{
        if (-not $RemoveMode -and -not $seenTarget) {{ $out.Add($TargetLine) }}
    }} elseif (-not $foundSec -and -not $RemoveMode) {{
        $out.Add("")
        $out.Add($SectionHeader)
        $out.Add($TargetLine)
    }}

    $newText = [string]::Join($newline, $out) + $newline
    if (-not $PreviewOnly) {{
        $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $bak = "$IniPath.bak.$stamp"
        Copy-Item -Path $IniPath -Destination $bak -Force
        [System.IO.File]::WriteAllText($IniPath, $newText, [System.Text.Encoding]::GetEncoding(1252))
        return $bak
    }}
    return "(dry-run)"
}}

Write-Host "==========================================" -ForegroundColor Cyan
if ($Uninstall) {{
    Write-Host " $PackName - Add-On Uninstall" -ForegroundColor Cyan
}} else {{
    Write-Host " $PackName - Add-On Installer" -ForegroundColor Cyan
}}
Write-Host "==========================================" -ForegroundColor Cyan

$TargetRoot = Resolve-ServerDir -InputDir $ServerDir -IniFile $IniName
$TargetSys = Join-Path $TargetRoot "System"
$TargetIni = Join-Path $TargetSys $IniName
$TargetSHIni = Join-Path $TargetSys "SHMapVote.ini"

if (-not (Test-Path $TargetSys)) {{ throw "Missing System folder: $TargetSys" }}
if (-not (Test-Path $TargetIni)) {{ throw "Missing INI file: $TargetIni" }}

Write-Host "Target Server : $TargetRoot"
Write-Host "Target INI    : $TargetIni"
if ($DryRun) {{ Write-Host "Mode          : DRY RUN" -ForegroundColor Yellow }}

# Adding the section here would make the SHMapVote installer skip moving the old settings
if (-not $Uninstall -and (-not (Test-Path $TargetSHIni) -or
        [System.IO.File]::ReadAllText($TargetSHIni, [System.Text.Encoding]::GetEncoding(1252)) -notmatch '(?im)^\\s*\\[Settings SHMapVoteSettings\\]')) {{
    Write-Host "System\\SHMapVote.ini is missing or has no [Settings SHMapVoteSettings] section." -ForegroundColor Red
    Write-Host "Install or upgrade SHMapVote first (run its installer, or do the one-time hand upgrade" -ForegroundColor Red
    Write-Host "in its README_ADMIN.md), then run this installer again. Nothing was changed." -ForegroundColor Red
    exit 1
}}

if (-not $Yes -and -not $DryRun) {{
    $ans = Read-Host "Proceed? [Y/n]"
    if ($ans -ne "" -and $ans -notmatch '^[Yy]') {{ Write-Host "Cancelled."; exit 0 }}
}}

if ($Uninstall) {{
    # Only add-on installers from before SHMapVoteServerActor added the packages itself wrote this line
    $bak1 = Update-IniSectionLine -IniPath $TargetIni -SectionHeader "[Engine.GameEngine]" -TargetLine $SrvPkgLine -RemoveMode $true -PreviewOnly ([bool]$DryRun)
    Write-Host "[1/3] Removed $SrvPkgLine from $IniName (backup: $bak1)" -ForegroundColor Green
    if (Test-Path $TargetSHIni) {{
        $bak2 = Update-IniSectionLine -IniPath $TargetSHIni -SectionHeader "[Settings SHMapVoteSettings]" -TargetLine $PreviewLine -RemoveMode $true -PreviewOnly ([bool]$DryRun)
        Write-Host "[2/3] Removed $PreviewLine from SHMapVote.ini (backup: $bak2)" -ForegroundColor Green
    }}
    $dstPkg = Join-Path $TargetSys $PackFile
    if (Test-Path $dstPkg) {{
        if (-not $DryRun) {{ Remove-Item $dstPkg -Force }}
        Write-Host "[3/3] Removed $dstPkg" -ForegroundColor Green
    }}
    Write-Host "`nUninstall complete." -ForegroundColor Cyan
    exit 0
}}

$srcPkg = Join-Path $BundleSys $PackFile
$dstPkg = Join-Path $TargetSys $PackFile
if (-not (Test-Path $srcPkg)) {{ throw "Missing bundle file: $srcPkg" }}
if (-not $DryRun) {{ Copy-Item -Path $srcPkg -Destination $dstPkg -Force }}
Write-Host "[1/3] Copied $PackFile -> $dstPkg" -ForegroundColor Green

# No ServerPackages line: SHMapVoteServerActor puts every PreviewPacks package on the download list
$bak2 = Update-IniSectionLine -IniPath $TargetSHIni -SectionHeader "[Settings SHMapVoteSettings]" -TargetLine $PreviewLine -RemoveMode $false -PreviewOnly ([bool]$DryRun)
Write-Host "[2/3] Updated SHMapVote.ini with $PreviewLine (backup: $bak2)" -ForegroundColor Green

if ($RedirectDir -ne "") {{
    if (-not (Test-Path $RedirectDir) -and -not $DryRun) {{ New-Item -ItemType Directory -Force -Path $RedirectDir | Out-Null }}
    $srcUz = Join-Path $BundleRedirect $UzFile
    $dstUz = Join-Path $RedirectDir $UzFile
    if (-not $DryRun) {{ Copy-Item -Path $srcUz -Destination $dstUz -Force }}
    Write-Host "[3/3] Copied $UzFile -> $dstUz" -ForegroundColor Green
}} else {{
    Write-Host "[3/3] Upload Redirect\\$UzFile to your HTTP redirect server and restart the server." -ForegroundColor Yellow
}}

Write-Host "`nDone! Restart your UT2004 server to load $PackName." -ForegroundColor Cyan
"""
    (bundle_dir / "install.ps1").write_text(install_ps1, encoding="utf-8", newline="\r\n")

    install_sh = f"""#!/usr/bin/env bash
set -euo pipefail

BUNDLE_DIR="$(cd "$(dirname "${{BASH_SOURCE[0]}}")" && pwd)"
BUNDLE_SYS="$BUNDLE_DIR/System"
BUNDLE_REDIRECT="$BUNDLE_DIR/Redirect"

PACK_NAME="{pack_name}"
PACK_FILE="{pack_name}.u"
UZ_FILE="{pack_name}.u.uz2"
SRV_PKG_LINE="{srv_pkg_line}"
PREVIEW_LINE="{preview_line}"

SERVER_DIR=""
INI_NAME="UT2004.ini"
REDIRECT_DIR=""
UNINSTALL=0
DRY_RUN=0
ASSUME_YES=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --server-dir)   SERVER_DIR="${{2:-}}"; shift 2 ;;
    --ini)          INI_NAME="${{2:-}}"; shift 2 ;;
    --redirect-dir) REDIRECT_DIR="${{2:-}}"; shift 2 ;;
    --uninstall)    UNINSTALL=1; shift ;;
    --dry-run)      DRY_RUN=1; shift ;;
    --yes|-y)       ASSUME_YES=1; shift ;;
    -h|--help)
      echo "Usage: $0 [--server-dir <path>] [--ini <UT2004.ini>] [--redirect-dir <path>] [--uninstall] [--dry-run] [--yes]"
      exit 0
      ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

detect_server_dir() {{
  if [[ -n "$SERVER_DIR" ]]; then echo "$SERVER_DIR"; return; fi
  for c in "$(pwd)" "$(dirname "$BUNDLE_DIR")" "/opt/ut2004" "$HOME/ut2004"; do
    if [[ -f "$c/System/$INI_NAME" ]]; then echo "$c"; return; fi
  done
  if [[ "$ASSUME_YES" -eq 1 ]]; then
    echo "Error: Could not auto-detect server dir. Pass --server-dir <path>." >&2
    exit 1
  fi
  read -r -p "Enter your UT2004 server root directory: " p
  [[ -n "$p" ]] || exit 1
  echo "$p"
}}

TARGET_ROOT="$(detect_server_dir)"
TARGET_SYS="$TARGET_ROOT/System"
TARGET_INI="$TARGET_SYS/$INI_NAME"
TARGET_SH_INI="$TARGET_SYS/SHMapVote.ini"

[[ -d "$TARGET_SYS" ]] || {{ echo "Missing System dir: $TARGET_SYS" >&2; exit 1; }}
[[ -f "$TARGET_INI" ]] || {{ echo "Missing INI: $TARGET_INI" >&2; exit 1; }}

echo "=========================================="
if [[ "$UNINSTALL" -eq 1 ]]; then
  echo " $PACK_NAME - Add-On Uninstall"
else
  echo " $PACK_NAME - Add-On Installer"
fi
echo "=========================================="
echo "Target Server : $TARGET_ROOT"
echo "Target INI    : $TARGET_INI"
[[ "$DRY_RUN" -eq 1 ]] && echo "Mode          : DRY RUN"

# Adding the section here would make the SHMapVote installer skip moving the old settings
if [[ "$UNINSTALL" -eq 0 ]] && ! grep -qi '^[[:space:]]*\\[Settings SHMapVoteSettings\\]' "$TARGET_SH_INI" 2>/dev/null; then
  echo "System/SHMapVote.ini is missing or has no [Settings SHMapVoteSettings] section." >&2
  echo "Install or upgrade SHMapVote first (run its installer, or do the one-time hand upgrade" >&2
  echo "in its README_ADMIN.md), then run this installer again. Nothing was changed." >&2
  exit 1
fi

if [[ "$ASSUME_YES" -eq 0 && "$DRY_RUN" -eq 0 ]]; then
  read -r -p "Proceed? [Y/n] " ans
  if [[ -n "$ans" && ! "$ans" =~ ^[Yy]$ ]]; then echo "Cancelled."; exit 0; fi
fi

patch_ini_line() {{
  local ini_path="$1"
  local section_hdr="$2"
  local target_line="$3"
  local remove_mode="$4"
  local tmp_file
  tmp_file="$(mktemp)"

  awk -v sec="$section_hdr" -v tgt="$target_line" -v rm_mode="$remove_mode" '
    BEGIN {{
      in_sec = 0; found_sec = 0; seen_tgt = 0; eol = "\\n"
      sec_l = tolower(sec); tgt_l = tolower(tgt)
    }}
    NR == 1 && /\\r$/ {{ eol = "\\r\\n" }}
    {{
      line = $0; sub(/\\r$/, "", line)
      t = line; gsub(/^[ \\t]+|[ \\t]+$/, "", t); tl = tolower(t)
      if (t ~ /^\\[.*\\]$/) {{
        if (in_sec == 1) {{
          if (rm_mode == 0 && seen_tgt == 0) printf "%s%s", tgt, eol
          in_sec = 0
        }}
        if (tl == sec_l) {{ in_sec = 1; found_sec = 1 }}
        printf "%s%s", line, eol
        next
      }}
      if (in_sec == 1 && tl == tgt_l) {{
        seen_tgt = 1
        if (rm_mode == 1) next
      }}
      printf "%s%s", line, eol
    }}
    END {{
      if (in_sec == 1) {{
        if (rm_mode == 0 && seen_tgt == 0) printf "%s%s", tgt, eol
      }} else if (found_sec == 0 && rm_mode == 0) {{
        printf "%s%s%s%s%s", eol, sec, eol, tgt, eol
      }}
    }}
  ' "$ini_path" > "$tmp_file"

  if [[ "$DRY_RUN" -eq 0 ]]; then
    local stamp bak
    stamp="$(date +%Y%m%d_%H%M%S)"
    bak="${{ini_path}}.bak.${{stamp}}"
    cp -p "$ini_path" "$bak"
    mv "$tmp_file" "$ini_path"
    echo "Backup saved  : $bak"
  else
    rm -f "$tmp_file"
  fi
}}

if [[ "$UNINSTALL" -eq 1 ]]; then
  # Only add-on installers from before SHMapVoteServerActor added the packages itself wrote this line
  patch_ini_line "$TARGET_INI" "[Engine.GameEngine]" "$SRV_PKG_LINE" 1
  echo "[1/3] Removed $SRV_PKG_LINE from $INI_NAME"
  if [[ -f "$TARGET_SH_INI" ]]; then
    patch_ini_line "$TARGET_SH_INI" "[Settings SHMapVoteSettings]" "$PREVIEW_LINE" 1
    echo "[2/3] Removed $PREVIEW_LINE from SHMapVote.ini"
  fi
  if [[ -f "$TARGET_SYS/$PACK_FILE" ]]; then
    [[ "$DRY_RUN" -eq 0 ]] && rm -f "$TARGET_SYS/$PACK_FILE"
    echo "[3/3] Removed $TARGET_SYS/$PACK_FILE"
  fi
  echo "Uninstall complete."
  exit 0
fi

[[ -f "$BUNDLE_SYS/$PACK_FILE" ]] || {{ echo "Missing bundle file: $BUNDLE_SYS/$PACK_FILE" >&2; exit 1; }}
[[ "$DRY_RUN" -eq 0 ]] && cp -f "$BUNDLE_SYS/$PACK_FILE" "$TARGET_SYS/$PACK_FILE"
echo "[1/3] Copied $PACK_FILE -> $TARGET_SYS/$PACK_FILE"

# No ServerPackages line: SHMapVoteServerActor puts every PreviewPacks package on the download list
patch_ini_line "$TARGET_SH_INI" "[Settings SHMapVoteSettings]" "$PREVIEW_LINE" 0
echo "[2/3] Updated SHMapVote.ini with $PREVIEW_LINE"

if [[ -n "$REDIRECT_DIR" ]]; then
  [[ "$DRY_RUN" -eq 0 ]] && mkdir -p "$REDIRECT_DIR"
  [[ "$DRY_RUN" -eq 0 ]] && cp -f "$BUNDLE_REDIRECT/$UZ_FILE" "$REDIRECT_DIR/$UZ_FILE"
  echo "[3/3] Copied $UZ_FILE -> $REDIRECT_DIR/$UZ_FILE"
else
  echo "[3/3] Upload Redirect/$UZ_FILE to your HTTP redirect server and restart the server."
fi

echo ""
echo "Done! Restart your UT2004 server to load $PACK_NAME."
"""
    with open(bundle_dir / "install.sh", "w", encoding="utf-8", newline="\n") as f:
        f.write(install_sh)

    map_list_md = "\n".join(f"- `{m}`" for m in map_names)
    readme = f"""# {pack_name} — Add-On Map Screenshot Pack

Adds **{len(map_names)}** map screenshot(s) to an existing `SHMapVote_v1` server without touching `SHMapPack_Bow_v1` (existing players do not re-download the Bow pack).

## Quick Install
- **Windows:** Unzip and double-click `install.bat` (or run `.\\install.ps1 -ServerDir "C:\\Path\\To\\UT2004"`).
- **Linux:** Unzip, `chmod +x install.sh`, and run `./install.sh --server-dir /path/to/ut2004`.
- Upload **`Redirect/{pack_name}.u.uz2`** to your HTTP redirect (or pass `-RedirectDir` / `--redirect-dir`) and restart the server.

## Clean Uninstall
- **Windows:** `.\\install.ps1 -ServerDir "C:\\Path\\To\\UT2004" -Uninstall`
- **Linux:** `./install.sh --server-dir /path/to/ut2004 --uninstall`

## Included Maps ({len(map_names)})
{map_list_md}
"""
    (bundle_dir / "README_ADDON.md").write_text(readme, encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description="Build turnkey SHMapVote add-on pack from maps or images")
    parser.add_argument("--input-dir", type=Path, default=default_input_dir(), help="Folder of .ut2, .ut2.uz2, and/or image files")
    parser.add_argument("--scan-maps-dir", type=Path, default=None, help="Optional UT2004 Maps/ folder to scan for maps missing from existing packs")
    parser.add_argument("--include-existing", action="store_true", help="With --scan-maps-dir, include maps already in existing packs")
    parser.add_argument("--ut2004-root", type=Path, default=None, help="Path to UT2004 install containing System/UCC.exe")
    parser.add_argument("--pack-name", default="", help="Override pack name (default: SHMapPack_Addon_vN)")
    parser.add_argument("--class-name", default="AddonPreviewPack")
    parser.add_argument("--tile-width", type=int, default=512)
    parser.add_argument("--tile-height", type=int, default=256)
    parser.add_argument("--atlas-size", type=int, default=1024)
    args = parser.parse_args()

    root = detect_ut2004_root(args.ut2004_root)
    sys_dir = root / "System"
    dist_dir = default_dist_dir()
    make_ini_path = find_make_ini()

    pack_name = args.pack_name.strip() or next_addon_pack_name(root, sys_dir, dist_dir)
    class_name = args.class_name.strip()

    existing_maps = collect_existing_pack_maps(root) if (args.scan_maps_dir and not args.include_existing) else set()
    utx_resolver = make_utx_resolver(root)

    candidates: dict[str, tuple[str, str, Path]] = {}
    sources = []
    if args.scan_maps_dir:
        if not args.scan_maps_dir.is_dir():
            raise FileNotFoundError(f"Maps dir not found: {args.scan_maps_dir}")
        sources.extend(sorted(args.scan_maps_dir.iterdir()))
    if args.input_dir.is_dir():
        sources.extend(sorted(args.input_dir.iterdir()))

    for p in sources:
        if not p.is_file():
            continue
        kind, mname = map_stem_from_path(p)
        if kind == "other" or not mname:
            continue
        key = mname.lower()
        if args.scan_maps_dir and p.parent == args.scan_maps_dir and key in existing_maps:
            continue
        prev = candidates.get(key)
        if prev is None or kind == "img" or (prev[0] == "uz2" and kind == "ut2"):
            candidates[key] = (kind, mname, p)

    if not candidates:
        print(f"No new maps or screenshots found in {args.input_dir}")
        return 1

    print(f"UT2004 Root : {root}")
    print(f"Building add-on pack {pack_name} from {len(candidates)} candidate(s)...")

    entries: list[tuple[str, Path]] = []
    no_embedded: list[str] = []
    failed: list[tuple[str, str]] = []

    with tempfile.TemporaryDirectory(prefix="shmap_addon_") as tmp_str:
        tmp_dir = Path(tmp_str)
        staging_imgs = tmp_dir / "imgs"
        staging_ut2 = tmp_dir / "ut2"
        staging_imgs.mkdir(parents=True, exist_ok=True)
        staging_ut2.mkdir(parents=True, exist_ok=True)

        for key in sorted(candidates.keys()):
            kind, mname, src_path = candidates[key]
            if kind == "img":
                entries.append((mname, src_path))
                print(f"  [IMG] {mname} <- {src_path.name}")
                continue

            try:
                ut2_path = src_path
                if kind == "uz2":
                    ut2_path = staging_ut2 / f"{mname}.ut2"
                    decompress_uz2(src_path, ut2_path)

                res = extract_map_screenshot(ut2_path, external_pkg_resolver=utx_resolver)
                if res is None:
                    no_embedded.append(mname)
                    print(f"  [SKIP - no embedded preview] {mname}")
                    continue

                img, meta = res
                out_png = staging_imgs / f"{mname}.png"
                img.convert("RGB").save(out_png)
                entries.append((mname, out_png))
                print(f"  [UT2] {mname} ({meta.get('extraction_method', 'embedded')}, {img.size[0]}x{img.size[1]})")
            except Exception as exc:
                failed.append((mname, str(exc)))
                print(f"  [ERR] {mname}: {exc}")

        if not entries:
            print("No screenshots could be extracted or loaded. Nothing to compile.")
            return 1

        summary = build_pack(
            entries=entries,
            pack_name=pack_name,
            class_name=class_name,
            output_root=root,
            tile_w=args.tile_width,
            tile_h=args.tile_height,
            atlas_size=args.atlas_size,
        )
        print(f"Generated {summary['sheets']} DDS sheet(s) for {summary['entries']} map(s).")

        base_make = make_ini_path.read_text(encoding="latin1")
        addon_make_lines = []
        added_pkg = False
        for line in base_make.splitlines():
            low_l = line.strip().lower()
            if low_l.startswith("editpackages=shmappack_bow_v2"):
                if (root / "SHMapPack_Bow_v2" / "Classes").is_dir():
                    addon_make_lines.append(line)
                addon_make_lines.append(f"EditPackages={pack_name}")
                added_pkg = True
            elif low_l.startswith("editpackages=shmappackbase"):
                if (root / "SHMapPackBase" / "Classes").is_dir():
                    addon_make_lines.append(line)
            elif low_l.startswith("editpackages=shmapvote_v5"):
                if (root / "SHMapVote_v5" / "Classes").is_dir():
                    addon_make_lines.append(line)
            else:
                addon_make_lines.append(line)
        if not added_pkg:
            addon_make_lines.append(f"EditPackages={pack_name}")

        temp_make_ini = tmp_dir / "make_addon.ini"
        temp_make_ini.write_text("\r\n".join(addon_make_lines) + "\r\n", encoding="latin1")

        for ext in (".u", ".u.uz2"):
            stale = sys_dir / f"{pack_name}{ext}"
            if stale.exists():
                stale.unlink()

        print(f"Compiling {pack_name}.u with UCC.exe...")
        mk = subprocess.run(
            [str(sys_dir / "UCC.exe"), "make", f"INI={temp_make_ini}"],
            cwd=str(sys_dir),
            capture_output=True,
            text=True,
        )
        if mk.returncode != 0 or not (sys_dir / f"{pack_name}.u").exists():
            print(mk.stdout)
            print(mk.stderr)
            raise RuntimeError(f"UCC make failed for {pack_name}")

        print(f"Compressing {pack_name}.u -> {pack_name}.u.uz2...")
        cp = subprocess.run(
            [str(sys_dir / "UCC.exe"), "compress", f"{pack_name}.u"],
            cwd=str(sys_dir),
            capture_output=True,
            text=True,
        )
        if cp.returncode != 0 or not (sys_dir / f"{pack_name}.u.uz2").exists():
            print(cp.stdout)
            print(cp.stderr)
            raise RuntimeError(f"UCC compress failed for {pack_name}")

        dist_dir.mkdir(parents=True, exist_ok=True)
        bundle_dir = tmp_dir / f"{pack_name}_Bundle"
        b_sys = bundle_dir / "System"
        b_red = bundle_dir / "Redirect"
        b_sys.mkdir(parents=True, exist_ok=True)
        b_red.mkdir(parents=True, exist_ok=True)

        shutil.copy2(sys_dir / f"{pack_name}.u", b_sys / f"{pack_name}.u")
        shutil.copy2(sys_dir / f"{pack_name}.u.uz2", b_red / f"{pack_name}.u.uz2")
        generate_addon_installers(bundle_dir, pack_name, class_name, [m for m, _ in entries])

        bundle_zip = dist_dir / f"{pack_name}_Bundle.zip"
        if bundle_zip.exists():
            bundle_zip.unlink()
        with zipfile.ZipFile(bundle_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            for item in sorted(bundle_dir.rglob("*")):
                if item.is_file():
                    zf.write(item, item.relative_to(bundle_dir).as_posix())

    print("\n==========================================")
    print(f" Add-On Bundle Ready: {bundle_zip}")
    print(f" Packed Maps : {len(entries)}")
    if no_embedded:
        print(f" Missing embedded preview ({len(no_embedded)}): {', '.join(no_embedded)}")
        print("   -> Drop a <MapName>.png for those into AddMaps\\ and run again.")
    if failed:
        print(f" Errors ({len(failed)}): {failed}")
    print("==========================================")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
