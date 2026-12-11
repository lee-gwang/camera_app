<#
.SYNOPSIS
  Doppler에서 냥캠 환경 변수(.env)를 내려받거나(pull) 현재 로컬 파일을 올립니다(push).
.EXAMPLE
  .\tools\sync_env.ps1              # Doppler dev -> local.env 내려받기
  .\tools\sync_env.ps1 -Env prod    # Doppler prod -> prod.env 내려받기
  .\tools\sync_env.ps1 -Push        # local.env -> Doppler dev 올리기
#>
param(
  [ValidateSet('dev', 'prod')]
  [string]$Env = 'dev',
  [switch]$Push
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dopplerConfig = if ($Env -eq 'prod') { 'prd' } else { 'dev' }
$targetFile = if ($Env -eq 'prod') { Join-Path $root 'prod.env' } else { Join-Path $root 'local.env' }

$doppler = (Get-Command doppler -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
if (-not $doppler) {
  $wingetLink = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\doppler.exe'
  if (Test-Path $wingetLink) { $doppler = $wingetLink }
}
if (-not $doppler) {
  Write-Error "doppler CLI가 설치되어 있지 않습니다. 먼저 설치하세요: winget install Doppler.doppler"
}

if ($Push) {
  if (-not (Test-Path $targetFile)) {
    Write-Error "올릴 파일이 없습니다: $targetFile"
  }
  Write-Host "Uploading $targetFile -> Doppler (project: cat-cam, config: $dopplerConfig)..."
  & $doppler secrets upload --project cat-cam --config $dopplerConfig $targetFile
  Write-Host "완료!"
} else {
  Write-Host "Downloading Doppler (project: cat-cam, config: $dopplerConfig) -> $targetFile..."
  $content = & $doppler secrets download --project cat-cam --config $dopplerConfig --no-file --format env
  [System.IO.File]::WriteAllText($targetFile, ($content -join "`n") + "`n", [System.Text.UTF8Encoding]::new($false))
  Write-Host "완료: $targetFile"
}
