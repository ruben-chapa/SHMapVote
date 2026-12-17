param(
    [string]$InputDir = "",
    [string]$ScanMapsDir = "",
    [string]$UT2004Root = "",
    [string]$PackName = "",
    [int]$TileWidth = 512,
    [int]$TileHeight = 256,
    [switch]$IncludeExisting
)

$ErrorActionPreference = "Stop"

if ($InputDir -eq "") {
    $InputDir = Join-Path $PSScriptRoot "AddMaps"
}

$AddMapsPy = Join-Path $PSScriptRoot "add_maps.py"
if (-not (Test-Path $AddMapsPy)) {
    $AddMapsPy = Join-Path $PSScriptRoot "tools\add_maps.py"
}
if (-not (Test-Path $AddMapsPy)) {
    throw "Could not locate add_maps.py next to add_maps.ps1 or in tools\"
}

$PyArgs = @(
    $AddMapsPy,
    "--input-dir", $InputDir,
    "--tile-width", $TileWidth,
    "--tile-height", $TileHeight
)
if ($ScanMapsDir -ne "") {
    $PyArgs += @("--scan-maps-dir", $ScanMapsDir)
}
if ($UT2004Root -ne "") {
    $PyArgs += @("--ut2004-root", $UT2004Root)
}
if ($PackName -ne "") {
    $PyArgs += @("--pack-name", $PackName)
}
if ($IncludeExisting) {
    $PyArgs += "--include-existing"
}

& python @PyArgs
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
