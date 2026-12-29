param(
  [string]$OutDir = "dist"
)

$ErrorActionPreference = "Stop"
$DesktopRoot = Split-Path -Parent $PSScriptRoot
$RepoRoot = Split-Path -Parent (Split-Path -Parent $DesktopRoot)
$FlutterRoot = Join-Path $RepoRoot ".tools\flutter"
$DartExe = Join-Path $FlutterRoot "bin\cache\dart-sdk\bin\dart.exe"
$FlutterSnapshot = Join-Path $FlutterRoot "bin\cache\flutter_tools.snapshot"

$Pubspec = Get-Content (Join-Path $DesktopRoot "pubspec.yaml") -Raw
$Version = "0.3.0"
if ($Pubspec -match '(?m)^version:\s*([^\s+]+)') {
  $Version = $Matches[1]
}
$Sha = (git -C $RepoRoot rev-parse --short HEAD).Trim()

Write-Host "==> [1/3] Building EchoTodo Desktop Windows Release v$Version ($Sha)..." -ForegroundColor Cyan
Push-Location $DesktopRoot
try {
  if ((Test-Path $DartExe) -and (Test-Path $FlutterSnapshot)) {
    $env:FLUTTER_ROOT = $FlutterRoot
    & $DartExe $FlutterSnapshot --no-version-check build windows --release --no-pub
  } else {
    & flutter build windows --release
  }
  if ($LASTEXITCODE -ne 0) {
    throw "flutter build windows --release failed with exit code $LASTEXITCODE"
  }

  $ReleaseDir = Join-Path $DesktopRoot "build\windows\x64\runner\Release"
  if (-not (Test-Path $ReleaseDir)) {
    throw "Release output directory not found: $ReleaseDir"
  }

  $TargetDir = Join-Path $DesktopRoot $OutDir
  New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null

  $DownloadsDir = Join-Path $TargetDir "downloads"
  New-Item -ItemType Directory -Force -Path $DownloadsDir | Out-Null

  $StageDir = Join-Path $TargetDir "EchoTodo-Windows-x64"
  if (Test-Path $StageDir) {
    Remove-Item -Recurse -Force $StageDir
  }
  Copy-Item -Recurse -Force $ReleaseDir $StageDir

  @"
回响 EchoTodo Windows 便携版 v$Version ($Sha)
- 双击 echotodo_desktop.exe 启动
- 右上角悬浮便签：点击窗口右上角「悬浮便签」按钮或系统托盘菜单即可置顶贴边
- 全局快速记录快捷键：Alt + Shift + E
- 关闭窗口默认最小化到系统托盘，右键托盘图标可随时打开、切换悬浮便签、快记或退出
- 线上官网与网页版：https://echotodo.pdurl.cn/
"@ | Set-Content -Encoding UTF8 (Join-Path $StageDir "README-使用说明.txt")

  Write-Host "==> [2/3] Creating Portable ZIP archive..." -ForegroundColor Cyan
  $VersionedZipName = "EchoTodo-Windows-x64-v$Version-$Sha.zip"
  $VersionedZipPath = Join-Path $DownloadsDir $VersionedZipName
  $LatestZipPath = Join-Path $DownloadsDir "EchoTodo-Windows-x64-latest.zip"
  foreach ($p in @($VersionedZipPath, $LatestZipPath)) {
    if (Test-Path $p) { Remove-Item -Force $p }
  }
  Compress-Archive -Path "$StageDir\*" -DestinationPath $VersionedZipPath -CompressionLevel Optimal
  Copy-Item -Force $VersionedZipPath $LatestZipPath
  $ZipSizeMB = [math]::Round((Get-Item $LatestZipPath).Length / 1MB, 1)
  Write-Host "    Portable ZIP ready: $LatestZipPath ($ZipSizeMB MB)" -ForegroundColor Green

  Write-Host "==> [3/3] Building Windows Setup.exe installer (Inno Setup 6)..." -ForegroundColor Cyan
  $IsccCandidates = @(
    (Get-Command ISCC.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
    "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
    "C:\Program Files\Inno Setup 6\ISCC.exe",
    (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe")
  )
  $Iscc = $IsccCandidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
  $IssFile = Join-Path $DesktopRoot "installer\echotodo.iss"
  $SetupSizeText = "安装版 (.exe)"
  $SetupBuilt = $false

  if ($Iscc -and (Test-Path $IssFile)) {
    $VersionedSetupBase = "EchoTodo-Setup-v$Version-$Sha"
    & $Iscc "/DMyAppVersion=$Version" "/DStageDir=$StageDir" "/DOutDir=$DownloadsDir" "/DOutBaseName=$VersionedSetupBase" $IssFile
    if ($LASTEXITCODE -ne 0) {
      throw "Inno Setup compilation failed with exit code $LASTEXITCODE"
    }
    $VersionedSetupPath = Join-Path $DownloadsDir "$VersionedSetupBase.exe"
    $LatestSetupPath = Join-Path $DownloadsDir "EchoTodo-Setup-latest.exe"
    Copy-Item -Force $VersionedSetupPath $LatestSetupPath
    $SetupMB = [math]::Round((Get-Item $LatestSetupPath).Length / 1MB, 1)
    $SetupSizeText = "$SetupMB MB"
    $SetupBuilt = $true
    Write-Host "    Installer EXE ready: $LatestSetupPath ($SetupSizeText)" -ForegroundColor Green
  } else {
    Write-Warning "Inno Setup 6 (ISCC.exe) not found on this machine; skipped Setup.exe build."
    Write-Host "    Tip: Install Inno Setup 6 (e.g. 'winget install JRSoftware.InnoSetup') and re-run this script to generate EchoTodo-Setup-latest.exe." -ForegroundColor Yellow
  }

  $Manifest = [ordered]@{
    version      = "v$Version"
    sha          = $Sha
    releasedAt   = (Get-Date).ToString("yyyy-MM-dd")
    setupUrl     = "/downloads/EchoTodo-Setup-latest.exe"
    setupSize    = $SetupSizeText
    setupReady   = $SetupBuilt
    portableUrl  = "/downloads/EchoTodo-Windows-x64-latest.zip"
    portableSize = "$ZipSizeMB MB"
  }
  $ManifestPath = Join-Path $DownloadsDir "latest.json"
  ($Manifest | ConvertTo-Json -Depth 4) | Set-Content -Encoding UTF8 $ManifestPath
  Write-Host "==> Download bundle written to: $DownloadsDir (latest.json + packages)" -ForegroundColor Green
} finally {
  Pop-Location
}
