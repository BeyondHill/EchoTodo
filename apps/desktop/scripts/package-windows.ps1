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

  $ReadmeText = @"
回响 EchoTodo Windows 便携版 / Portable Edition v$Version ($Sha)
================================================================
[简体中文]
- 双击 echotodo_desktop.exe 直接启动（免安装，支持中 / EN / 日本語 / 한국어 自动识别）
- 右上角悬浮便签：点击窗口右上角「悬浮便签」图标或系统托盘菜单即可置顶贴边
- 全局快速记录快捷键：Alt + Shift + E
- 关闭窗口默认最小化到系统托盘，右键托盘图标可随时打开、切换悬浮便签、快记或退出
- 官网与网页版：https://echotodo.pdurl.cn/

[English]
- Double-click echotodo_desktop.exe to launch (zero install; auto-detects EN / 中文 / 日本語 / 한국어)
- Top-Right Sticky Note: click the sticky-note button in the title bar or system tray menu
- Global Quick Capture shortcut: Alt + Shift + E
- Closing the window minimizes quietly to the system tray; right-click tray icon to restore or quit
- Official site & Web App: https://echotodo.pdurl.cn/en
"@
  [System.IO.File]::WriteAllText((Join-Path $StageDir "README.txt"), $ReadmeText, [System.Text.UTF8Encoding]::new($false))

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
    Write-Host "    Installer EXE ready (Inno Setup): $LatestSetupPath ($SetupSizeText)" -ForegroundColor Green
  } else {
    $FxDir = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319"
    $CscExe = Join-Path $FxDir "csc.exe"
    $CsSource = Join-Path $DesktopRoot "installer\SetupProgram.cs"
    $AppIcon = Join-Path $DesktopRoot "windows\runner\resources\app_icon.ico"
    if ((Test-Path $CscExe) -and (Test-Path $CsSource)) {
      Write-Host "    Compiling self-contained 4-language Windows Setup.exe via built-in .NET csc.exe..." -ForegroundColor Cyan
      $VersionedSetupPath = Join-Path $DownloadsDir "EchoTodo-Setup-v$Version-$Sha.exe"
      $LatestSetupPath = Join-Path $DownloadsDir "EchoTodo-Setup-latest.exe"
      foreach ($p in @($VersionedSetupPath, $LatestSetupPath)) {
        if (Test-Path $p) { Remove-Item -Force $p }
      }
      $ZipCompDll = Join-Path $FxDir "System.IO.Compression.dll"
      $ZipFsDll = Join-Path $FxDir "System.IO.Compression.FileSystem.dll"
      $CscArgs = @(
        "/nologo",
        "/optimize+",
        "/target:winexe",
        "/platform:x64",
        "/out:$VersionedSetupPath",
        "/reference:System.dll",
        "/reference:System.Core.dll",
        "/reference:System.Drawing.dll",
        "/reference:System.Windows.Forms.dll",
        "/reference:$ZipCompDll",
        "/reference:$ZipFsDll",
        "/resource:$LatestZipPath,EchoTodo.Payload.zip"
      )
      if (Test-Path $AppIcon) {
        $CscArgs += "/win32icon:$AppIcon"
      }
      $CscArgs += $CsSource
      & $CscExe @CscArgs
      if ($LASTEXITCODE -ne 0) {
        throw "csc.exe Setup.exe compilation failed with exit code $LASTEXITCODE"
      }
      Copy-Item -Force $VersionedSetupPath $LatestSetupPath
      $SetupMB = [math]::Round((Get-Item $LatestSetupPath).Length / 1MB, 1)
      $SetupSizeText = "$SetupMB MB"
      $SetupBuilt = $true
      Write-Host "    Installer EXE ready: $LatestSetupPath ($SetupSizeText)" -ForegroundColor Green
    } else {
      Write-Warning "Neither Inno Setup 6 (ISCC.exe) nor built-in csc.exe was found; skipped Setup.exe build."
    }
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
  $ManifestJson = ($Manifest | ConvertTo-Json -Depth 4) + "`n"
  [System.IO.File]::WriteAllText($ManifestPath, $ManifestJson, [System.Text.UTF8Encoding]::new($false))
  Write-Host "==> Download bundle written to: $DownloadsDir (latest.json + packages)" -ForegroundColor Green
} finally {
  Pop-Location
}
