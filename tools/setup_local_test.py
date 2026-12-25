"""Generate isolated local test INIs and seeded MapVoteHistory for SHMapVote without modifying UT2004.ini or User.ini."""

import json
import random
from pathlib import Path


ROOT = Path(r"C:\UnrealTournament2004")
SYS = ROOT / "System"
MANIFEST = ROOT / "ut2004_map_previews" / "output" / "manifest.json"


def load_bow_maps():
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    seen = set()
    names = []
    for item in data.get("maps", []):
        rf = item.get("resolved_filename")
        if not rf:
            continue
        m = rf[:-4] if rf.lower().endswith(".ut2") else rf
        k = m.lower()
        if k in seen:
            continue
        seen.add(k)
        names.append(m)
    if "ctf-chrome" not in seen:
        names.append("CTF-Chrome")
    return names


def replace_section(ini_text: str, section_header: str, new_lines: list[str]) -> str:
    lines = ini_text.splitlines()
    out = []
    in_section = False
    replaced = False
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_section:
                in_section = False
            if stripped.lower() == section_header.lower():
                out.append(line)
                out.extend(new_lines)
                in_section = True
                replaced = True
                continue
        if in_section:
            continue
        out.append(line)
    if not replaced:
        out.append("")
        out.append(section_header)
        out.extend(new_lines)
    return "\r\n".join(out) + "\r\n"


def update_section_kv(ini_text: str, section_header: str, updates: dict[str, str], append_lines: list[str] = None) -> str:
    lines = ini_text.splitlines()
    out = []
    in_section = False
    seen_keys = set()
    section_lines = set()
    found_section = False

    def flush_missing():
        for k, v in updates.items():
            if k.lower() not in seen_keys:
                out.append(f"{k}={v}")
        if append_lines:
            for al in append_lines:
                if al.lower() not in section_lines:
                    out.append(al)

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_section:
                flush_missing()
                in_section = False
            if stripped.lower() == section_header.lower():
                in_section = True
                found_section = True
                seen_keys.clear()
                section_lines.clear()
            out.append(line)
            continue

        if in_section:
            section_lines.add(stripped.lower())
            if "=" in line and not stripped.startswith(";"):
                k = line.split("=", 1)[0].strip()
                for uk, uv in updates.items():
                    if k.lower() == uk.lower():
                        line = f"{uk}={uv}"
                        seen_keys.add(uk.lower())
                        break
        out.append(line)

    if in_section:
        flush_missing()
    elif not found_section:
        out.append("")
        out.append(section_header)
        for k, v in updates.items():
            out.append(f"{k}={v}")
        if append_lines:
            out.extend(append_lines)

    return "\r\n".join(out) + "\r\n"


def drop_section_lines(ini_text: str, section_header: str, prefixes: tuple[str, ...]) -> str:
    """Remove the lines of one section that start with any of prefixes (lowercase)."""
    out = []
    in_section = False
    for line in ini_text.splitlines():
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            in_section = stripped.lower() == section_header.lower()
        elif in_section and stripped.lower().startswith(prefixes):
            continue
        out.append(line)
    return "\r\n".join(out) + "\r\n"


def main():
    base_ini_path = SYS / "UT2004.ini"
    base_text = base_ini_path.read_text(encoding="latin1")

    bow_maps = load_bow_maps()

    # 1. Server INI
    srv_text = base_text
    srv_text = update_section_kv(
        srv_text,
        "[URL]",
        {
            "Port": "7799",
            "QueryPort": "7800",
        },
    )
    srv_text = update_section_kv(
        srv_text,
        "[IpDrv.MasterServerUplink]",
        {
            "DoUplink": "False",
            "UplinkToGamespy": "False",
            "SendStats": "False",
            "DoLANBroadcast": "False",
        },
    )
    # Only the ServerActors line: SHMapVoteServerActor puts SHMapPackBase, its own
    # package and the PreviewPacks packages on the download list itself, so drop
    # any SHMapVote lines the base UT2004.ini has to test that.
    srv_text = drop_section_lines(
        srv_text,
        "[Engine.GameEngine]",
        ("serveractors=shmapvote_v", "serverpackages=shmapvote_v", "serverpackages=shmappack"),
    )
    srv_text = update_section_kv(
        srv_text,
        "[Engine.GameEngine]",
        {},
        append_lines=[
            "ServerActors=SHMapVote_v4.SHMapVoteServerActor",
        ],
    )
    srv_text = replace_section(
        srv_text,
        "[xVoting.xVotingHandler]",
        [
            'GameConfig=(GameClass="XGame.xCTFGame",Prefix="CTF",Acronym="CTF",GameName="SHOv2 Test CTF",Mutators="",Options="")',
            'GameConfig=(GameClass="XGame.xDeathMatch",Prefix="DM",Acronym="DM",GameName="DeathMatch",Mutators="",Options="")',
            "VoteTimeLimit=120",
            "ScoreBoardDelay=5",
            "bAutoOpen=True",
            "MidGameVotePercent=50",
            "bScoreMode=False",
            "bAccumulationMode=False",
            "bEliminationMode=False",
            "MinMapCount=2",
            "MapVoteHistoryType=xVoting.MapVoteHistory_INI",
            "RepeatLimit=4",
            "DefaultGameConfig=0",
            "bDefaultToCurrentGameType=True",
            "bMapVote=True",
            "bKickVote=False",
            "bMatchSetup=False",
            "KickPercent=51",
            "bAnonymousKicking=True",
            "MapListLoaderType=SHMapVote_v4.SHTestMapListLoader",
            "ServerNumber=99",
            "CurrentGameConfig=0",
        ],
    )
    test_maps = [f"TestMaps={m}" for m in bow_maps] + [
        "TestMaps=DM-Rankin",
        "TestMaps=DM-Deck17",
        "TestMaps=DM-Antalus",
    ]
    srv_text = replace_section(srv_text, "[SHMapVote_v4.SHTestMapListLoader]", test_maps)

    assert "ServerActors=SHMapVote_v4.SHMapVoteServerActor" in srv_text, "Missing ServerActors=SHMapVote_v4.SHMapVoteServerActor"
    assert "serverpackages=shmap" not in srv_text.lower(), "Test server INI still has SHMap ServerPackages lines"

    srv_ini_path = SYS / "SHMapVote_TestServer.ini"
    srv_ini_path.write_text(srv_text, encoding="latin1")

    # 2. Seeded MapVoteHistory99 inside System/MapVoteHistory.ini
    rng = random.Random(2026)
    sorted_maps = sorted(bow_maps, key=lambda s: s.upper())
    cooldown_picks = {
        sorted_maps[0]: 1,
        sorted_maps[len(sorted_maps) // 4]: 2,
        sorted_maps[len(sorted_maps) // 2]: 3,
        sorted_maps[(len(sorted_maps) * 3) // 4]: 4,
    }
    hist_lines = [
        "[MapVoteHistory99 MapVoteHistory_INI]",
        f"LastMapIndex={len(sorted_maps) - 1}",
    ]
    for m in sorted_maps:
        if m in cooldown_picks:
            seq = cooldown_picks[m]
            played = rng.randint(15, 95)
        else:
            played = rng.randint(0, 88)
            seq = 0 if played == 0 else rng.randint(5, 250)
        hist_lines.append(f'H=(M="{m}",P={played},S={seq},G="",U="")')

    hist_path = SYS / "MapVoteHistory.ini"
    hist_path.write_text("\r\n".join(hist_lines) + "\r\n", encoding="latin1")

    # 3. Client INI (1920x1080 windowed, untouched UT2004.ini)
    cli_text = base_text
    cli_text = update_section_kv(
        cli_text,
        "[WinDrv.WindowsClient]",
        {
            "StartupFullscreen": "False",
            "WindowedViewportX": "1920",
            "WindowedViewportY": "1080",
        },
    )
    cli_ini_path = SYS / "SHMapVote_TestClient.ini"
    cli_ini_path.write_text(cli_text, encoding="latin1")

    print(f"Generated {srv_ini_path} ({len(bow_maps)} CTF maps)")
    print(f"Generated {hist_path} ({len(sorted_maps)} history records, {len(cooldown_picks)} cooldown)")
    print(f"Generated {cli_ini_path} (1920x1080 windowed)")


if __name__ == "__main__":
    main()
