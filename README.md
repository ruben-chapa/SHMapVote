# SHMapVote (`SHMapVote_v1`)

A drop-in visual thumbnail card-grid map picker and live search upgrade for Unreal Tournament 2004's stock `xVoting` map voting menu.

## Features
- **Visual Card Grid:** Displays `2:1` map screenshots alongside `Map Name`, `Played`, `Seq`, live `Votes`, and dimmed `COOLDOWN` badges for repeat-limited maps.
- **Live On-the-Fly Search:** Auto-focuses (with a short settle delay on open) and filters cards on every keystroke. `Esc` clears the filter before closing, mouse wheel scrolls the grid while typing, and `Enter` submits the selected/top match.
- **Sorting & Density:** Cycle sort order (`A-Z`, `Played`, `Least`, `Seq`, `Votes`) and toggle `3 Col` / `4 Col` grid density.
- **Zero `xVoting` Config Migration:** Hooks stock `xVoting` automatically via `ServerActors=SHMapVote_v1.SHMapVoteServerActor` — no changes to `[xVoting.xVotingHandler]`, `MapVoteHistory*.ini`, or startup URLs.
- **v3374 + v3369 Compatible:** Works on both OldUnreal v3374 and classic v3369 clients and servers, with aspect-ratio protection for ultrawide monitors.
- **Modular Thumbnail Packs:** Separates UI code (`SHMapVote_v1.u`, ~30 KB `.uz2`) from map screenshot packs (`SHMapPack_Bow_v1.u`, ~12 MB `.uz2` for 273 maps) so maps can be added later without re-downloading existing packs.

---

## Server Admins: Download & Install (Beta Testing)
1. Download **`SHMapVote_v1_ServerBundle.zip`** from the [Releases](https://github.com/ruben-chapa/SHMapVote/releases) page.
2. Follow the 60-second Windows (`install.bat` / `install.ps1`) or Linux (`install.sh`) steps in [docs/README_ADMIN.md](docs/README_ADMIN.md).
3. Includes 1-command clean rollback (`-Uninstall` / `--uninstall`) and automatic timestamped `UT2004.ini` backups.

---

## Developer & Map Pack Tools
- **Local Testing:** `powershell -ExecutionPolicy Bypass -File .\test_local.ps1` spins up an isolated local UT2004 server + `1920x1080` windowed client without touching your main `UT2004.ini` or `User.ini`.
- **Add New Maps Later:** Drop `.ut2`, `.ut2.uz2`, or `.png`/`.jpg` files into `AddMaps\` and double-click `add_maps.bat` — or scan an existing `Maps/` folder directly with:
  ```powershell
  .\add_maps.ps1 -ScanMapsDir "C:\Path\To\Server\Maps"
  ```
- **Build From Source:** Requires a UT2004 installation (`System\UCC.exe`) and Python 3 (`pillow`, `numpy`):
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\build.ps1 -SkipPack
  ```

## Repository Layout
- `src/SHMapVote_v1/Classes/` — UnrealScript source (`SHMapVotingPage`, `SHMapCardGrid`, `SHSearchEditBox`, `SHMapVoteClientHook`, `MutSHMapVote`, `SHMapVoteServerActor`, `SHMapPreviewPack`, `SHTestMapListLoader`)
- `installer/` — Automated server installers (`install.bat`, `install.ps1`, `install.sh`, `SHMapVote.ini`)
- `tools/` — Thumbnail atlas builder (`build_pack.py`), `.ut2`/`.uz2` screenshot extractor (`ue2_extract.py`), 1-click add-on packager (`add_maps.py`), and local test helpers
- `docs/README_ADMIN.md` — Server admin setup, verification, rollback, and add-on map pack guide
