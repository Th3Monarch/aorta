param(
    [switch]$Build,
    [switch]$Server,
    [switch]$Client,
    [int]$Port = 8787,
    [string]$HostAddr = "127.0.0.1",
    [string]$Invite = "vein-dev",
    [string]$Db = "vein.db",
    [string]$UploadsDir = "uploads"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

$env:PATH = "$env:LOCALAPPDATA\Programs\Blood\bin;C:\Program Files\LLVM\bin;" + [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:VCToolsInstallDir = 'M:\DevTools\VSBuildTools\VC\Tools\MSVC\14.44.35207\'
$env:INCLUDE = 'M:\DevTools\VSBuildTools\VC\Tools\MSVC\14.44.35207\include;C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0\ucrt;C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0\um;C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0\shared'

$srvExe = Join-Path $root "vein-server.exe"
$cliExe = Join-Path $root "vein.exe"

if ($Build -or (-not (Test-Path $srvExe)) -or (-not (Test-Path $cliExe))) {
    blood build server.main -o $srvExe
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    blood build client.main -o $cliExe
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    if ($Build -and (-not $Server) -and (-not $Client)) { exit 0 }
}

$env:VEIN_HOST = $HostAddr
$env:VEIN_PORT = "$Port"
$env:VEIN_INVITE = $Invite
$env:VEIN_DB = $Db
$env:VEIN_UPLOADS_DIR = $UploadsDir

if ($Server -and (-not $Client)) {
    & $srvExe
    exit $LASTEXITCODE
}

if ($Client -and (-not $Server)) {
    & $cliExe
    exit $LASTEXITCODE
}

$srvProc = Start-Process -FilePath $srvExe -WorkingDirectory $root -PassThru -WindowStyle Minimized
try {
    Start-Sleep -Milliseconds 400
    & $cliExe
} finally {
    if ($srvProc -and (-not $srvProc.HasExited)) {
        Stop-Process -Id $srvProc.Id -Force
    }
}
