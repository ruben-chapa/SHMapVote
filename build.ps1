param(
    [switch]$SkipPack,
    [int]$TileWidth = 512,
    [int]$TileHeight = 256,
    [string]$PackName = "SHMapPack_Bow_v2",
    [string]$ClassName = "BowPreviewPack"
)

$ErrorActionPreference = "Stop"

$RootDir = "C:\UnrealTournament2004"
$SHDir = Join-Path $RootDir "SHMapVote"
$SysDir = Join-Path $RootDir "System"
$DistDir = Join-Path $SHDir "dist"
$DocsDir = Join-Path $SHDir "docs"
$InstDir = Join-Path $SHDir "installer"
$BundleDir = Join-Path $DistDir "SHMapVote_v5_ServerBundle"
$BundleZip = Join-Path $DistDir "SHMapVote_v5_ServerBundle.zip"
$MakeIni = Join-Path $SHDir "make.ini"

$SyncPairs = @(
    @{ Src = (Join-Path $SHDir "src\SHMapPackBase\Classes"); Dst = (Join-Path $RootDir "SHMapPackBase\Classes") },
    @{ Src = (Join-Path $SHDir "src\SHMapVote_v5\Classes");  Dst = (Join-Path $RootDir "SHMapVote_v5\Classes") }
)
foreach ($pair in $SyncPairs) {
    if (Test-Path $pair.Src) {
        New-Item -ItemType Directory -Force -Path $pair.Dst | Out-Null
        Copy-Item -Path "$($pair.Src)\*.uc" -Destination $pair.Dst -Force
    }
}

if (-not $SkipPack) {
    Write-Host "[1/4] Building thumbnail pack $PackName (${TileWidth}x${TileHeight})..." -ForegroundColor Cyan
    python (Join-Path $SHDir "tools\build_pack.py") `
        --manifest (Join-Path $RootDir "ut2004_map_previews\output\manifest.json") `
        --pack-name $PackName `
        --class-name $ClassName `
        --tile-width $TileWidth `
        --tile-height $TileHeight
    if ($LASTEXITCODE -ne 0) {
        throw "build_pack.py failed with exit code $LASTEXITCODE"
    }
} else {
    Write-Host "[1/4] Generating UI textures only (-SkipPack)..." -ForegroundColor Cyan
    python (Join-Path $SHDir "tools\build_pack.py") --ui-tex-only
    if ($LASTEXITCODE -ne 0) {
        throw "build_pack.py --ui-tex-only failed with exit code $LASTEXITCODE"
    }
}

$ReuseBase = $SkipPack -and (Test-Path (Join-Path $SysDir "SHMapPackBase.u"))
$ReusePack = $SkipPack -and (Test-Path (Join-Path $SysDir "$PackName.u"))

Write-Host "[2/4] Cleaning old compiled outputs..." -ForegroundColor Cyan
$CleanFiles = @("SHMapVote_v5.u", "SHMapVote_v5.u.uz2", "SHMapVote_v5.ucl")
if (-not $ReuseBase) { $CleanFiles += @("SHMapPackBase.u", "SHMapPackBase.u.uz2") }
if (-not $ReusePack) { $CleanFiles += @("$PackName.u", "$PackName.u.uz2") }
foreach ($f in $CleanFiles) {
    $p = Join-Path $SysDir $f
    if (Test-Path $p) { Remove-Item $p -Force }
}

Write-Host "[3/4] Compiling packages with UCC.exe..." -ForegroundColor Cyan
if ($ReuseBase) { Write-Host "      Reusing existing SHMapPackBase.u (unchanged GUID)" -ForegroundColor DarkGray }
if ($ReusePack) { Write-Host "      Reusing existing $PackName.u (unchanged GUID)" -ForegroundColor DarkGray }
Push-Location $SysDir
try {
    & .\ucc.exe make INI=..\SHMapVote\make.ini
    if ($LASTEXITCODE -ne 0) {
        throw "ucc.exe make failed with exit code $LASTEXITCODE"
    }

    foreach ($pkg in @("SHMapPackBase.u", "SHMapVote_v5.u", "$PackName.u")) {
        if (-not (Test-Path (Join-Path $SysDir $pkg))) {
            throw "Expected compiled package missing: $pkg"
        }
    }

    Write-Host "[4/4] Compressing .uz2 and exporting .ucl cache..." -ForegroundColor Cyan
    foreach ($pkg in @("SHMapPackBase.u", "SHMapVote_v5.u", "$PackName.u")) {
        $uzPath = Join-Path $SysDir "$pkg.uz2"
        $shouldCompress = ($pkg -eq "SHMapVote_v5.u") -or -not (Test-Path $uzPath) -or ($pkg -eq "SHMapPackBase.u" -and -not $ReuseBase) -or ($pkg -eq "$PackName.u" -and -not $ReusePack)
        if ($shouldCompress) {
            & .\ucc.exe compress $pkg
            if ($LASTEXITCODE -ne 0) { throw "ucc compress $pkg failed" }
        }
    }
    & .\ucc.exe exportcache SHMapVote_v5.u
    if ($LASTEXITCODE -ne 0) { throw "ucc exportcache SHMapVote_v5.u failed" }
} finally {
    Pop-Location
}

New-Item -ItemType Directory -Force -Path $DistDir | Out-Null
$Artifacts = @(
    "SHMapPackBase.u",
    "SHMapPackBase.u.uz2",
    "SHMapVote_v5.u",
    "SHMapVote_v5.u.uz2",
    "SHMapVote_v5.ucl",
    "$PackName.u",
    "$PackName.u.uz2"
)
foreach ($a in $Artifacts) {
    Copy-Item -Path (Join-Path $SysDir $a) -Destination (Join-Path $DistDir $a) -Force
}

# Clean up older v1/v2/v3/v4 bundle files in dist/ if present
foreach ($old in @(
    "SHMapVote_v1_ServerBundle", "SHMapVote_v1_ServerBundle.zip", "SHMapVote_v1.u", "SHMapVote_v1.u.uz2", "SHMapVote_v1.ucl", "SHMapPack_Bow_v1.u", "SHMapPack_Bow_v1.u.uz2",
    "SHMapVote_v2_ServerBundle", "SHMapVote_v2_ServerBundle.zip", "SHMapVote_v2.u", "SHMapVote_v2.u.uz2", "SHMapVote_v2.ucl",
    "SHMapVote_v3_ServerBundle", "SHMapVote_v3_ServerBundle.zip", "SHMapVote_v3.u", "SHMapVote_v3.u.uz2", "SHMapVote_v3.ucl",
    "SHMapVote_v4_ServerBundle", "SHMapVote_v4_ServerBundle.zip", "SHMapVote_v4.u", "SHMapVote_v4.u.uz2", "SHMapVote_v4.ucl"
)) {
    $op = Join-Path $DistDir $old
    if (Test-Path $op) { Remove-Item $op -Recurse -Force }
}

if (Test-Path $BundleDir) { Remove-Item $BundleDir -Recurse -Force }
if (Test-Path $BundleZip) { Remove-Item $BundleZip -Force }

$BundleSys = Join-Path $BundleDir "System"
$BundleRedir = Join-Path $BundleDir "Redirect"
$BundleTools = Join-Path $BundleDir "Tools"
$BundleAddMaps = Join-Path $BundleTools "AddMaps"
New-Item -ItemType Directory -Force -Path $BundleSys, $BundleRedir, $BundleTools, $BundleAddMaps | Out-Null

foreach ($f in @("SHMapPackBase.u", "SHMapVote_v5.u", "SHMapVote_v5.ucl", "$PackName.u")) {
    Copy-Item -Path (Join-Path $SysDir $f) -Destination (Join-Path $BundleSys $f) -Force
}
Copy-Item -Path (Join-Path $InstDir "SHMapVote.ini") -Destination (Join-Path $BundleSys "SHMapVote.ini") -Force

foreach ($uz in @("SHMapPackBase.u.uz2", "SHMapVote_v5.u.uz2", "$PackName.u.uz2")) {
    Copy-Item -Path (Join-Path $SysDir $uz) -Destination (Join-Path $BundleRedir $uz) -Force
}

foreach ($doc in @("install.bat", "install.ps1", "install.sh")) {
    Copy-Item -Path (Join-Path $InstDir $doc) -Destination (Join-Path $BundleDir $doc) -Force
}
Copy-Item -Path (Join-Path $DocsDir "README_ADMIN.md") -Destination (Join-Path $DistDir "README_ADMIN.md") -Force
Copy-Item -Path (Join-Path $DocsDir "README_ADMIN.md") -Destination (Join-Path $BundleDir "README_ADMIN.md") -Force

Copy-Item -Path (Join-Path $SHDir "add_maps.bat") -Destination (Join-Path $BundleTools "add_maps.bat") -Force
Copy-Item -Path (Join-Path $SHDir "add_maps.ps1") -Destination (Join-Path $BundleTools "add_maps.ps1") -Force
Copy-Item -Path (Join-Path $SHDir "make.ini") -Destination (Join-Path $BundleTools "make.ini") -Force
foreach ($t in @("add_maps.py", "build_pack.py", "ue2_extract.py")) {
    Copy-Item -Path (Join-Path $SHDir "tools\$t") -Destination (Join-Path $BundleTools $t) -Force
}
Copy-Item -Path (Join-Path $SHDir "AddMaps\PUT_NEW_MAPS_OR_PNGS_HERE.txt") -Destination (Join-Path $BundleAddMaps "PUT_NEW_MAPS_OR_PNGS_HERE.txt") -Force

Compress-Archive -Path "$BundleDir\*" -DestinationPath $BundleZip -Force

Write-Host "`nBuild succeeded! Dist artifacts:" -ForegroundColor Green
Get-ChildItem $DistDir -File | Select-Object Name, @{Name="MB";Expression={[math]::Round($_.Length / 1MB, 2)}}, Length | Format-Table -AutoSize
