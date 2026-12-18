param(
  [string]$OutDir = "dist"
)

$ErrorActionPreference = "Stop"
$DesktopRoot = Split-Path -Parent $PSScriptRoot
$RepoRoot = Split-Path -Parent (Split-Path -Parent $DesktopRoot)
$Flutter = Join-Path $RepoRoot ".tools\flutter\bin\flutter.bat"
if (-not (Test-Path $Flutter)) {
  $Flutter = "flutter"
}

$Pubspec = Get-Content (Join-Path $DesktopRoot "pubspec.yaml") -Raw
$Version = "0.0.0"
if ($Pubspec -match '(?m)^version:\s*([^\s+]+)') {
  $Version = $Matches[1]
}
$Sha = (git -C $RepoRoot rev-parse --short HEAD).Trim()

Write-Host "==> Building EchoTodo Desktop Windows Release v$Version ($Sha)..." -ForegroundColor Cyan
Push-Location $DesktopRoot
try {
  & $Flutter build windows --release
  if ($LASTEXITCODE -ne 0) {
    throw "flutter build windows --release failed with exit code $LASTEXITCODE"
  }

  $ReleaseDir = Join-Path $DesktopRoot "build\windows\x64\runner\Release"
  if (-not (Test-Path $ReleaseDir)) {
    throw "Release output directory not found: $ReleaseDir"
  }

  $TargetDir = Join-Path $DesktopRoot $OutDir
  New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null

  $StageDir = Join-Path $TargetDir "EchoTodo-Windows-x64"
  if (Test-Path $StageDir) {
    Remove-Item -Recurse -Force $StageDir
  }
  Copy-Item -Recurse -Force $ReleaseDir $StageDir

  @"
回响 EchoTodo Windows 便携版 v$Version ($Sha)
- 双击 echotodo_desktop.exe 启动（或主目录内的可执行文件）
- 全局快速记录快捷键：Alt + Shift + E
- 关闭窗口默认最小化到系统托盘，右键托盘图标可随时打开、快记或退出
- 线上 Web 版：https://echotodo.pdurl.cn/
"@ | Set-Content -Encoding UTF8 (Join-Path $StageDir "README-使用说明.txt")

  $ZipPath = Join-Path $TargetDir "EchoTodo-Windows-x64-v$Version-$Sha.zip"
  if (Test-Path $ZipPath) {
    Remove-Item -Force $ZipPath
  }
  Compress-Archive -Path "$StageDir\*" -DestinationPath $ZipPath -CompressionLevel Optimal
  $SizeMB = [math]::Round((Get-Item $ZipPath).Length / 1MB, 2)
  Write-Host "==> Portable package created: $ZipPath ($SizeMB MB)" -ForegroundColor Green
} finally {
  Pop-Location
}
