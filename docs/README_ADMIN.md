# SH Visual Map Picker & Ratings (`SHMapVote_v4`) — Server Admin Setup Guide

## Beta Testing Handoff — 60-Second Install (or Upgrade from `v1` / `v2` / `v3`)

Everything is pre-compiled, compressed, and self-contained inside `SHMapVote_v4_ServerBundle.zip`.
**No manual edits** to `[xVoting.xVotingHandler]`, `MapVoteHistory*.ini`, or server startup commands are required—`SHMapVote_v4.SHMapVoteServerActor` hooks stock `xVoting` automatically on every map and gametype. (Upgrading from `v1`/`v2`/`v3` removes legacy package references automatically and migrates `SHMapVote.ini` and `SHMapRatings.ini` with backups. Players keep `SHMapPack_Bow_v2` cached and only download the small `SHMapVote_v4` update.)

### Windows Server
1. Unzip `SHMapVote_v4_ServerBundle.zip` anywhere.
2. Double-click **`install.bat`** (or run in PowerShell):
   ```powershell
   .\install.ps1 -ServerDir "C:\Path\To\UT2004" -RedirectDir "C:\Path\To\Redirect"
   ```
   *(If you omit `-RedirectDir`, it installs all server files, backs up `UT2004.ini`, updates `[Engine.GameEngine]`, and prints the 3 `.uz2` files to upload.)*
3. Upload the files in **`Redirect\`** (`SHMapPackBase.u.uz2`, `SHMapVote_v4.u.uz2`, `SHMapPack_Bow_v2.u.uz2`) to your HTTP redirect (if not using `-RedirectDir`), and **restart the server**.

### Linux Server
1. Unzip `SHMapVote_v4_ServerBundle.zip` and `cd` into the extracted folder.
2. Run:
   ```bash
   chmod +x install.sh
   ./install.sh --server-dir /path/to/ut2004
   ```
   *(Optional flags: `--ini UT2004.ini`, `--redirect-dir /path/to/redirect`, `--dry-run`, `--yes`)*
3. Upload the 3 `.uz2` files in **`Redirect/`** to your HTTP redirect and **restart the server**.

---

## In-Game Map Ratings & CSV Export (New in `v2`)
- **How players rate maps:**
  - **Chat commands (in game or vote screen chat):** `!like` or `!dislike` (case-insensitive, suppressed from public chat with a private confirmation message to the voter).
  - **Console commands:** `mutate like` or `mutate dislike`.
  - **1-Click Rating Banner:** Full-width `RATE CURRENT MAP` banner in the Map Voting window with custom Thumbs Up / Thumbs Down icon buttons (`LIKE` / `DISLIKE`, turning solid green `LIKED` or red `DISLIKED`) plus a mini preview thumbnail of the current map when available.
  - **Any map in the vote window:** clicking a map card or list row points the banner at that map (`RATE MAP:`), so players can rate any map in the list. A double-click, Enter or Submit still votes for it as the next map. Chat and console commands always rate the current map.
  - **Personal markers & filter:** Maps a player personally rated show a bottom-right thumb badge + subtle border (gold for Liked, muted crimson for Disliked) in Cards view and inline thumb icons in List view, plus a toolbar **`Filter: All / Liked / Unrated`** button.
  - **Active Votes bar:** Nominated maps across all gametypes appear as clickable chips at the top (`ACTIVE VOTES:`); double-click any chip to vote for that same map/gametype.
- **Anti-spam & zero bias:**
  - Votes are deduplicated per map by `PlayerIDHash` (players can flip between Up and Down without inflating `UniqueRaters`).
  - By default, community scores are **hidden** from players and there is **no** "Top Rated" sort option, keeping map voting unbiased.
- **Optional: show like/dislike totals to players (off by default):**
  - With the server stopped, set `bShowRatingTotals=True` under `[SHMapVote_v4.MutSHMapVote]` in `System/SHMapVote.ini` (the mutator adds the line, set to `False`, on its first map).
  - Players then see each map's likes and dislikes: `Likes` / `Dislikes` columns after `Votes` in the vote window's List view (click a heading to sort), thumb counts on the map cards, a `Sort: Likes` option, and the counts on the selected-map line. Totals update for everyone when someone rates a map.
  - With `False`, the server never sends the totals to players.
- **Persistence & CSV Export:**
  - Stored persistently on the server in **`System/SHMapRatings.ini`**.
  - Auto-exported on every map change (`ServerTraveling`), or manually anytime by an admin via console:
    ```text
    mutate exportratings
    ```
  - **Output file:** **`UserLogs/MapRatings_csv.txt`** (standard comma-separated CSV; UT2004's `FileLog` enforces `.txt`/`.log` extensions, so open/import it directly in Excel or Google Sheets).
  - **Columns:** `MapName,Up,Down,Total,Approval%,TimesPlayed,UniqueRaters,LastPlayed`

---

## How to Verify It's Working
1. Join the server with any UT2004 client (**v3374** or **v3369**).
2. Type `!like` in chat — you should get a private confirmation `SHMapVote: Rated <MapName> Thumbs Up. Thanks!`.
3. Press **`ESC` -> `Map Voting`** (or wait for end-of-match map vote).
   - You should see the visual card grid, live `Search:`, `Sort`, `3 Col / 4 Col`, `COOLDOWN` badges, and the prominent `RATE CURRENT MAP` banner showing a solid green `LIKED` button (with crisp thumb icon) and red-bordered `DISLIKE` button.
4. *(Admin check)* Run `mutate exportratings` in console and check `UserLogs/MapRatings_csv.txt`.

---

## Instant Rollback (Clean Uninstall)
Both installers create a timestamped backup (`UT2004.ini.bak.<timestamp>`) before editing anything.
- **Windows:** `.\install.ps1 -ServerDir "C:\Path\To\UT2004" -Uninstall`
- **Linux:** `./install.sh --server-dir /path/to/ut2004 --uninstall`

Restart the server afterward and everything reverts cleanly to stock `xVoting` (while preserving `System/SHMapRatings.ini` and `UserLogs/MapRatings_csv.txt`).

---

## Manual Install (If You Prefer Editing by Hand)
1. Copy `System\SHMapPackBase.u`, `System\SHMapVote_v4.u`, `System\SHMapVote_v4.ucl`, `System\SHMapPack_Bow_v2.u`, and `System\SHMapVote.ini` to `<UT2004>/System/`.
2. Upload `Redirect\SHMapPackBase.u.uz2`, `Redirect\SHMapVote_v4.u.uz2`, and `Redirect\SHMapPack_Bow_v2.u.uz2` to your HTTP redirect.
3. Add these 4 lines under `[Engine.GameEngine]` in `System/UT2004.ini` (and remove any `v1`/`v2`/`v3` lines):
   ```ini
   ServerActors=SHMapVote_v4.SHMapVoteServerActor
   ServerPackages=SHMapPackBase
   ServerPackages=SHMapVote_v4
   ServerPackages=SHMapPack_Bow_v2
   ```
4. Restart the server.

---

## Adding or Removing Maps Later (Included `Tools/` Folder)
- **Removing maps from rotation:** No rebuild needed. The UI only shows maps replicated by `xVoting`; unused thumbnails in `SHMapPack_Bow_v2` are ignored.
- **Adding new maps (1-Click Add-On Builder — included in `Tools\`):**
  Requires a Windows UT2004 install (`System\UCC.exe`) + Python 3 with `pillow` and `numpy`. *(If the live server runs Linux, run `Tools\` on any Windows UT2004 PC and copy/run the generated bundle on the Linux server.)*
  - **Option A — Scan an existing `Maps/` folder directly (no file copying):**
    ```powershell
    .\Tools\add_maps.ps1 -ScanMapsDir "C:\Path\To\Server\Maps" -UT2004Root "C:\Path\To\UT2004"
    ```
  - **Option B — Drop new `.ut2`, `.ut2.uz2`, or `.png`/`.jpg` overrides:**
    Drop files into `Tools\AddMaps\` and double-click **`Tools\add_maps.bat`**.
  - Both options output **`Tools\out\SHMapPack_Addon_vN_Bundle.zip`** with its own `install.bat` / `install.ps1` / `install.sh`. Players won't have to re-download `SHMapPack_Bow_v2` (or `SHMapPackBase`, which also prevents re-downloading `SHMapPack_Bow_v2` on future `SHMapVote_v3+` updates!).
