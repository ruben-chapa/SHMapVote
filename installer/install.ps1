param(
    [string]$ServerDir = "",
    [string]$IniName = "UT2004.ini",
    [string]$RedirectDir = "",
    [switch]$Uninstall,
    [switch]$DryRun,
    [switch]$Yes
)

$ErrorActionPreference = "Stop"

$BundleRoot = $PSScriptRoot
$BundleSys = Join-Path $BundleRoot "System"
$BundleRedirect = Join-Path $BundleRoot "Redirect"

$ActorLine = "ServerActors=SHMapVote_v5.SHMapVoteServerActor"
$AllIniLines = @($ActorLine)
# SHMapVoteServerActor puts its packages on the download list itself. Older
# installers added these lines: install leaves them (harmless), uninstall removes them.
$OldPackLines = @(
    "ServerPackages=SHMapPackBase",
    "ServerPackages=SHMapPack_Bow_v2"
)
# Removed on install and on uninstall
$LegacyIniLines = @(
    "ServerActors=SHMapVote_v1.SHMapVoteServerActor",
    "ServerPackages=SHMapVote_v1",
    "ServerPackages=SHMapPack_Bow_v1",
    "ServerActors=SHMapVote_v2.SHMapVoteServerActor",
    "ServerPackages=SHMapVote_v2",
    "ServerActors=SHMapVote_v3.SHMapVoteServerActor",
    "ServerPackages=SHMapVote_v3",
    "ServerActors=SHMapVote_v4.SHMapVoteServerActor",
    "ServerPackages=SHMapVote_v4",
    "ServerActors=SHMapVote_v4b.SHMapVoteServerActor",
    "ServerPackages=SHMapVote_v4b",
    "ServerPackages=SHMapVote_v5"
)
$SettingsSec = "[Settings SHMapVoteSettings]"
$RatingsSec = "[Ratings SHMapRatingsStore]"
# Code packages whose settings and ratings sections can be migrated, newest first
$OldCodePkgs = @("SHMapVote_v4", "SHMapVote_v3", "SHMapVote_v2")
$PkgFiles = @("SHMapPackBase.u", "SHMapVote_v5.u", "SHMapVote_v5.ucl", "SHMapPack_Bow_v2.u")
$LegacyPkgFiles = @("SHMapVote_v1.u", "SHMapVote_v1.ucl", "SHMapPack_Bow_v1.u", "SHMapVote_v2.u", "SHMapVote_v2.ucl", "SHMapVote_v3.u", "SHMapVote_v3.ucl", "SHMapVote_v4.u", "SHMapVote_v4.ucl", "SHMapVote_v4b.u", "SHMapVote_v4b.ucl")
$RedirectFiles = @("SHMapPackBase.u.uz2", "SHMapVote_v5.u.uz2", "SHMapPack_Bow_v2.u.uz2")

function Resolve-ServerDir {
    param([string]$InputDir, [string]$IniFile)

    if ($InputDir -ne "") {
        return (Resolve-Path $InputDir).Path
    }

    $Candidates = @(
        (Get-Location).Path,
        (Split-Path -Parent $BundleRoot),
        "C:\UnrealTournament2004"
    )
    foreach ($c in $Candidates) {
        if ($c -and (Test-Path (Join-Path $c "System\$IniFile"))) {
            return (Resolve-Path $c).Path
        }
    }

    if ($Yes) {
        throw "Could not auto-detect UT2004 server directory. Pass -ServerDir <path>."
    }

    $Prompted = Read-Host "Enter your UT2004 server root folder (containing System\$IniFile)"
    if (-not $Prompted) { throw "No server directory provided." }
    return (Resolve-Path $Prompted).Path
}

function Get-RedirectUrl {
    param([string[]]$Lines)
    $inHttp = $false
    foreach ($l in $Lines) {
        $t = $l.Trim()
        if ($t -match '^\[.*\]$') {
            $inHttp = ($t -ieq "[IpDrv.HTTPDownload]")
            continue
        }
        if ($inHttp -and $t -match '^RedirectToURL=(.*)$') {
            return $Matches[1].Trim()
        }
    }
    return ""
}

function Update-GameEngineIni {
    param(
        [string]$IniPath,
        [bool]$RemoveMode,
        [bool]$PreviewOnly
    )

    $raw = [System.IO.File]::ReadAllText($IniPath, [System.Text.Encoding]::GetEncoding(1252))
    $newline = if ($raw.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = $raw -split "\r?\n"

    $out = New-Object System.Collections.Generic.List[string]
    $inEngine = $false
    $foundEngine = $false
    $existingInEngine = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)

    $removeSet = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($x in $LegacyIniLines) { [void]$removeSet.Add($x) }
    if ($RemoveMode) {
        foreach ($x in ($AllIniLines + $OldPackLines)) { [void]$removeSet.Add($x) }
    }

    $flushEngine = {
        if (-not $RemoveMode) {
            foreach ($req in $AllIniLines) {
                if (-not $existingInEngine.Contains($req)) {
                    $out.Add($req)
                }
            }
        }
    }

    for ($i = 0; $i -lt $lines.Length; $i++) {
        $line = $lines[$i]
        if ($i -eq ($lines.Length - 1) -and $line -eq "" -and $raw.EndsWith("`n")) {
            continue
        }
        $trimmed = $line.Trim()

        if ($trimmed -match '^\[.*\]$') {
            if ($inEngine) {
                & $flushEngine
                $inEngine = $false
            }
            if ($trimmed -ieq "[Engine.GameEngine]") {
                $inEngine = $true
                $foundEngine = $true
                $existingInEngine.Clear()
            }
            $out.Add($line)
            continue
        }

        if ($inEngine) {
            if ($removeSet.Contains($trimmed)) {
                continue
            }
            if ($trimmed -ne "") {
                [void]$existingInEngine.Add($trimmed)
            }
        }
        $out.Add($line)
    }

    if ($inEngine) {
        & $flushEngine
    } elseif (-not $foundEngine -and -not $RemoveMode) {
        $out.Add("")
        $out.Add("[Engine.GameEngine]")
        foreach ($req in $AllIniLines) { $out.Add($req) }
    }

    $newText = [string]::Join($newline, $out) + $newline
    if (-not $PreviewOnly) {
        $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $bakPath = "$IniPath.bak.$stamp"
        Copy-Item -Path $IniPath -Destination $bakPath -Force
        [System.IO.File]::WriteAllText($IniPath, $newText, [System.Text.Encoding]::GetEncoding(1252))
        return $bakPath
    }
    return "(dry-run)"
}

Write-Host "==========================================" -ForegroundColor Cyan
if ($Uninstall) {
    Write-Host " SHMapVote v4 - Server Uninstall" -ForegroundColor Cyan
} else {
    Write-Host " SHMapVote v4 - Server Installer" -ForegroundColor Cyan
}
Write-Host "==========================================" -ForegroundColor Cyan

$TargetRoot = Resolve-ServerDir -InputDir $ServerDir -IniFile $IniName
$TargetSys = Join-Path $TargetRoot "System"
$TargetIni = Join-Path $TargetSys $IniName

if (-not (Test-Path $TargetSys)) { throw "Missing System folder: $TargetSys" }
if (-not (Test-Path $TargetIni)) { throw "Missing INI file: $TargetIni" }

Write-Host "Target Server : $TargetRoot"
Write-Host "Target INI    : $TargetIni"
if ($DryRun) { Write-Host "Mode          : DRY RUN (no files will be modified)" -ForegroundColor Yellow }

if (-not $Yes -and -not $DryRun) {
    $ActionWord = if ($Uninstall) { "uninstall SHMapVote_v5 from" } else { "install SHMapVote_v5 into" }
    $Ans = Read-Host "Proceed to $ActionWord $TargetRoot ? [Y/n]"
    if ($Ans -ne "" -and $Ans -notmatch '^[Yy]') {
        Write-Host "Cancelled."
        exit 0
    }
}

if ($Uninstall) {
    $bak = Update-GameEngineIni -IniPath $TargetIni -RemoveMode $true -PreviewOnly ([bool]$DryRun)
    Write-Host "[1/2] Removed ServerActors/ServerPackages from $IniName (backup: $bak)" -ForegroundColor Green
    foreach ($f in ($PkgFiles + $LegacyPkgFiles)) {
        $dst = Join-Path $TargetSys $f
        if (Test-Path $dst) {
            if (-not $DryRun) { Remove-Item $dst -Force }
            Write-Host "      Removed $dst"
        }
    }
    Write-Host "[2/2] Uninstall complete. (System\SHMapVote.ini and SHMapRatings.ini preserved.)" -ForegroundColor Green
    exit 0
}

foreach ($f in $PkgFiles) {
    $src = Join-Path $BundleSys $f
    if (-not (Test-Path $src)) { throw "Bundle file missing: $src" }
    $dst = Join-Path $TargetSys $f
    if (-not $DryRun) { Copy-Item -Path $src -Destination $dst -Force }
    Write-Host "[1/3] Copied $f -> $dst" -ForegroundColor Green
}

foreach ($lf in $LegacyPkgFiles) {
    $oldDst = Join-Path $TargetSys $lf
    if (Test-Path $oldDst) {
        if (-not $DryRun) { Remove-Item $oldDst -Force }
        Write-Host "      Removed legacy file -> $oldDst" -ForegroundColor DarkGray
    }
}

$DefaultIniSrc = Join-Path $BundleSys "SHMapVote.ini"
$TargetCfg = Join-Path $TargetSys "SHMapVote.ini"
if (-not (Test-Path $TargetCfg)) {
    if (-not $DryRun) { Copy-Item -Path $DefaultIniSrc -Destination $TargetCfg -Force }
    Write-Host "      Created default config -> $TargetCfg"
} else {
    $cfgRaw = [System.IO.File]::ReadAllText($TargetCfg, [System.Text.Encoding]::GetEncoding(1252))
    if ($cfgRaw -notmatch '(?im)^\s*\[Settings SHMapVoteSettings\]') {
        # Copy the newest old section's settings; the old section stays as it is
        $nl = if ($cfgRaw.Contains("`r`n")) { "`r`n" } else { "`n" }
        $srcSec = ""
        foreach ($pkg in $OldCodePkgs) {
            if ($cfgRaw -match "(?im)^\s*\[$pkg\.MutSHMapVote\]") {
                $srcSec = "[$pkg.MutSHMapVote]"
                break
            }
        }
        if ($srcSec -ne "") {
            $lines = $cfgRaw -split "\r?\n"
            $inSrc = $false
            $srcKeys = New-Object System.Collections.Generic.List[string]
            $hasShowTotals = $false
            foreach ($l in $lines) {
                $t = $l.Trim()
                if ($t -match '^\[.*\]$') {
                    $inSrc = ($t -ieq $srcSec)
                    continue
                }
                if ($inSrc -and $t -ne "") {
                    $srcKeys.Add($l)
                    if ($t -match '(?i)^bShowRatingTotals=') { $hasShowTotals = $true }
                }
            }
            if (-not $hasShowTotals) { $srcKeys.Add("bShowRatingTotals=False") }
            if (-not $DryRun) {
                $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
                Copy-Item -Path $TargetCfg -Destination "$TargetCfg.bak.$stamp" -Force
                $addSec = $nl + $SettingsSec + $nl + ([string]::Join($nl, $srcKeys)) + $nl
                [System.IO.File]::AppendAllText($TargetCfg, $addSec, [System.Text.Encoding]::GetEncoding(1252))
            }
            Write-Host "      Migrated $srcSec -> $SettingsSec in SHMapVote.ini" -ForegroundColor Green
        } else {
            if (-not $DryRun) {
                $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
                Copy-Item -Path $TargetCfg -Destination "$TargetCfg.bak.$stamp" -Force
                $addSec = "${nl}${SettingsSec}${nl}PreviewPacks=SHMapPack_Bow_v2.BowPreviewPack${nl}DefaultColumns=3${nl}bAutoFocusSearch=True${nl}bShowRatingTotals=False${nl}"
                [System.IO.File]::AppendAllText($TargetCfg, $addSec, [System.Text.Encoding]::GetEncoding(1252))
            }
            Write-Host "      Upgraded SHMapVote.ini with $SettingsSec" -ForegroundColor Green
        }
    } else {
        Write-Host "      Preserved existing config -> $TargetCfg" -ForegroundColor DarkGray
    }
}

$TargetRatings = Join-Path $TargetSys "SHMapRatings.ini"
if (Test-Path $TargetRatings) {
    $ratRaw = [System.IO.File]::ReadAllText($TargetRatings, [System.Text.Encoding]::GetEncoding(1252))
    $ratOld = ""
    if ($ratRaw -notmatch '(?im)^\s*\[Ratings SHMapRatingsStore\]') {
        foreach ($pkg in $OldCodePkgs) {
            if ($ratRaw -match "(?im)^\s*\[$pkg\.SHMapRatingsStore\]") {
                $ratOld = "[$pkg.SHMapRatingsStore]"
                break
            }
        }
    }
    if ($ratOld -ne "") {
        # Rename the newest old section's heading; older sections stay as they are
        if (-not $DryRun) {
            $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
            Copy-Item -Path $TargetRatings -Destination "$TargetRatings.bak.$stamp" -Force
            $ratNew = [System.Text.RegularExpressions.Regex]::Replace(
                $ratRaw,
                '(?im)^(\s*)' + [System.Text.RegularExpressions.Regex]::Escape($ratOld),
                '${1}' + $RatingsSec
            )
            [System.IO.File]::WriteAllText($TargetRatings, $ratNew, [System.Text.Encoding]::GetEncoding(1252))
        }
        Write-Host "      Migrated $ratOld -> $RatingsSec in SHMapRatings.ini" -ForegroundColor Green
    }
}

$bak = Update-GameEngineIni -IniPath $TargetIni -RemoveMode $false -PreviewOnly ([bool]$DryRun)
Write-Host "[2/3] Updated [Engine.GameEngine] in $IniName (backup: $bak)" -ForegroundColor Green

$IniLines = Get-Content $TargetIni
$RedirectUrl = Get-RedirectUrl -Lines $IniLines

if ($RedirectDir -ne "") {
    if (-not (Test-Path $RedirectDir)) {
        if (-not $DryRun) { New-Item -ItemType Directory -Force -Path $RedirectDir | Out-Null }
    }
    foreach ($uz in $RedirectFiles) {
        $src = Join-Path $BundleRedirect $uz
        $dst = Join-Path $RedirectDir $uz
        if (-not $DryRun) { Copy-Item -Path $src -Destination $dst -Force }
        Write-Host "[3/3] Copied $uz -> $dst" -ForegroundColor Green
    }
} else {
    Write-Host "[3/3] Redirect upload reminder:" -ForegroundColor Yellow
    if ($RedirectUrl -ne "") {
        Write-Host "      Detected RedirectToURL = $RedirectUrl"
    }
    Write-Host "      Upload these files from Redirect\ to your HTTP redirect server:" -ForegroundColor Yellow
    foreach ($uz in $RedirectFiles) {
        Write-Host "        - Redirect\$uz"
    }
}

Write-Host "`nDone! Restart your UT2004 server to activate SHMapVote v5." -ForegroundColor Cyan
