"""End-to-end live verification of SHMapVote_v1 on a local UT2004 server + 1920x1080 client."""

import ctypes
import ctypes.wintypes as wt
import subprocess
import time
from pathlib import Path
from PIL import ImageGrab

ROOT = Path(r"C:\UnrealTournament2004")
SYS = ROOT / "System"
SHOTS_DIR = ROOT / "SHMapVote" / "test_screenshots"
SHOTS_DIR.mkdir(parents=True, exist_ok=True)

SRV_LOG = SYS / "SHMapVote_VerifyServer.log"
CLI_LOG = SYS / "SHMapVote_VerifyClient.log"
TEST_USER_INI = SYS / "SHMapVote_VerifyUser.ini"
SMOKE_LOG = SYS / "srv_smoke.log"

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
    # Force window to front cleanly on Windows 10/11
    user32.ShowWindow(hwnd, 9)  # SW_RESTORE
    user32.SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW)
    user32.SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW)

    # Brief Alt press unlocks SetForegroundWindow if another app held foreground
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


def main():
    if SMOKE_LOG.exists():
        SMOKE_LOG.unlink()

    orig_user = (SYS / "User.ini").read_text(encoding="latin1")
    lines = []
    for line in orig_user.splitlines():
        if line.strip().startswith("F11="):
            lines.append("F11=mutate shmapvote")
        else:
            lines.append(line)
    TEST_USER_INI.write_text("\r\n".join(lines) + "\r\n", encoding="latin1")

    for p in (SRV_LOG, CLI_LOG):
        if p.exists():
            p.unlink()

    srv_cmd = [
        str(SYS / "UCC.exe"),
        "server",
        "CTF-Chrome?game=XGame.xCTFGame",
        "INI=SHMapVote_TestServer.ini",
        "-FORCELOGFLUSH",
        f"-log={SRV_LOG.name}",
    ]
    print("Starting server:", " ".join(srv_cmd))
    srv = subprocess.Popen(srv_cmd, cwd=str(SYS), creationflags=subprocess.CREATE_NO_WINDOW)
    cli = None
    try:
        ready = False
        for _ in range(40):
            time.sleep(0.5)
            if srv.poll() is not None:
                raise RuntimeError(f"Server exited early: {srv.returncode}")
            if SRV_LOG.exists():
                txt = SRV_LOG.read_text(encoding="latin1", errors="ignore")
                if "maps loaded" in txt or "UdpServerQuery" in txt or "Opened" in txt or "Bringing Level" in txt:
                    ready = True
                    break
        print("Server ready:", ready)
        time.sleep(1.5)

        cli_cmd = [
            str(SYS / "UT2004.exe"),
            "127.0.0.1:7799",
            "-nohomedir",
            "-FORCELOGFLUSH",
            "INI=SHMapVote_TestClient.ini",
            f"USERINI={TEST_USER_INI.name}",
            f"-log={CLI_LOG.name}",
        ]
        print("Starting client:", " ".join(cli_cmd))
        cli = subprocess.Popen(cli_cmd, cwd=str(SYS))

        # Wait for client to load CTF-Chrome and finish xVoting replication
        time.sleep(24.0)

        hwnd = find_viewport_hwnd(cli.pid)
        if not hwnd:
            raise RuntimeError("Could not find UT2004 ViewportWindow")

        focus_hwnd(hwnd)
        rect = get_client_screen_rect(hwnd)
        print("Client viewport rect:", rect)

        # Click "Map Voting" button in the UT2004 Mid-Game menu (rx=0.695, ry=0.736)
        click_rel(rect, 0.695, 0.736)
        time.sleep(1.5)
        grab_shot(rect, "01_default_3col.png")

        # Type into auto-focused search box (e.g. "kos")
        type_text("kos")
        time.sleep(0.5)
        grab_shot(rect, "02_search_filter.png")

        # Toolbar Y in new layout: WinTop=0.03 + 0.94 * 0.1755 = 0.195
        # Click Clear Search (X button)
        click_rel(rect, 0.620, 0.195)
        time.sleep(0.4)

        # Click Cols toggle -> 4 Col
        click_rel(rect, 0.799, 0.195)
        time.sleep(0.3)

        # Click Sort toggle -> Sort: Played
        click_rel(rect, 0.701, 0.195)
        time.sleep(0.4)
        grab_shot(rect, "03_4col_sorted.png")

        # Double-click 2nd card in 4-col grid (1st card is COOLDOWN, 2nd card is playable)
        click_rel(rect, 0.380, 0.320, dbl=True)
        time.sleep(0.8)
        grab_shot(rect, "04_vote_won.png")

        # Close UT2004 gracefully so logs flush completely
        user32.PostMessageW(hwnd, 0x0010, 0, 0)  # WM_CLOSE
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

    if SRV_LOG.exists():
        srv_txt = SRV_LOG.read_text(encoding="latin1", errors="ignore")
        print("\n=== SERVER LOG EXCERPT ===")
        for line in srv_txt.splitlines():
            if any(k in line for k in ("MapVote", "SHMapVote", "MutSHMapVote", "Warning", "Error", "Failed", "maps loaded")):
                print(" ", line)

    if CLI_LOG.exists():
        cli_txt = CLI_LOG.read_text(encoding="latin1", errors="ignore")
        print("\n=== CLIENT LOG WARNINGS/SHMAPVOTE ===")
        for line in cli_txt.splitlines():
            if any(k in line for k in ("SHMap", "Warning", "Accessed None", "Failed", "MapVote", "Error", "Bringing Level")):
                print(" ", line)


if __name__ == "__main__":
    main()
