# SHMapVote (`SHMapVote_v5`)

A drop-in visual thumbnail card-grid map picker, live search upgrade, and zero-bias in-game Thumbs Up/Down map rating banner for Unreal Tournament 2004's stock `xVoting` menu.

## Features
- **Visual Card Grid:** Displays `2:1` map screenshots alongside `Map Name`, `Played`, `Seq`, live `Votes`, and dimmed `COOLDOWN` badges for repeat-limited maps.
- **Interactive Active Votes Bar:** Displays nominated maps across all gametypes as high-contrast vote chips at the top of the window (leading map highlighted blue, your vote emerald). Single-click a chip to jump to/inspect that map; double-click any chip to cast your vote for the same map and gametype. `Sort: Votes` (Cards) and the sortable `Votes` column (List) persist in `User.ini`.
- **Personal Like / Dislike Indicators & Filter:** Maps you personally liked or disliked show a crisp thumb icon badge + subtle border (gold for Liked, muted crimson for Disliked) in Cards view and inline thumb icons beside map names in List view — staying 100% zero-bias even when community totals are hidden. A toolbar **`Filter: All / Liked / Unrated`** button works in both views alongside live search.
- **List or Cards View:** A `List` / `Cards` toolbar button switches between the card grid and a text list (`Map Name`, `Played`, `Seq` and live `Votes`), filled from the same search and game type filter; click a column header to sort the list (click it again to reverse). The selected map carries over between views, and each player's view and sort order (the list's column and the cards' `Sort` button) are saved in their own `User.ini`. The vote tally strip is hidden in both views: the cards and the list show each map's votes, and one line above the rating banner names the three maps with the most votes across all game types.
- **Live On-the-Fly Search:** Auto-focuses (with a short settle delay on open) and filters cards on every keystroke. `Esc` clears the filter before closing, mouse wheel scrolls the grid while typing, and `Enter` submits the selected/top match.
- **Prominent In-Game Map Ratings (Zero-Bias):** Full-width `RATE CURRENT MAP` banner in the vote screen with custom Thumbs Up / Thumbs Down icon buttons (`LIKE` / `DISLIKE`, lighting up emerald `LIKED` / crimson `DISLIKED`) and a mini current-map preview thumbnail when available — plus `!like` / `!dislike` in chat and `mutate like` / `mutate dislike` console commands. Deduplicated per player via `PlayerIDHash`, saved in `System/SHMapRatings.ini`, and exported to CSV (`UserLogs/MapRatings_csv.txt`) on map travel or admin `mutate exportratings`. By default, aggregate scores stay hidden from players so ratings never bias map votes.
- **Optional Like/Dislike Totals (Off by Default):** With `bShowRatingTotals=True` in `System/SHMapVote.ini`, players see each map's likes and dislikes: sortable `Likes` / `Dislikes` columns after `Votes` in List view, thumb counts on the cards, a `Sort: Likes` option, and the counts on the selected-map line, updated as players rate. With the default `False`, the server never sends the totals to players.
- **Rate Any Map in the List:** Clicking a map card or list row points the rating banner at that map (`RATE MAP:`), so players can rate maps other than the current one; a double-click (or `Enter` / Submit) still votes for it. With nothing selected, or the current map selected, the banner rates the current map, and `!like` / `!dislike` always do.
- **Zero `xVoting` Config Migration:** Hooks stock `xVoting` automatically via `ServerActors=SHMapVote_v5.SHMapVoteServerActor` — no changes to `[xVoting.xVotingHandler]`, `MapVoteHistory*.ini`, or startup URLs. That is the only line it needs in `UT2004.ini`: the ServerActor puts its packages and the preview packs on the download list itself, without `ServerPackages=` lines.
- **Settings Kept Across Updates:** Each update gets a new code package name (so players never see a package version mismatch), but the server settings (`[Settings SHMapVoteSettings]` in `System/SHMapVote.ini`), the ratings (`[Ratings SHMapRatingsStore]` in `System/SHMapRatings.ini`) and each player's view and sort (`[Prefs SHMapVoteClientPrefs]` in `User.ini`) use section names without the package name, so they carry over.
- **v3374 + v3369 Compatible:** Works on both OldUnreal v3374 and classic v3369 clients and servers, with aspect-ratio protection for ultrawide monitors.
- **Future-Proof Modular Packages:** `SHMapPackBase.u` (~1 KB) + `SHMapPack_Bow_v2.u` (~12 MB `.uz2` for 273 maps) stay untouched across future `SHMapVote_v5+` code updates (~85 KB `.uz2`).

---

## Server Admins: Download & Install (Beta Testing)
1. Download **`SHMapVote_v5_ServerBundle.zip`** from the [Releases](https://github.com/ruben-chapa/SHMapVote/releases) page.
2. Follow the 60-second Windows (`install.bat` / `install.ps1`) or Linux (`install.sh`) steps in [docs/README_ADMIN.md](docs/README_ADMIN.md).
3. Includes automatic upgrade from `v1`/`v2`/`v3`/`v4` (moving pre-`v5` `v2`–`v4` `SHMapVote.ini` settings and `SHMapRatings.ini` ratings to their fixed sections automatically; `v4b` servers on the fixed sections carry everything over unchanged; `v1` servers start with the default settings), 1-command rollback (`-Uninstall` / `--uninstall`), and timestamped INI backups.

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
- `src/SHMapVote_v5/Classes/` — UnrealScript source (`MutSHMapVote`, `SHMapVoteSettings`, `SHMapRatingsStore`, `SHMapVoteBroadcastHandler`, `SHMapVoteServerActor`, `SHMapVoteClientHook`, `SHMapVoteClientPrefs`, `SHMapVoteMapList`, `SHMapVoteMapListBox`, `SHMapVoteRatingsMapList`, `SHMapInfoPage`, `SHActiveVotesBar`, `SHMapVotingPage`, `SHMapCardGrid`, `SHMapRateBar`, `SHSearchEditBox`, `SHTestMapListLoader`)
- `installer/` — Automated server installers (`install.bat`, `install.ps1`, `install.sh`, `SHMapVote.ini`)
- `tools/` — Thumbnail atlas builder (`build_pack.py`), `.ut2`/`.uz2` screenshot extractor (`ue2_extract.py`), 1-click add-on packager (`add_maps.py`), and local test helpers
- `docs/README_ADMIN.md` — Server admin setup, ratings & CSV export reference, rollback, and add-on pack guide
