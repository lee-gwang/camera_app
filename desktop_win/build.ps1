param(
    [switch]$LaunchAfterInstall = $false
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = Split-Path -Parent $root
$srcDir = Join-Path $root 'src'
$libDir = Join-Path $root 'lib'
$distDir = Join-Path $root 'dist'
$installDir = Join-Path $env:LOCALAPPDATA 'CatCamDesktop'

# 실행 중인 프로세스가 있으면 먼저 종료하고 파일 잠금이 풀릴 때까지 대기
Get-Process -Name 'CatCamDesktop' -ErrorAction SilentlyContinue | ForEach-Object {
    try {
        $_.Kill()
        $_.WaitForExit(3000) | Out-Null
    } catch {}
}
Start-Sleep -Milliseconds 300

New-Item -ItemType Directory -Force -Path $distDir | Out-Null
New-Item -ItemType Directory -Force -Path $installDir | Out-Null

$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$wpfDir = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF'
$netDir = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319'

if (-not (Test-Path $csc)) {
    throw "csc.exe를 찾을 수 없습니다: $csc"
}

$exeOut = Join-Path $distDir 'CatCamDesktop.exe'
$csFiles = Get-ChildItem -Path $srcDir -Filter '*.cs' | ForEach-Object { $_.FullName }

# 냥캠 앱 아이콘(.ico) 임시 생성 (실행 파일 자체 아이콘)
$icoPath = Join-Path $distDir 'catcam.ico'
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap 64, 64
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear([System.Drawing.Color]::Transparent)
$fur = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 255, 169, 64))
$pink = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 255, 149, 168))
$eye = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 21, 27, 36))
$g.FillPolygon($fur, [System.Drawing.Point[]]@((New-Object System.Drawing.Point 10,28),(New-Object System.Drawing.Point 14,6),(New-Object System.Drawing.Point 28,20)))
$g.FillPolygon($fur, [System.Drawing.Point[]]@((New-Object System.Drawing.Point 54,28),(New-Object System.Drawing.Point 50,6),(New-Object System.Drawing.Point 36,20)))
$g.FillEllipse($fur, 8, 16, 48, 42)
$g.FillEllipse($eye, 20, 30, 6, 8)
$g.FillEllipse($eye, 38, 30, 6, 8)
$g.FillEllipse($pink, 28, 40, 8, 6)
$g.Dispose()
$icon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
$fs = [System.IO.File]::OpenWrite($icoPath)
$icon.Save($fs)
$fs.Close()
$bmp.Dispose()

$refs = @(
    "/r:$netDir\System.dll",
    "/r:$netDir\System.Core.dll",
    "/r:$netDir\System.Drawing.dll",
    "/r:$netDir\System.Net.Http.dll",
    "/r:$netDir\System.Web.Extensions.dll",
    "/r:$netDir\System.Windows.Forms.dll",
    "/r:$netDir\System.Xaml.dll",
    "/r:$wpfDir\WindowsBase.dll",
    "/r:$wpfDir\PresentationCore.dll",
    "/r:$wpfDir\PresentationFramework.dll",
    "/r:$libDir\zxing.dll",
    "/r:$libDir\zxing.presentation.dll",
    "/r:$libDir\AForge.dll",
    "/r:$libDir\AForge.Video.dll",
    "/r:$libDir\AForge.Video.DirectShow.dll"
)

$assetsDir = Join-Path $root 'assets'
$partsDir = Join-Path $root 'parts'
$resourceFlags = @()
if (Test-Path $assetsDir) {
    Get-ChildItem -Path $assetsDir -Filter '*.png' | ForEach-Object {
        $resourceFlags += "/resource:`"$($_.FullName)`",CatCamDesktop.assets.$($_.Name)"
    }
}
if (Test-Path $partsDir) {
    Get-ChildItem -Path $partsDir -Filter '*.png' | ForEach-Object {
        $resourceFlags += "/resource:`"$($_.FullName)`",CatCamDesktop.parts.$($_.Name)"
    }
    Get-ChildItem -Path $partsDir -Directory | ForEach-Object {
        $breedName = $_.Name
        Get-ChildItem -Path $_.FullName -Filter '*.png' | ForEach-Object {
            $resourceFlags += "/resource:`"$($_.FullName)`",CatCamDesktop.parts.${breedName}.$($_.Name)"
        }
    }
}

Write-Host "CatCamDesktop.exe 컴파일 중..."
& $csc /nologo /target:winexe /optimize+ /win32icon:"$icoPath" /out:"$exeOut" $refs $resourceFlags $csFiles
if ($LASTEXITCODE -ne 0) {
    throw "컴파일 실패 (exit=$LASTEXITCODE)"
}

# 설치 디렉터리로 복사
Copy-Item $exeOut (Join-Path $installDir 'CatCamDesktop.exe') -Force
Copy-Item $icoPath (Join-Path $installDir 'catcam.ico') -Force
Get-ChildItem -Path $libDir -Filter '*.dll' | ForEach-Object {
    Copy-Item $_.FullName (Join-Path $installDir $_.Name) -Force
}

$localEnv = Join-Path $repoRoot 'local.env'
if (Test-Path $localEnv) {
    Copy-Item $localEnv (Join-Path $installDir 'catcam.env') -Force
}

# 바탕화면 및 시작 메뉴 바로가기 생성
$wsh = New-Object -ComObject WScript.Shell
$installedExe = Join-Path $installDir 'CatCamDesktop.exe'
$desktopLnk = Join-Path ([Environment]::GetFolderPath('Desktop')) '냥캠.lnk'
$startMenuLnk = Join-Path "$env:APPDATA\Microsoft\Windows\Start Menu\Programs" '냥캠.lnk'

foreach ($lnkPath in @($desktopLnk, $startMenuLnk)) {
    $sc = $wsh.CreateShortcut($lnkPath)
    $sc.TargetPath = $installedExe
    $sc.WorkingDirectory = $installDir
    $sc.IconLocation = (Join-Path $installDir 'catcam.ico')
    $sc.Description = '냥캠 데스크톱 - 바탕화면 치즈 고양이'
    $sc.Save()
}

Write-Host "설치 완료: $installedExe"
Write-Host "바로가기 생성: $desktopLnk"

if ($LaunchAfterInstall) {
    Start-Process -FilePath 'explorer.exe' -ArgumentList $installedExe
    Write-Host "CatCamDesktop 실행됨!"
}
