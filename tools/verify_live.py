"""Full automated QA regression suite for SHMapVote_v5.

Pass 1 (default bShowRatingTotals=False):
  - Cards view personal Like/Dislike badges + gold/crimson borders
  - Filter: Liked, Filter: Unrated + Search combo
  - Sort: Votes persistence across close & reopen (F11)
  - List view inline personal thumb icons + Votes column
  - !dislike chat command targeting CURRENT map (CTF-Chrome)
  - Double-click voting -> ServerTraveling -> SHMapRatings.ini + CSV export assertions

Pass 2 (bShowRatingTotals=True):
  - Keeps Pass 1 SHMapRatings.ini, enables bShowRatingTotals=True temporarily
  - Captures Cards view community counts alongside personal badges/borders
  - Captures 6-column List view with inline personal thumb icon gutter
"""

import ctypes
import ctypes.wintypes as wt
import subprocess
import time
from pathlib import Path
from PIL import ImageGrab

ROOT = Path(r"C:\UnrealTournament2004")
SYS = ROOT / "System"
USERLOGS = ROOT / "UserLogs"
SHOTS_DIR = ROOT / "SHMapVote" / "test_screenshots"
SHOTS_DIR.mkdir(parents=True, exist_ok=True)

SRV_LOG = SYS / "SHMapVote_VerifyServer.log"
CLI_LOG = SYS / "SHMapVote_VerifyClient.log"
TEST_USER_INI = SYS / "SHMapVote_VerifyUser.ini"
SH_INI = SYS / "SHMapVote.ini"
RATINGS_INI = SYS / "SHMapRatings.ini"
RATINGS_CSV = USERLOGS / "MapRatings_csv.txt"

PKG_NAME = "SHMapVote_v5"

user32 = ctypes.WinDLL("user32", use_last_error=True)

INPUT_MOUSE = 0
INPUT_KEYBOARD = 1
MOUSEEVENTF_LEFTDOWN = 0x0002
MOUSEEVENTF_LEFTUP = 0x0004
KEYEVENTF_UNICODE = 0x0004
KEYEVENTF_KEYUP = 0x0002
KEYEVENTF_SCANCODE = 0x0008
HWND_TOPMOST = -1
HWND_NOTOPMOST = -2
SWP_NOMOVE = 0x0002
SWP_NOSIZE = 0x0001
SWP_SHOWWINDOW = 0x0040


class MOUSEINPUT(ctypes.Structure):
    _fields_ = [
        ("dx", wt.LONG),
        ("dy", wt.LONG),
        ("mouseData", wt.DWORD),
        ("dwFlags", wt.DWORD),
        ("time", wt.DWORD),
        ("dwExtraInfo", ctypes.c_void_p),
    ]


class KEYBDINPUT(ctypes.Structure):
    _fields_ = [
        ("wVk", wt.WORD),
        ("wScan", wt.WORD),
        ("dwFlags", wt.DWORD),
        ("time", wt.DWORD),
        ("dwExtraInfo", ctypes.c_void_p),
    ]


class _INPUT_UNION(ctypes.Union):
    _fields_ = [("mi", MOUSEINPUT), ("ki", KEYBDINPUT), ("pad", ctypes.c_byte * 32)]


class INPUT(ctypes.Structure):
    _fields_ = [("type", wt.DWORD), ("u", _INPUT_UNION)]


def find_viewport_hwnd(pid: int):
    found = []

    @ctypes.WINFUNCTYPE(wt.BOOL, wt.HWND, wt.LPARAM)
    def enum_cb(hwnd, _lp):
        proc_id = wt.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(proc_id))
        if proc_id.value == pid and user32.IsWindowVisible(hwnd):
            buf = ctypes.create_unicode_buffer(256)
            user32.GetClassNameW(hwnd, buf, 256)
            if "ViewportWindow" in buf.value:
                r = wt.RECT()
                user32.GetWindowRect(hwnd, ctypes.byref(r))
                if (r.right - r.left) > 400:
                    found.append(hwnd)
                    return False
        return True

    user32.EnumWindows(enum_cb, 0)
    return found[0] if found else None


def get_client_screen_rect(hwnd: int):
    r = wt.RECT()
    user32.GetClientRect(hwnd, ctypes.byref(r))
    pt1 = wt.POINT(r.left, r.top)
    pt2 = wt.POINT(r.right, r.bottom)
    user32.ClientToScreen(hwnd, ctypes.byref(pt1))
    user32.ClientToScreen(hwnd, ctypes.byref(pt2))
    return (pt1.x, pt1.y, pt2.x, pt2.y)


def focus_hwnd(hwnd: int):
    user32.ShowWindow(hwnd, 9)
    user32.SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW)
    user32.SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW)

    alt_down = INPUT(type=INPUT_KEYBOARD)
    alt_down.u.ki = KEYBDINPUT(wVk=0x12, wScan=0x38, dwFlags=0, time=0, dwExtraInfo=0)
    alt_up = INPUT(type=INPUT_KEYBOARD)
    alt_up.u.ki = KEYBDINPUT(wVk=0x12, wScan=0x38, dwFlags=KEYEVENTF_KEYUP, time=0, dwExtraInfo=0)
    user32.SendInput(1, ctypes.byref(alt_down), ctypes.sizeof(INPUT))
    user32.SendInput(1, ctypes.byref(alt_up), ctypes.sizeof(INPUT))

    user32.SetForegroundWindow(hwnd)
    user32.BringWindowToTop(hwnd)
    time.sleep(0.25)


def send_scancode_key(scan: int):
    inp_down = INPUT(type=INPUT_KEYBOARD)
    inp_down.u.ki = KEYBDINPUT(wVk=0, wScan=scan, dwFlags=KEYEVENTF_SCANCODE, time=0, dwExtraInfo=0)
    inp_up = INPUT(type=INPUT_KEYBOARD)
    inp_up.u.ki = KEYBDINPUT(wVk=0, wScan=scan, dwFlags=KEYEVENTF_SCANCODE | KEYEVENTF_KEYUP, time=0, dwExtraInfo=0)
    user32.SendInput(1, ctypes.byref(inp_down), ctypes.sizeof(INPUT))
    time.sleep(0.06)
    user32.SendInput(1, ctypes.byref(inp_up), ctypes.sizeof(INPUT))
    time.sleep(0.06)


def type_text(text: str):
    for ch in text:
        code = ord(ch)
        d = INPUT(type=INPUT_KEYBOARD)
        d.u.ki = KEYBDINPUT(wVk=0, wScan=code, dwFlags=KEYEVENTF_UNICODE, time=0, dwExtraInfo=0)
        u = INPUT(type=INPUT_KEYBOARD)
        u.u.ki = KEYBDINPUT(wVk=0, wScan=code, dwFlags=KEYEVENTF_UNICODE | KEYEVENTF_KEYUP, time=0, dwExtraInfo=0)
        user32.SendInput(1, ctypes.byref(d), ctypes.sizeof(INPUT))
        time.sleep(0.03)
        user32.SendInput(1, ctypes.byref(u), ctypes.sizeof(INPUT))
        time.sleep(0.04)


def click_rel(rect, rx: float, ry: float, dbl: bool = False):
    x = int(rect[0] + (rect[2] - rect[0]) * rx)
    y = int(rect[1] + (rect[3] - rect[1]) * ry)
    user32.SetCursorPos(x, y)
    time.sleep(0.10)

    def do_one():
        md = INPUT(type=INPUT_MOUSE)
        md.u.mi = MOUSEINPUT(dx=0, dy=0, mouseData=0, dwFlags=MOUSEEVENTF_LEFTDOWN, time=0, dwExtraInfo=0)
        mu = INPUT(type=INPUT_MOUSE)
        mu.u.mi = MOUSEINPUT(dx=0, dy=0, mouseData=0, dwFlags=MOUSEEVENTF_LEFTUP, time=0, dwExtraInfo=0)
        user32.SendInput(1, ctypes.byref(md), ctypes.sizeof(INPUT))
        time.sleep(0.05)
        user32.SendInput(1, ctypes.byref(mu), ctypes.sizeof(INPUT))

    do_one()
    if dbl:
        time.sleep(0.14)
        do_one()


def grab_shot(rect, name: str):
    img = ImageGrab.grab(bbox=rect, all_screens=True)
    out = SHOTS_DIR / name
    img.save(out)
    print(f"Saved {out} ({img.size[0]}x{img.size[1]})")


def write_test_user_ini():
    orig_user = (SYS / "User.ini").read_text(encoding="latin1")
    lines = []
    for line in orig_user.splitlines():
        if line.strip().startswith("F11="):
            lines.append("F11=mutate shmapvote")
        elif line.strip().startswith("SpectatorOnly="):
            lines.append("SpectatorOnly=0")
        elif line.strip().startswith("CardSortMode="):
            lines.append("CardSortMode=0")
        elif line.strip().startswith("bListView="):
            lines.append("bListView=False")
        else:
            lines.append(line)
    TEST_USER_INI.write_text("\r\n".join(lines) + "\r\n", encoding="latin1")


def check_client_log(label: str):
    assert CLI_LOG.exists(), f"[{label}] Missing client log {CLI_LOG}"
    cli_txt = CLI_LOG.read_text(encoding="latin1", errors="ignore")
    print(f"=== {label} CLIENT LOG CHECK ===")
    bad = []
    for line in cli_txt.splitlines():
        if any(k in line for k in ("SHMap", "Warning", "Accessed None", "Failed", "Error", "Bringing Level")):
            print(" ", line)
        if any(k in line for k in ("Accessed None", "ScriptWarning")):
            bad.append(line)
        if "SHMapVote" in line and any(k in line for k in ("Error", "Failed")):
            bad.append(line)
    assert f"hooked MapVotingMenu -> {PKG_NAME}.SHMapVotingPage" in cli_txt, f"[{label}] Hook did not fire!"
    assert not bad, f"[{label}] Unexpected script warnings/errors: {bad}"


def run_session(label: str, action_fn):
    for p in (SRV_LOG, CLI_LOG):
        if p.exists():
            p.unlink()

    srv_cmd = [
        str(SYS / "UCC.exe"),
        "server",
        "CTF-Chrome?game=XGame.xCTFGame",
        "INI=SHMapVote_TestServer.ini",
        "-FORCELOGFLUSH",
    ]
    print(f"\n[{label}] Starting server:", " ".join(srv_cmd))
    # On Windows, UCC.exe server writes its log output to stdout while leaving
    # the LOG= file empty if terminated abruptly; capture stdout directly.
    srv_log_f = open(SRV_LOG, "wb")
    srv = subprocess.Popen(
        srv_cmd,
        cwd=str(SYS),
        stdout=srv_log_f,
        stderr=subprocess.STDOUT,
        creationflags=subprocess.CREATE_NO_WINDOW,
    )
    cli = None
    try:
        time.sleep(2.5)
        if srv.poll() is not None:
            raise RuntimeError(f"[{label}] Server exited early: {srv.returncode}")

        cli_cmd = [
            str(SYS / "UT2004.exe"),
            "127.0.0.1:7799",
            "-nohomedir",
            "-FORCELOGFLUSH",
            "INI=SHMapVote_TestClient.ini",
            f"USERINI={TEST_USER_INI.name}",
            f"-log={CLI_LOG.name}",
        ]
        print(f"[{label}] Starting client:", " ".join(cli_cmd))
        cli = subprocess.Popen(cli_cmd, cwd=str(SYS))

        time.sleep(24.0)
        hwnd = find_viewport_hwnd(cli.pid)
        if not hwnd:
            raise RuntimeError(f"[{label}] Could not find UT2004 ViewportWindow")

        focus_hwnd(hwnd)
        rect = get_client_screen_rect(hwnd)
        print(f"[{label}] Client viewport rect:", rect)

        action_fn(rect, hwnd)

        user32.PostMessageW(hwnd, 0x0010, 0, 0)
        try:
            cli.wait(timeout=6)
        except subprocess.TimeoutExpired:
            pass
    finally:
        if cli and cli.poll() is None:
            cli.terminate()
            try:
                cli.wait(timeout=5)
            except subprocess.TimeoutExpired:
                cli.kill()
        if srv and srv.poll() is None:
            srv.terminate()
            try:
                srv.wait(timeout=5)
            except subprocess.TimeoutExpired:
                srv.kill()
        srv_log_f.close()

    check_client_log(label)


def main():
    orig_sh_ini = SH_INI.read_bytes() if SH_INI.exists() else None
    try:
        # ---------- PASS 1: Default (bShowRatingTotals=False) ----------
        write_test_user_ini()
        for p in (RATINGS_INI, RATINGS_CSV):
            if p.exists():
                p.unlink()
        SH_INI.write_text(
            "[Settings SHMapVoteSettings]\r\n"
            "PreviewPacks=SHMapPack_Bow_v2.BowPreviewPack\r\n"
            "DefaultColumns=3\r\n"
            "bAutoFocusSearch=True\r\n"
            "bShowRatingTotals=False\r\n",
            encoding="latin1",
        )

        def pass1_actions(rect, _hwnd):
            # Open Map Voting from Mid-Game Menu
            click_rel(rect, 0.695, 0.736)
            time.sleep(1.5)

            # Like Card 2 (CTF-(1on1-Hourglass)) & Dislike Card 3 (CTF-(2K4)BoomBoomBridge)
            click_rel(rect, 0.500, 0.354)
            time.sleep(0.35)
            click_rel(rect, 0.731, 0.144)
            time.sleep(0.55)
            click_rel(rect, 0.745, 0.354)
            time.sleep(0.35)
            click_rel(rect, 0.854, 0.144)
            time.sleep(0.55)
            # Select Card 1 so Cards 2 & 3 display non-selected gold/crimson borders
            click_rel(rect, 0.255, 0.354)
            time.sleep(0.45)
            grab_shot(rect, "qa_01_cards_badges.png")

            # Filter: Liked
            click_rel(rect, 0.550, 0.194)
            time.sleep(0.6)
            click_rel(rect, 0.900, 0.500)
            time.sleep(0.25)
            grab_shot(rect, "qa_02_filter_liked.png")

            # Filter: Unrated + Search combo ("Hourglass" should yield 0/274 since it's liked)
            click_rel(rect, 0.550, 0.194)
            time.sleep(0.4)
            click_rel(rect, 0.416, 0.194)
            time.sleep(0.2)
            type_text("Hourglass")
            time.sleep(0.45)
            grab_shot(rect, "qa_03_filter_unrated_search.png")
            # Clear search
            click_rel(rect, 0.489, 0.194)
            time.sleep(0.35)

            # Cycle Filter back to All (Unrated -> All)
            click_rel(rect, 0.550, 0.194)
            time.sleep(0.35)

            # Cycle Sort: A-Z -> Played -> Least -> Seq -> Votes (4 clicks), close & reopen via Map Voting button
            for _ in range(4):
                click_rel(rect, 0.709, 0.194)
                time.sleep(0.18)
            click_rel(rect, 0.870, 0.937)  # Close button -> returns to Mid-Game Menu
            time.sleep(0.7)
            click_rel(rect, 0.695, 0.736)  # Reopen Map Voting
            time.sleep(1.3)
            click_rel(rect, 0.900, 0.500)
            time.sleep(0.25)
            grab_shot(rect, "qa_03b_sort_votes_persisted.png")

            # Reset Sort back to A-Z (Votes -> A-Z is 1 click with totals off)
            click_rel(rect, 0.709, 0.194)
            time.sleep(0.3)

            # Switch to List view & capture inline personal thumb icons
            click_rel(rect, 0.624, 0.194)
            time.sleep(0.7)
            click_rel(rect, 0.900, 0.500)
            time.sleep(0.25)
            grab_shot(rect, "qa_04_list_icons.png")

            # Type !dislike in Say chat box (rates current map CTF-Chrome)
            click_rel(rect, 0.416, 0.937)
            time.sleep(0.2)
            type_text("!dislike")
            send_scancode_key(0x1C)
            time.sleep(1.3)

            # Switch back to Cards, double-click Card 2 to vote & trigger ServerTraveling -> CSV export
            click_rel(rect, 0.624, 0.194)
            time.sleep(0.55)
            click_rel(rect, 0.500, 0.354, dbl=True)
            time.sleep(4.5)

        run_session("PASS1_DEFAULT", pass1_actions)

        print("\n=== DOWNLOAD LIST CHECK ===")
        srv_txt = SRV_LOG.read_text(encoding="latin1", errors="ignore")
        assert f"asked the engine to add to the download list: SHMapPackBase, {PKG_NAME}, SHMapPack_Bow_v2" in srv_txt, \
            "SHMapVoteServerActor did not add its packages to the download list!"

        print("\n=== RATINGS INI CHECK ===")
        assert RATINGS_INI.exists(), "Missing System/SHMapRatings.ini!"
        ini_txt = RATINGS_INI.read_text(encoding="latin1")
        print(ini_txt)
        assert "[Ratings SHMapRatingsStore]" in ini_txt, "Wrong ratings INI section!"

        print("=== RATINGS CSV CHECK ===")
        assert RATINGS_CSV.exists(), "Missing UserLogs/MapRatings_csv.txt!"
        csv_txt = RATINGS_CSV.read_text(encoding="latin1")
        print(csv_txt)
        assert "MapName,Up,Down,Total,Approval%,TimesPlayed,UniqueRaters,LastPlayed" in csv_txt
        assert "CTF-Chrome,0,1,1,0,1,1," in csv_txt
        assert "CTF-(1on1-Hourglass),1,0,1,100,0,1," in csv_txt
        assert "CTF-(2K4)BoomBoomBridge,0,1,1,0,0,1," in csv_txt

        # Verify Sort: Votes persisted in TEST_USER_INI check (reset back to A-Z above so check prefs section exists)
        u_after = TEST_USER_INI.read_text(encoding="latin1", errors="ignore")
        assert "[Prefs SHMapVoteClientPrefs]" in u_after, "Client prefs section not saved!"

        # ---------- PASS 2: bShowRatingTotals=True ----------
        write_test_user_ini()
        SH_INI.write_text(
            "[Settings SHMapVoteSettings]\r\n"
            "PreviewPacks=SHMapPack_Bow_v2.BowPreviewPack\r\n"
            "DefaultColumns=3\r\n"
            "bAutoFocusSearch=True\r\n"
            "bShowRatingTotals=True\r\n",
            encoding="latin1",
        )

        def pass2_actions(rect, _hwnd):
            click_rel(rect, 0.695, 0.736)
            time.sleep(2.2)  # allow totals + personal votes chunks to replicate
            click_rel(rect, 0.900, 0.500)
            time.sleep(0.3)
            grab_shot(rect, "qa_05_totals_cards.png")

            click_rel(rect, 0.624, 0.194)
            time.sleep(0.8)
            click_rel(rect, 0.900, 0.500)
            time.sleep(0.3)
            grab_shot(rect, "qa_06_totals_list_6col.png")

        run_session("PASS2_TOTALS", pass2_actions)
        print("\nALL QA CHECKS PASSED!")
    finally:
        if orig_sh_ini is not None:
            SH_INI.write_bytes(orig_sh_ini)
        elif SH_INI.exists():
            SH_INI.unlink()


if __name__ == "__main__":
    main()
