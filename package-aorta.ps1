param(
    [string]$OutDir = "dist",
    [string]$PackageName = "aorta-windows-x64",
    [switch]$SkipBuild,
    [switch]$KeepConsole
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

$localBlood = Join-Path $env:LOCALAPPDATA "Programs\Blood\bin"
if (Test-Path 'M:\DevTools\VSBuildTools\VC\Tools\MSVC\14.44.35207\') {
    $env:PATH = "$localBlood;C:\Program Files\LLVM\bin;" + [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
    $env:VCToolsInstallDir = 'M:\DevTools\VSBuildTools\VC\Tools\MSVC\14.44.35207\'
    $env:INCLUDE = 'M:\DevTools\VSBuildTools\VC\Tools\MSVC\14.44.35207\include;C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0\ucrt;C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0\um;C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0\shared'
} elseif (Test-Path $localBlood) {
    $env:PATH = "$localBlood;" + $env:PATH
}

$distRoot = Join-Path $root $OutDir
$stage = Join-Path $distRoot $PackageName
$zipPath = Join-Path $distRoot "$PackageName.zip"
$sumsPath = Join-Path $distRoot "SHA256SUMS.txt"

$stageServer = Join-Path $stage "aorta-server.exe"
$stageClient = Join-Path $stage "aorta.exe"

if ($SkipBuild) {
    if (-not (Test-Path $stageServer) -or -not (Test-Path $stageClient)) {
        throw "SkipBuild requiere que ya existan $stageServer y $stageClient."
    }
} else {
    if (Test-Path $stage) {
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
    New-Item -ItemType Directory -Path $stage -Force | Out-Null

    Write-Host "[1/5] Compilando aorta-server.exe (--release)..."
    blood build --release server.main -o $stageServer
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    Write-Host "[2/5] Compilando aorta.exe (--release)..."
    blood build --release client.main -o $stageClient
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

if (-not $KeepConsole) {
    $editbin = $null
    if ($env:VCToolsInstallDir) {
        $cand = Join-Path $env:VCToolsInstallDir "bin\Hostx64\x64\editbin.exe"
        if (Test-Path $cand) { $editbin = $cand }
    }
    if (-not $editbin) {
        $vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
        if (Test-Path $vswhere) {
            $vsPath = (& $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath | Select-Object -First 1)
            if ($vsPath) {
                $found = Get-ChildItem -Path (Join-Path $vsPath "VC\Tools\MSVC\*\bin\Hostx64\x64\editbin.exe") -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
                if ($found) { $editbin = $found.FullName }
            }
        }
    }
    if (-not $editbin) {
        $cmd = Get-Command editbin.exe -ErrorAction SilentlyContinue
        if ($cmd) { $editbin = $cmd.Source }
    }
    if (-not $editbin) {
        throw "No se encontro editbin.exe (revisa VCToolsInstallDir o Visual Studio Build Tools)."
    }
    Write-Host "[3/5] Aplicando subsistema Windows GUI a aorta.exe ($editbin)..."
    & $editbin /NOLOGO /SUBSYSTEM:WINDOWS $stageClient
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} else {
    Write-Host "[3/5] Manteniendo subsistema consola en aorta.exe (-KeepConsole)."
}

Write-Host "[4/5] Copiando recursos de ejecucion y lanzadores..."
$assetsDst = Join-Path $stage "assets"
$fontsDst = Join-Path $stage "fonts"
New-Item -ItemType Directory -Path $assetsDst -Force | Out-Null
New-Item -ItemType Directory -Path $fontsDst -Force | Out-Null

foreach ($img in @("aorta-mark.png", "aorta-backdrop.png", "aorta-guild-banner.png")) {
    Copy-Item -LiteralPath (Join-Path $root "assets\$img") -Destination (Join-Path $assetsDst $img) -Force
}
$packDst = Join-Path $assetsDst "pack"
New-Item -ItemType Directory -Path $packDst -Force | Out-Null
$packFiles = @(
    "a01_dm_backdrop.png",
    "a02_sidebar_texture.png",
    "a03_members_texture.png",
    "a04_rail_texture.png",
    "a05_modal_header_art.png",
    "a06_composer_glow_bg.png",
    "a07_crest_general.png",
    "a08_crest_design.png",
    "a09_crest_random.png",
    "a10_crest_dev.png",
    "a11_crest_dm.png",
    "a12_crest_voice.png",
    "a13_banner_crimson_velvet.png",
    "a14_banner_obsidian_glass.png",
    "a15_banner_rose_alchemy.png",
    "a16_banner_emerald_pulse.png",
    "a17_banner_amethyst_vein.png",
    "a18_banner_ember_forge.png",
    "a19_guild_emblem_citadel.png",
    "a20_guild_emblem_forge.png",
    "a21_guild_emblem_nexus.png",
    "a22_guild_emblem_sanctum.png",
    "a23_guild_emblem_pulse.png",
    "a24_frame_crimson.png",
    "a25_frame_rose.png",
    "a26_frame_emerald.png",
    "a27_frame_violet.png",
    "a28_frame_ember.png",
    "a29_badge_founder.png",
    "a30_badge_blood.png",
    "a31_empty_chat.png",
    "a32_empty_audit.png"
)
foreach ($p in $packFiles) {
    Copy-Item -LiteralPath (Join-Path $root "assets\pack\$p") -Destination (Join-Path $packDst $p) -Force
}
$bgDst = Join-Path $assetsDst "backgrounds"
New-Item -ItemType Directory -Path $bgDst -Force | Out-Null
Copy-Item -Path (Join-Path $root "assets\backgrounds\*.png") -Destination $bgDst -Force
Copy-Item -Path (Join-Path $root "fonts\*") -Destination $fontsDst -Force
Copy-Item -LiteralPath (Join-Path $root "Caddyfile") -Destination (Join-Path $stage "Caddyfile") -Force

$startAortaBat = @'
@echo off
setlocal
cd /d "%~dp0"
if not defined AORTA_HOST set "AORTA_HOST=127.0.0.1"
if not defined AORTA_PORT set "AORTA_PORT=8787"
if not defined AORTA_INVITE set "AORTA_INVITE=aorta-dev"

set "AORTA_DIR_WRITABLE=1"
(echo test>"%~dp0.aorta_write_test") 2>nul && (del /q "%~dp0.aorta_write_test" >nul 2>&1) || set "AORTA_DIR_WRITABLE=0"
if "%AORTA_DIR_WRITABLE%"=="0" (
    if not exist "%APPDATA%\Aorta\uploads" mkdir "%APPDATA%\Aorta\uploads" >nul 2>&1
    if not defined AORTA_DB set "AORTA_DB=%APPDATA%\Aorta\aorta.db"
    if not defined AORTA_UPLOADS_DIR set "AORTA_UPLOADS_DIR=%APPDATA%\Aorta\uploads"
) else (
    if not defined AORTA_DB set "AORTA_DB=aorta.db"
    if not defined AORTA_UPLOADS_DIR set "AORTA_UPLOADS_DIR=uploads"
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $port=[int]$env:AORTA_PORT; $hostAddr=if($env:AORTA_HOST -eq '0.0.0.0'){'127.0.0.1'}else{$env:AORTA_HOST}; function Test-Port($h,$p){try{$c=New-Object Net.Sockets.TcpClient;$ar=$c.BeginConnect($h,$p,$null,$null);$ok=$ar.AsyncWaitHandle.WaitOne(200,$false);if($ok){$c.EndConnect($ar)};$c.Close();return $ok}catch{return $false}}; function Test-Health($h,$p){try{$r=Invoke-RestMethod -Uri ('http://'+$h+':'+$p+'/api/health') -TimeoutSec 1;return ($r -and $r.ok -eq $true)}catch{return $false}}; $srv=$null; try { if(Test-Health $hostAddr $port){ Write-Host ('Reutilizando Aorta Server en http://'+$hostAddr+':'+$port) } elseif(Test-Port $hostAddr $port){ Write-Host ('ERROR: El puerto '+$port+' ya esta ocupado por otro programa. Cambia AORTA_PORT o cierra el proceso en ese puerto.') -ForegroundColor Red; exit 2 } else { $srv=Start-Process -FilePath '.\aorta-server.exe' -WorkingDirectory (Get-Location).Path -WindowStyle Minimized -PassThru; $ready=$false; for($i=0;$i -lt 34;$i++){ if($srv.HasExited){ Write-Host ('ERROR: aorta-server.exe se cerro inesperadamente (codigo '+$srv.ExitCode+').') -ForegroundColor Red; exit 3 }; if(Test-Health $hostAddr $port){ $ready=$true; break }; Start-Sleep -Milliseconds 150 }; if(-not $ready){ Write-Host ('ERROR: Tiempo de espera agotado esperando /api/health en http://'+$hostAddr+':'+$port+'.') -ForegroundColor Red; exit 4 } }; Start-Process -FilePath '.\aorta.exe' -WorkingDirectory (Get-Location).Path -Wait } finally { if($srv -and -not $srv.HasExited){ try{ $null=$srv.CloseMainWindow(); if(-not $srv.WaitForExit(1500)){ Stop-Process -Id $srv.Id -Force } }catch{ Stop-Process -Id $srv.Id -Force } } }"
if errorlevel 1 (
    echo.
    pause
)
endlocal
'@
Set-Content -LiteralPath (Join-Path $stage "Start-Aorta.bat") -Value $startAortaBat -Encoding Ascii

$startServerBat = @'
@echo off
setlocal
cd /d "%~dp0"
if not defined AORTA_HOST set "AORTA_HOST=127.0.0.1"
if not defined AORTA_PORT set "AORTA_PORT=8787"
if not defined AORTA_INVITE set "AORTA_INVITE=aorta-dev"
if not defined AORTA_DB set "AORTA_DB=aorta.db"
if not defined AORTA_UPLOADS_DIR set "AORTA_UPLOADS_DIR=uploads"

echo Iniciando Aorta Server en http://%AORTA_HOST%:%AORTA_PORT% ...
if "%AORTA_HOST%"=="127.0.0.1" (
    echo Nota: solo accesible en este equipo ^(ideal detras de Caddy^). Para red local usa: set AORTA_HOST=0.0.0.0
)
if "%AORTA_INVITE%"=="aorta-dev" (
    echo AVISO: usando codigo de invitacion por defecto ^(aorta-dev^). Cambia AORTA_INVITE antes de compartirlo.
)
.\aorta-server.exe
if errorlevel 1 (
    echo.
    echo aorta-server.exe termino con error %errorlevel%.
    pause
)
endlocal
'@
Set-Content -LiteralPath (Join-Path $stage "Start-Server.bat") -Value $startServerBat -Encoding Ascii

$readme = @'
Aorta (Windows x64 - Portable Release)
=====================================

Contenido
- aorta.exe          Cliente nativo GPU (Direct3D 12, sin ventana de consola).
- aorta-server.exe   Servidor HTTP/WebSocket + SQLite + almacenamiento de adjuntos.
- Start-Aorta.bat    Arranca el servidor local (si el puerto no esta en uso) y abre aorta.exe.
- Start-Server.bat  Inicia solo el servidor en 0.0.0.0:8787 para red local o detras de Caddy.
- Caddyfile         Plantilla de proxy inverso HTTPS/WSS (ver comentarios dentro).
- assets/, fonts/   Recursos visuales y tipografias (mantener junto a aorta.exe).

Uso rapido
1. Solo cliente (conectarse a un servidor existente):
   Ejecuta aorta.exe e introduce la URL del servidor y el codigo de invitacion.
2. Todo en local (probar servidor + cliente):
   Ejecuta Start-Aorta.bat. Al cerrar aorta.exe se detiene el servidor iniciado por el script.
3. Alojar servidor para amigos:
   Edita AORTA_INVITE (y opcionalmente AORTA_PORT/AORTA_DB/AORTA_UPLOADS_DIR) antes de ejecutar
   Start-Server.bat, y publica el puerto detras de Caddy con HTTPS/WSS usando Caddyfile.

Datos generados
- Base de datos SQLite y adjuntos: aorta.db y carpeta uploads\ (junto al servidor).
- Descargas de adjuntos del cliente: %USERPROFILE%\Downloads\Aorta

Requisitos
- Windows 10/11 x64 con soporte Direct3D 12.
- Microsoft Visual C++ 2015-2022 Redistributable (x64) si no esta ya instalado.
'@
Set-Content -LiteralPath (Join-Path $stage "README.txt") -Value $readme -Encoding UTF8

Write-Host "[5/5] Verificando lista blanca (V01), ZIP y SHA256SUMS.txt..."
$allowedExact = @(
    "aorta.exe",
    "aorta-server.exe",
    "Caddyfile",
    "README.txt",
    "Start-Aorta.bat",
    "Start-Server.bat",
    "assets\aorta-mark.png",
    "assets\aorta-backdrop.png",
    "assets\aorta-guild-banner.png"
) + ($packFiles | ForEach-Object { "assets\pack\$_" }) + @(
    "assets\backgrounds\bg_aorta_hero.png",
    "assets\backgrounds\bg_obsidian_silk.png",
    "assets\backgrounds\bg_crimson_velvet.png",
    "assets\backgrounds\bg_midnight_cathedral.png",
    "assets\backgrounds\bg_emerald_eclipse.png",
    "assets\backgrounds\bg_amethyst_mist.png",
    "assets\backgrounds\bg_ember_horizon.png",
    "assets\backgrounds\thumb_aorta_hero.png",
    "assets\backgrounds\thumb_obsidian_silk.png",
    "assets\backgrounds\thumb_crimson_velvet.png",
    "assets\backgrounds\thumb_midnight_cathedral.png",
    "assets\backgrounds\thumb_emerald_eclipse.png",
    "assets\backgrounds\thumb_amethyst_mist.png",
    "assets\backgrounds\thumb_ember_horizon.png"
)
$stageFiles = Get-ChildItem -LiteralPath $stage -Recurse -File
foreach ($f in $stageFiles) {
    $rel = $f.FullName.Substring($stage.Length + 1)
    $okExact = $allowedExact -contains $rel
    $okFont = ($rel -like "fonts\*.ttf") -or ($rel -like "fonts\*-OFL.txt")
    if (-not ($okExact -or $okFont)) {
        throw "V01 anti-leak gate: archivo no permitido en la distribucion: $rel"
    }
}
if (Test-Path $zipPath) {
    Remove-Item -LiteralPath $zipPath -Force
}
Compress-Archive -Path "$stage\*" -DestinationPath $zipPath -Force

$lines = foreach ($rel in @("$PackageName.zip", "$PackageName/aorta.exe", "$PackageName/aorta-server.exe")) {
    $full = Join-Path $distRoot ($rel -replace '/', '\')
    $hash = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $rel"
}
Set-Content -LiteralPath $sumsPath -Value $lines -Encoding Ascii

Write-Host ""
Write-Host "Empaquetado completado:"
Get-Item $stageClient, $stageServer, $zipPath, $sumsPath | Format-Table Name, Length -AutoSize
Write-Host ""
Get-Content $sumsPath
