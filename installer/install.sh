#!/usr/bin/env bash
set -euo pipefail

BUNDLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUNDLE_SYS="$BUNDLE_DIR/System"
BUNDLE_REDIRECT="$BUNDLE_DIR/Redirect"

SERVER_DIR=""
INI_NAME="UT2004.ini"
REDIRECT_DIR=""
UNINSTALL=0
DRY_RUN=0
ASSUME_YES=0

usage() {
  cat <<EOF
SHMapVote v4 - Linux Server Installer
Usage: $0 [--server-dir <path>] [--ini <UT2004.ini>] [--redirect-dir <path>] [--uninstall] [--dry-run] [--yes]
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --server-dir)   SERVER_DIR="${2:-}"; shift 2 ;;
    --ini)          INI_NAME="${2:-}"; shift 2 ;;
    --redirect-dir) REDIRECT_DIR="${2:-}"; shift 2 ;;
    --uninstall)    UNINSTALL=1; shift ;;
    --dry-run)      DRY_RUN=1; shift ;;
    --yes|-y)       ASSUME_YES=1; shift ;;
    -h|--help)      usage; exit 0 ;;
    *)              echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

detect_server_dir() {
  if [[ -n "$SERVER_DIR" ]]; then
    echo "$SERVER_DIR"
    return
  fi
  local candidates=("$(pwd)" "$(dirname "$BUNDLE_DIR")" "/opt/ut2004" "$HOME/ut2004")
  for c in "${candidates[@]}"; do
    if [[ -f "$c/System/$INI_NAME" ]]; then
      echo "$c"
      return
    fi
  done
  if [[ "$ASSUME_YES" -eq 1 ]]; then
    echo "Error: Could not auto-detect UT2004 server directory. Pass --server-dir <path>." >&2
    exit 1
  fi
  read -r -p "Enter your UT2004 server root directory (containing System/$INI_NAME): " prompted
  if [[ -z "$prompted" ]]; then
    echo "Error: No server directory provided." >&2
    exit 1
  fi
  echo "$prompted"
}

TARGET_ROOT="$(detect_server_dir)"
TARGET_SYS="$TARGET_ROOT/System"
TARGET_INI="$TARGET_SYS/$INI_NAME"

if [[ ! -d "$TARGET_SYS" ]]; then
  echo "Error: Missing System directory: $TARGET_SYS" >&2
  exit 1
fi
if [[ ! -f "$TARGET_INI" ]]; then
  echo "Error: Missing INI file: $TARGET_INI" >&2
  exit 1
fi

echo "=========================================="
if [[ "$UNINSTALL" -eq 1 ]]; then
  echo " SHMapVote v4 - Server Uninstall"
else
  echo " SHMapVote v4 - Server Installer"
fi
echo "=========================================="
echo "Target Server : $TARGET_ROOT"
echo "Target INI    : $TARGET_INI"
if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "Mode          : DRY RUN (no files will be modified)"
fi

if [[ "$ASSUME_YES" -eq 0 && "$DRY_RUN" -eq 0 ]]; then
  read -r -p "Proceed? [Y/n] " ans
  if [[ -n "$ans" && ! "$ans" =~ ^[Yy]$ ]]; then
    echo "Cancelled."
    exit 0
  fi
fi

patch_ini() {
  local ini_path="$1"
  local remove_mode="$2"
  local tmp_file
  tmp_file="$(mktemp)"

  awk -v remove_mode="$remove_mode" '
    BEGIN {
      req[1] = "ServerActors=SHMapVote_v5.SHMapVoteServerActor"
      nreq = 1
      # SHMapVoteServerActor puts its packages on the download list itself. Older
      # installers added these lines: install leaves them (harmless), uninstall removes them.
      old[1] = "ServerPackages=SHMapPackBase"
      old[2] = "ServerPackages=SHMapPack_Bow_v2"
      nold = 2
      # Removed on install and on uninstall
      leg[1] = "ServerActors=SHMapVote_v1.SHMapVoteServerActor"
      leg[2] = "ServerPackages=SHMapVote_v1"
      leg[3] = "ServerPackages=SHMapPack_Bow_v1"
      leg[4] = "ServerActors=SHMapVote_v2.SHMapVoteServerActor"
      leg[5] = "ServerPackages=SHMapVote_v2"
      leg[6] = "ServerActors=SHMapVote_v3.SHMapVoteServerActor"
      leg[7] = "ServerPackages=SHMapVote_v3"
      leg[8] = "ServerActors=SHMapVote_v4.SHMapVoteServerActor"
      leg[9] = "ServerPackages=SHMapVote_v4"
      leg[10] = "ServerActors=SHMapVote_v4b.SHMapVoteServerActor"
      leg[11] = "ServerPackages=SHMapVote_v4b"
      leg[12] = "ServerPackages=SHMapVote_v5"
      nleg = 12
      in_eng = 0
      found_eng = 0
      eol = "\n"
    }
    NR == 1 && /\r$/ { eol = "\r\n" }
    {
      line = $0
      sub(/\r$/, "", line)
      t = line
      gsub(/^[ \t]+|[ \t]+$/, "", t)
      tl = tolower(t)

      if (t ~ /^\[.*\]$/) {
        if (in_eng == 1) {
          if (remove_mode == 0) {
            for (k = 1; k <= nreq; k++) {
              if (!(tolower(req[k]) in seen)) {
                printf "%s%s", req[k], eol
              }
            }
          }
          in_eng = 0
        }
        if (tl == "[engine.gameengine]") {
          in_eng = 1
          found_eng = 1
          delete seen
        }
        printf "%s%s", line, eol
        next
      }

      if (in_eng == 1) {
        skip = 0
        for (k = 1; k <= nleg; k++) {
          if (tl == tolower(leg[k])) { skip = 1; break }
        }
        if (skip == 0 && remove_mode == 1) {
          for (k = 1; k <= nreq; k++) {
            if (tl == tolower(req[k])) { skip = 1; break }
          }
          for (k = 1; k <= nold; k++) {
            if (tl == tolower(old[k])) { skip = 1; break }
          }
        }
        if (skip == 1) next
        if (tl != "") seen[tl] = 1
      }
      printf "%s%s", line, eol
    }
    END {
      if (in_eng == 1 && remove_mode == 0) {
        for (k = 1; k <= nreq; k++) {
          if (!(tolower(req[k]) in seen)) {
            printf "%s%s", req[k], eol
          }
        }
      } else if (found_eng == 0 && remove_mode == 0) {
        printf "%s[Engine.GameEngine]%s", eol, eol
        for (k = 1; k <= nreq; k++) {
          printf "%s%s", req[k], eol
        }
      }
    }
  ' "$ini_path" > "$tmp_file"

  if [[ "$DRY_RUN" -eq 0 ]]; then
    local stamp bak
    stamp="$(date +%Y%m%d_%H%M%S)"
    bak="${ini_path}.bak.${stamp}"
    cp -p "$ini_path" "$bak"
    mv "$tmp_file" "$ini_path"
    echo "Backup saved  : $bak"
  else
    rm -f "$tmp_file"
  fi
}

PKG_FILES=("SHMapPackBase.u" "SHMapVote_v5.u" "SHMapVote_v5.ucl" "SHMapPack_Bow_v2.u")
LEGACY_PKG_FILES=("SHMapVote_v1.u" "SHMapVote_v1.ucl" "SHMapPack_Bow_v1.u" "SHMapVote_v2.u" "SHMapVote_v2.ucl" "SHMapVote_v3.u" "SHMapVote_v3.ucl" "SHMapVote_v4.u" "SHMapVote_v4.ucl" "SHMapVote_v4b.u" "SHMapVote_v4b.ucl")
REDIR_FILES=("SHMapPackBase.u.uz2" "SHMapVote_v5.u.uz2" "SHMapPack_Bow_v2.u.uz2")
SETTINGS_SEC="[Settings SHMapVoteSettings]"
RATINGS_SEC="[Ratings SHMapRatingsStore]"
# Code packages whose settings and ratings sections can be migrated, newest first
OLD_CODE_PKGS=("SHMapVote_v4" "SHMapVote_v3" "SHMapVote_v2")

if [[ "$UNINSTALL" -eq 1 ]]; then
  patch_ini "$TARGET_INI" 1
  echo "[1/2] Removed SHMapVote entries from $INI_NAME"
  for f in "${PKG_FILES[@]}" "${LEGACY_PKG_FILES[@]}"; do
    if [[ -f "$TARGET_SYS/$f" ]]; then
      [[ "$DRY_RUN" -eq 0 ]] && rm -f "$TARGET_SYS/$f"
      echo "      Removed $TARGET_SYS/$f"
    fi
  done
  echo "[2/2] Uninstall complete. (System/SHMapVote.ini and SHMapRatings.ini preserved.)"
  exit 0
fi

for f in "${PKG_FILES[@]}"; do
  if [[ ! -f "$BUNDLE_SYS/$f" ]]; then
    echo "Error: Missing bundle file: $BUNDLE_SYS/$f" >&2
    exit 1
  fi
  [[ "$DRY_RUN" -eq 0 ]] && cp -f "$BUNDLE_SYS/$f" "$TARGET_SYS/$f"
  echo "[1/3] Copied $f -> $TARGET_SYS/$f"
done

for lf in "${LEGACY_PKG_FILES[@]}"; do
  if [[ -f "$TARGET_SYS/$lf" ]]; then
    [[ "$DRY_RUN" -eq 0 ]] && rm -f "$TARGET_SYS/$lf"
    echo "      Removed legacy file -> $TARGET_SYS/$lf"
  fi
done

if [[ ! -f "$TARGET_SYS/SHMapVote.ini" ]]; then
  [[ "$DRY_RUN" -eq 0 ]] && cp -f "$BUNDLE_SYS/SHMapVote.ini" "$TARGET_SYS/SHMapVote.ini"
  echo "      Created default config -> $TARGET_SYS/SHMapVote.ini"
else
  if ! grep -qi '^[[:space:]]*\[Settings SHMapVoteSettings\]' "$TARGET_SYS/SHMapVote.ini"; then
    # Copy the newest old section's settings; the old section stays as it is
    src_sec=""
    for pkg in "${OLD_CODE_PKGS[@]}"; do
      if grep -qi "^[[:space:]]*\\[${pkg}\\.MutSHMapVote\\]" "$TARGET_SYS/SHMapVote.ini"; then
        src_sec="[${pkg}.MutSHMapVote]"
        break
      fi
    done
    if [[ -n "$src_sec" ]]; then
      if [[ "$DRY_RUN" -eq 0 ]]; then
        stamp="$(date +%Y%m%d_%H%M%S)"
        cp -p "$TARGET_SYS/SHMapVote.ini" "$TARGET_SYS/SHMapVote.ini.bak.${stamp}"
        awk -v src_sec="$src_sec" -v new_sec="$SETTINGS_SEC" '
          BEGIN { in_src = 0; has_totals = 0; eol = "\n"; n = 0 }
          NR == 1 && /\r$/ { eol = "\r\n" }
          {
            line = $0; sub(/\r$/, "", line)
            t = line; gsub(/^[ \t]+|[ \t]+$/, "", t)
            if (t ~ /^\[.*\]$/) {
              in_src = (tolower(t) == tolower(src_sec))
              next
            }
            if (in_src && t != "") {
              keys[++n] = line
              if (tolower(t) ~ /^bshowratingtotals=/) has_totals = 1
            }
          }
          END {
            printf "%s%s%s", eol, new_sec, eol
            for (i = 1; i <= n; i++) printf "%s%s", keys[i], eol
            if (!has_totals) printf "bShowRatingTotals=False%s", eol
          }
        ' "$TARGET_SYS/SHMapVote.ini" >> "$TARGET_SYS/SHMapVote.ini"
      fi
      echo "      Migrated $src_sec -> $SETTINGS_SEC in SHMapVote.ini"
    else
      if [[ "$DRY_RUN" -eq 0 ]]; then
        stamp="$(date +%Y%m%d_%H%M%S)"
        cp -p "$TARGET_SYS/SHMapVote.ini" "$TARGET_SYS/SHMapVote.ini.bak.${stamp}"
        printf '\n%s\nPreviewPacks=SHMapPack_Bow_v2.BowPreviewPack\nDefaultColumns=3\nbAutoFocusSearch=True\nbShowRatingTotals=False\n' "$SETTINGS_SEC" >> "$TARGET_SYS/SHMapVote.ini"
      fi
      echo "      Upgraded SHMapVote.ini with $SETTINGS_SEC"
    fi
  else
    echo "      Preserved existing config -> $TARGET_SYS/SHMapVote.ini"
  fi
fi

if [[ -f "$TARGET_SYS/SHMapRatings.ini" ]]; then
  rat_old=""
  if ! grep -qi '^[[:space:]]*\[Ratings SHMapRatingsStore\]' "$TARGET_SYS/SHMapRatings.ini"; then
    for pkg in "${OLD_CODE_PKGS[@]}"; do
      if grep -qi "^[[:space:]]*\\[${pkg}\\.SHMapRatingsStore\\]" "$TARGET_SYS/SHMapRatings.ini"; then
        rat_old="[${pkg}.SHMapRatingsStore]"
        break
      fi
    done
  fi
  if [[ -n "$rat_old" ]]; then
    # Rename the newest old section's heading; older sections stay as they are
    if [[ "$DRY_RUN" -eq 0 ]]; then
      stamp="$(date +%Y%m%d_%H%M%S)"
      cp -p "$TARGET_SYS/SHMapRatings.ini" "$TARGET_SYS/SHMapRatings.ini.bak.${stamp}"
      tmp_rat="$(mktemp)"
      awk -v old_sec="$rat_old" -v new_sec="$RATINGS_SEC" '
        {
          line = $0; cr = (line ~ /\r$/ ? "\r" : "")
          sub(/\r$/, "", line)
          t = line; gsub(/^[ \t]+|[ \t]+$/, "", t)
          if (tolower(t) == tolower(old_sec))
            printf "%s%s\n", new_sec, cr
          else
            printf "%s%s\n", line, cr
        }
      ' "$TARGET_SYS/SHMapRatings.ini" > "$tmp_rat"
      mv "$tmp_rat" "$TARGET_SYS/SHMapRatings.ini"
    fi
    echo "      Migrated $rat_old -> $RATINGS_SEC in SHMapRatings.ini"
  fi
fi

patch_ini "$TARGET_INI" 0
echo "[2/3] Updated [Engine.GameEngine] in $INI_NAME"

if [[ -n "$REDIRECT_DIR" ]]; then
  [[ "$DRY_RUN" -eq 0 ]] && mkdir -p "$REDIRECT_DIR"
  for uz in "${REDIR_FILES[@]}"; do
    [[ "$DRY_RUN" -eq 0 ]] && cp -f "$BUNDLE_REDIRECT/$uz" "$REDIRECT_DIR/$uz"
    echo "[3/3] Copied $uz -> $REDIRECT_DIR/$uz"
  done
else
  redirect_url="$(awk '
    /^\[.*\]$/ { in_h = (tolower($0) ~ /^\[ipdrv\.httpdownload\]/); next }
    in_h && /^[Rr]edirect[Tt]o[Uu][Rr][Ll]=/ { sub(/^[^=]*=/, ""); gsub(/\r/, ""); print; exit }
  ' "$TARGET_INI" || true)"
  echo "[3/3] Redirect upload reminder:"
  [[ -n "$redirect_url" ]] && echo "      Detected RedirectToURL = $redirect_url"
  echo "      Upload these files from Redirect/ to your HTTP redirect:"
  for uz in "${REDIR_FILES[@]}"; do
    echo "        - Redirect/$uz"
  done
fi

echo ""
echo "Done! Restart your UT2004 server to activate SHMapVote v5."
