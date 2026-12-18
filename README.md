# SHMapVote (`SHMapVote_v2`)

A drop-in visual thumbnail card-grid map picker, live search upgrade, and unobtrusive in-game Thumbs Up/Down rating collector for Unreal Tournament 2004's stock `xVoting` menu.

## Features
- **Visual Card Grid:** Displays `2:1` map screenshots alongside `Map Name`, `Played`, `Seq`, live `Votes`, and dimmed `COOLDOWN` badges for repeat-limited maps.
- **Live On-the-Fly Search:** Auto-focuses (with a short settle delay on open) and filters cards on every keystroke. `Esc` clears the filter before closing, mouse wheel scrolls the grid while typing, and `Enter` submits the selected/top match.
- **In-Game Map Ratings (Zero-Bias):** Players can rate the current/just-finished map with `!like` / `!dislike` in chat, `mutate like` / `mutate dislike`, or 1-click `Thumbs Up` / `Thumbs Down` buttons in the vote window. Deduplicated per player via `PlayerIDHash`, saved in `System/SHMapRatings.ini`, and exported to CSV (`UserLogs/MapRatings_csv.txt`) on map travel or admin `mutate exportratings`. Aggregate scores stay hidden from players so ratings never bias map votes.
- **Zero `xVoting` Config Migration:** Hooks stock `xVoting` automatically via `ServerActors=SHMapVote_v2.SHMapVoteServerActor` — no changes to `[xVoting.xVotingHandler]`, `MapVoteHistory*.ini`, or startup URLs.
- **v3374 + v3369 Compatible:** Works on both OldUnreal v3374 and classic v3369 clients and servers, with aspect-ratio protection for ultrawide monitors.
- **Future-Proof Modular Packages:** `SHMapPackBase.u` (~1 KB) + `SHMapPack_Bow_v2.u` (~12 MB `.uz2` for 273 maps) stay untouched across future `SHMapVote_v3+` code updates (~30 KB `.uz2`).

---

## Server Admins: Download & Install (Beta Testing)
1. Download **`SHMapVote_v2_ServerBundle.zip`** from the [Releases](https://github.com/ruben-chapa/SHMapVote/releases) page.
2. Follow the 60-second Windows (`install.bat` / `install.ps1`) or Linux (`install.sh`) steps in [docs/README_ADMIN.md](docs/README_ADMIN.md).
3. Includes automatic upgrade from `v1`, 1-command rollback (`-Uninstall` / `--uninstall`), and timestamped `UT2004.ini` backups.

---

## Developer & Map Pack Tools
- **Local Testing:** `powershell -ExecutionPolicy Bypass -File .\test_local.ps1` spins up an isolated local UT2004 server + `1920x1080` windowed client without touching your main `UT2004.ini` or `User.ini`.
- **Add New Maps Later:** Drop `.ut2`, `.ut2.uz2`, or `.png`/`.jpg` files into `AddMaps\` and double-click `add_maps.bat` — or scan an existing `Maps/` folder directly with:
  ```powershell
  .\add_maps.ps1 -ScanMapsDir "C:\Path\To\Server\Maps"
  ```
- **Build From Source:** Requires a UT2004 installation (`System\UCC.exe`) and Python 3 (`pillow`, `numpy`):
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\build.ps1
  ```

## Repository Layout
- `src/SHMapPackBase/Classes/` — Permanent base preview pack class (`SHMapPreviewPack`)
- `src/SHMapVote_v2/Classes/` — UnrealScript source (`MutSHMapVote`, `SHMapRatingsStore`, `SHMapVoteBroadcastHandler`, `SHMapVoteServerActor`, `SHMapVoteClientHook`, `SHMapVotingPage`, `SHMapCardGrid`, `SHSearchEditBox`, `SHTestMapListLoader`)
- `installer/` — Automated server installers (`install.bat`, `install.ps1`, `install.sh`, `SHMapVote.ini`)
- `tools/` — Thumbnail atlas builder (`build_pack.py`), `.ut2`/`.uz2` screenshot extractor (`ue2_extract.py`), 1-click add-on packager (`add_maps.py`), and local test helpers
- `docs/README_ADMIN.md` — Server admin setup, ratings & CSV export reference, rollback, and add-on pack guide
