# SHMapVote QA & Regression Test Checklist

## 1. Automated Local QA (Single-Player + Isolated Server)

Run from `C:\UnrealTournament2004\SHMapVote`:

```powershell
python tools\setup_local_test.py
python tools\verify_live.py
```

`verify_live.py` runs **two isolated passes** without touching `System\UT2004.ini` or `System\User.ini`:

### Pass 1 — Default Mode (`bShowRatingTotals=False`)
- Launches a local dedicated server (`CTF-Chrome`, 274 maps) and `1920x1080` windowed client (`SpectatorOnly=0`).
- Verifies `SHMapVote_v5` hooks `MapVotingMenu` with zero `Accessed None`, `Failed`, or `SHMapVote` errors/warnings in the client log.
- Likes `CTF-(1on1-Hourglass)` and dislikes `CTF-(2K4)BoomBoomBridge` via the `RATE MAP:` banner -> captures `qa_01_cards_badges.png` (verifies gold/crimson borders, bottom-right thumb badges, `ACTIVE VOTES:` bar, clean `Mode:` dropdown).
- Switches to **`Filter: Liked`** -> captures `qa_02_filter_liked.png` (only `CTF-(1on1-Hourglass)` shown, `1/274 maps`).
- Switches to **`Filter: Unrated`** -> types `"Hourglass"` (confirms rated map is excluded, `0/274`), clears search -> captures `qa_03_filter_unrated.png`.
- Cycles **`Sort`** to **`Sort: Votes`**, closes and reopens the vote window via `F11` (`mutate shmapvote`) -> captures `qa_03b_sort_votes_persisted.png` (confirms `Sort: Votes` persisted in `User.ini`).
- Switches to **`List`** view -> captures `qa_04_list_icons.png` (verifies inline green Thumbs Up & coral Thumbs Down icons in the `20px` left gutter).
- Types `!dislike` in chat -> verifies `SHMapVoteBroadcastHandler` intercepts it on `CTF-Chrome` (not the selected map).
- Asserts the server log shows `SHMapVote: asked the engine to add to the download list: SHMapPackBase, SHMapVote_v5, SHMapPack_Bow_v2` (the test server INI has no `ServerPackages=` lines for them).
- Switches back to `Cards`, double-clicks `CTF-(1on1-Hourglass)` -> asserts map travel triggers `ServerTraveling` and writes:
  - `System\SHMapRatings.ini` with all 3 maps under `[Ratings SHMapRatingsStore]` (only `CTF-Chrome` has `TimesPlayed=1` and `LastPlayed` populated).
  - `UserLogs\MapRatings_csv.txt` matching exact CSV header and 3 rows.

### Pass 2 — Community Totals Mode (`bShowRatingTotals=True`)
- Preserves the seeded `SHMapRatings.ini` from Pass 1 and temporarily enables `bShowRatingTotals=True` in `System\SHMapVote.ini` (restored in `finally`).
- Verifies Cards view (`qa_05_totals_cards.png`): community thumb counts on metadata line do not collide with bottom-right personal badges or gold/crimson borders.
- Verifies 6-column List view (`qa_06_totals_list_6col.png`): `Map Name | Played | Seq | Votes | Likes | Dislikes` headers and `20px` inline personal thumb icon gutter render cleanly with zero overlap.
- Asserts zero `Accessed None`, `Failed`, or `SHMapVote` errors/warnings in Pass 2 client log.

---

## 2. 5-Minute Live Server QA Checklist (2+ Players)

Run this once on Silly Hats after uploading the `.uz2` redirect file and restarting the server:

- [ ] **Redirect / Download Check:** A player who already joined during `beta.3` / `beta.4` only downloads the small `SHMapVote_v5.u.uz2` (~85 KB) and does **not** re-download the 12 MB `SHMapPack_Bow_v2.u.uz2`.
- [ ] **Upgrade Integrity:** Existing `System/SHMapVote.ini` settings (custom `PreviewPacks=`, `bShowRatingTotals=`) and `System/SHMapRatings.ini` player ratings carried over cleanly into `[Settings SHMapVoteSettings]` and `[Ratings SHMapRatingsStore]` (no `SHMapVote: no ratings in [Ratings SHMapRatingsStore]` line in the server log).
- [ ] **Download List Without `ServerPackages`:** `[Engine.GameEngine]` in `UT2004.ini` has exactly one `ServerActors=SHMapVote_v5.SHMapVoteServerActor` line and no `ServerPackages=SHMapVote_v*` lines (older `ServerPackages=SHMapPackBase` / `ServerPackages=SHMapPack_Bow_v2` lines may remain and are harmless), and a player without the packages downloads all three and sees the map pictures.
- [ ] **Download List Log Line:** The server log shows `SHMapVote: asked the engine to add to the download list: SHMapPackBase, SHMapVote_v5, SHMapPack_Bow_v2` (followed by any add-on packs named in `PreviewPacks=`).
- [ ] **Populated `ACTIVE VOTES:` Bar (Requires 2+ Players):**
  - Player A votes for Map 1 -> both players see Map 1's chip (blue border for Player B, emerald border for Player A) with count `1`.
  - Player B votes for Map 2 in a **different gametype** -> both players see both chips sorted highest-first, with the gametype name appended on the cross-gametype chip.
  - Double-clicking an active vote chip immediately casts your vote for that exact `(Map, Gametype)` and updates the chip count live.
  - Single-clicking an active vote chip switches gametype if needed, selects that map, and points the `RATE MAP:` banner at it.
  - With enough nominated maps to fill the bar width, `+N more` appears and clicking it jumps to `Sort: Votes` (Cards) / `Votes` sort (List).
- [ ] **Personal Markers & Filter:**
  - Liked maps show a bottom-right green thumb badge + subtle gold border in Cards view, and a green thumb icon beside the name in List view.
  - Disliked maps show a bottom-right red thumb badge + subtle crimson border in Cards view, and a coral thumb icon in List view.
  - `Filter: All` -> `Filter: Liked` -> `Filter: Unrated` works in **both** Cards and List views and stacks with live `Search:`.
- [ ] **Sort & View Persistence:**
  - `Sort: Votes` (Cards), `Votes` column sort (List), and `List` / `Cards` choice persist after closing and reopening the vote window.
  - Mouse wheel scrolls the map list/grid smoothly while `Search:` is focused.
- [ ] **Chat & Mod Compatibility:**
  - `!like` / `!dislike` typed in normal chat and Map Voting chat box are suppressed from public chat and give a private confirmation alongside TeamBalance / UTComp commands.
  - Spectators see `"Sorry, Spectators can not vote."` instead of a false `YOUR VOTE` badge.
  - Admin `mutate exportratings` writes `UserLogs/MapRatings_csv.txt` with clean rows.
- [ ] **Client Version Compatibility:** Spot-check on both OldUnreal `v3374` and classic `v3369` clients.
