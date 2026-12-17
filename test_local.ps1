param(
    [int]$Port = 7799
)

$ErrorActionPreference = "Stop"
$RootDir = "C:\UnrealTournament2004"
$SysDir = Join-Path $RootDir "System"
$ToolsDir = Join-Path $RootDir "SHMapVote\tools"
$ServerLog = Join-Path $SysDir "SHMapVote_TestServer.log"

Write-Host "[1/3] Generating local test INIs & seeded map history..." -ForegroundColor Cyan
python (Join-Path $ToolsDir "setup_local_test.py")
if ($LASTEXITCODE -ne 0) { throw "setup_local_test.py failed" }

if (Test-Path $ServerLog) { Remove-Item $ServerLog -Force }

Write-Host "[2/3] Starting local UT2004 test server on port $Port..." -ForegroundColor Cyan
$ServerArgs = "server CTF-Chrome?game=XGame.xCTFGame INI=SHMapVote_TestServer.ini -log=SHMapVote_TestServer.log"
$ServerProc = Start-Process -FilePath (Join-Path $SysDir "UCC.exe") -ArgumentList $ServerArgs -WorkingDirectory $SysDir -PassThru -WindowStyle Minimized

try {
    $Ready = $false
    for ($i = 0; $i -lt 40; $i++) {
        Start-Sleep -Milliseconds 500
        if ($ServerProc.HasExited) {
            throw "Local server exited unexpectedly (code $($ServerProc.ExitCode)). Check $ServerLog"
        }
        if (Test-Path $ServerLog) {
            $txt = Get-Content $ServerLog -Raw -ErrorAction SilentlyContinue
            if ($txt -match "GameInfo::InitGame|maps loaded") {
                $Ready = $true
                break
            }
        }
    }
    if (-not $Ready) {
        Write-Warning "Server did not print ready marker within 20s; launching client anyway..."
    }
    Start-Sleep -Seconds 2

    Write-Host "[3/3] Launching UT2004 client (1920x1080 windowed) -> 127.0.0.1:$Port" -ForegroundColor Green
    Write-Host "      Tip: Press ESC -> Map Voting, or open console (~) and type: mutate shmapvote" -ForegroundColor Yellow
    $ClientArgs = "127.0.0.1:$Port INI=SHMapVote_TestClient.ini"
    $ClientProc = Start-Process -FilePath (Join-Path $SysDir "UT2004.exe") -ArgumentList $ClientArgs -WorkingDirectory $SysDir -PassThru
    $ClientProc.WaitForExit()
} finally {
    if ($ServerProc -and -not $ServerProc.HasExited) {
        Write-Host "Stopping local test server..." -ForegroundColor Cyan
        Stop-Process -Id $ServerProc.Id -Force -ErrorAction SilentlyContinue
    }
}
