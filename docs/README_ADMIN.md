# SH Visual Map Picker (`SHMapVote_v1`) — Server Admin Setup Guide

## Beta Testing Handoff — 60-Second Install

Everything is pre-compiled, compressed, and self-contained inside `SHMapVote_v1_ServerBundle.zip`.
**No manual edits** to `[xVoting.xVotingHandler]`, `MapVoteHistory*.ini`, or server startup commands are required—`SHMapVote_v1.SHMapVoteServerActor` hooks stock `xVoting` automatically on every map and gametype.

### Windows Server
1. Unzip `SHMapVote_v1_ServerBundle.zip` anywhere.
2. Double-click **`install.bat`** (or run in PowerShell):
   ```powershell
   .\install.ps1 -ServerDir "C:\Path\To\UT2004" -RedirectDir "C:\Path\To\Redirect"
   ```
   *(If you omit `-RedirectDir`, it installs all server files, backs up `UT2004.ini`, updates `[Engine.GameEngine]`, and prints the 2 `.uz2` files to upload.)*
3. Upload **`Redirect\SHMapVote_v1.u.uz2`** and **`Redirect\SHMapPack_Bow_v1.u.uz2`** to your HTTP redirect (if not using `-RedirectDir`), and **restart the server**.

### Linux Server
1. Unzip `SHMapVote_v1_ServerBundle.zip` and `cd` into the extracted folder.
2. Run:
   ```bash
   chmod +x install.sh
   ./install.sh --server-dir /path/to/ut2004
   ```
   *(Optional flags: `--ini UT2004.ini`, `--redirect-dir /path/to/redirect`, `--dry-run`, `--yes`)*
3. Upload **`Redirect/SHMapVote_v1.u.uz2`** and **`Redirect/SHMapPack_Bow_v1.u.uz2`** to your HTTP redirect and **restart the server**.

---

## How to Verify It's Working
1. Join the server with any UT2004 client (**v3374** or **v3369**).
2. Press **`ESC` -> `Map Voting`** (or wait for end-of-match map vote).
   - You should see the visual card grid with map screenshots, `Played`, `Seq`, live `Votes`, `COOLDOWN` badges, `Sort`, `3 Col / 4 Col`, and live `Search:`.
   - You can also open console (`~`) and run `mutate shmapvote` anytime mid-match.
3. Server log confirmation: look for `SHMapVote: ServerActor registered MutSHMapVote` in the server log.

---

## Instant Rollback (Clean Uninstall)
Both installers create a timestamped backup (`UT2004.ini.bak.<timestamp>`) before editing anything.
- **Windows:** `.\install.ps1 -ServerDir "C:\Path\To\UT2004" -Uninstall`
- **Linux:** `./install.sh --server-dir /path/to/ut2004 --uninstall`

Restart the server afterward and everything reverts cleanly to stock `xVoting`.

---

## Manual Install (If You Prefer Editing by Hand)
1. Copy `System\SHMapVote_v1.u`, `System\SHMapVote_v1.ucl`, `System\SHMapPack_Bow_v1.u`, and `System\SHMapVote.ini` to `<UT2004>/System/`.
2. Upload `Redirect\SHMapVote_v1.u.uz2` and `Redirect\SHMapPack_Bow_v1.u.uz2` to your HTTP redirect.
3. Add these 3 lines under `[Engine.GameEngine]` in `System/UT2004.ini`:
   ```ini
   ServerActors=SHMapVote_v1.SHMapVoteServerActor
   ServerPackages=SHMapVote_v1
   ServerPackages=SHMapPack_Bow_v1
   ```
4. Restart the server.

---

## Configuration (`System/SHMapVote.ini`)
```ini
[SHMapVote_v1.MutSHMapVote]
PreviewPacks=SHMapPack_Bow_v1.BowPreviewPack
DefaultColumns=3
bAutoFocusSearch=True
```

---

## Adding or Removing Maps Later (Included `Tools/` Folder)
- **Removing maps from rotation:** No rebuild needed. The UI only shows maps replicated by `xVoting`; unused thumbnails in `SHMapPack_Bow_v1` are ignored.
- **Adding new maps (1-Click Add-On Builder — included in `Tools\`):**
  Requires a Windows UT2004 install (`System\UCC.exe`) + Python 3 with `pillow` and `numpy`. *(If the live server runs Linux, run `Tools\` on any Windows UT2004 PC and copy/run the generated bundle on the Linux server.)*
  - **Option A — Scan an existing `Maps/` folder directly (no file copying):**
    ```powershell
    .\Tools\add_maps.ps1 -ScanMapsDir "C:\Path\To\Server\Maps" -UT2004Root "C:\Path\To\UT2004"
    ```
    Automatically skips every map already packed in `SHMapPack_*` and packs only new ones.
  - **Option B — Drop new `.ut2`, `.ut2.uz2`, or `.png`/`.jpg` overrides:**
    Drop files into `Tools\AddMaps\` and double-click **`Tools\add_maps.bat`**.
  - **Installing the generated add-on pack:** Both options output **`Tools\out\SHMapPack_Addon_v1_Bundle.zip`** containing its own `install.bat` / `install.ps1` / `install.sh` (which automatically adds `ServerPackages=` and `PreviewPacks=`). Existing players won't have to re-download `SHMapPack_Bow_v1`.

---

## Beta Versioning Note
During beta testing, future updates will bump the package suffix (`SHMapVote_v2`, `_v3`, …) so clients never hit UT2004 package version-mismatch errors when downloading updated builds.
