#Requires -Version 5.1
<#
.SYNOPSIS
  Build an offline Windows deployment ZIP for InSight Care Backend.
#>
[CmdletBinding()]
param(
  [string]$KitDir = 'C:\OfflineKits\InSightCare',
  [string]$OutDir = '',
  [string]$NodeZipName = 'node-v24.19.0-win-x64.zip',
  [string]$NodeRuntimeDir = '',
  [ValidateSet(17, 18)]
  [int]$PostgresMajor = 18
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot '..\..')
if (-not $OutDir) {
  $OutDir = Join-Path $RepoRoot 'dist-offline'
}

function Assert-File {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) {
    throw "Required file not found: $Path"
  }
}

function Get-Sha256 {
  param([string]$Path)
  return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$Yarn = Join-Path $RepoRoot 'yarn.cmd'
if (-not (Test-Path -LiteralPath $Yarn)) {
  $YarnCmd = Get-Command yarn.cmd -ErrorAction SilentlyContinue
  if (-not $YarnCmd) {
    throw 'yarn.cmd not found. Install Yarn Classic and retry.'
  }
  $Yarn = $YarnCmd.Source
}

$NodeZip = Join-Path $KitDir $NodeZipName
$PgInstaller = Get-ChildItem `
  -LiteralPath $KitDir `
  -Filter "postgresql-$PostgresMajor*-windows-x64.exe" |
  Select-Object -First 1
$WinSw = Join-Path $KitDir 'WinSW-x64.exe'
$VcRedist = Join-Path $KitDir 'vc_redist.x64.exe'
$NodeSums = Join-Path $KitDir 'SHASUMS256.txt'

if (-not $NodeRuntimeDir) {
  Assert-File $NodeZip
} elseif (-not (Test-Path -LiteralPath (Join-Path $NodeRuntimeDir 'node.exe'))) {
  throw "node.exe not found in NodeRuntimeDir: $NodeRuntimeDir"
}
Assert-File $WinSw
Assert-File $VcRedist
if (-not $PgInstaller) {
  throw "PostgreSQL $PostgresMajor installer not found in $KitDir"
}

Write-Host "Verifying Node.js zip checksum..."
$expected = $null
if (-not $NodeRuntimeDir -and (Test-Path -LiteralPath $NodeSums)) {
  $expected = (
    Select-String `
      -LiteralPath $NodeSums `
      -Pattern ([regex]::Escape($NodeZipName)) `
      -ErrorAction SilentlyContinue |
      ForEach-Object { ($_ -split '\s+')[0] } |
      Select-Object -First 1
  )
}
$nodeSourcePath = if ($NodeRuntimeDir) {
  Join-Path $NodeRuntimeDir 'node.exe'
} else {
  $NodeZip
}
$actual = Get-Sha256 $nodeSourcePath
if (-not $NodeRuntimeDir -and $expected -and ($actual -ne $expected.ToLowerInvariant())) {
  throw "Node zip checksum mismatch. expected=$expected actual=$actual"
}

$env:HUSKY = '0'
Push-Location $RepoRoot
try {
  Write-Host "Installing dependencies with yarn..."
  & $Yarn install --frozen-lockfile
  if ($LASTEXITCODE -ne 0) { throw "yarn install failed with exit code $LASTEXITCODE" }

  Write-Host "Building production dist..."
  & $Yarn build:prod
  if ($LASTEXITCODE -ne 0) { throw "yarn build:prod failed with exit code $LASTEXITCODE" }
}
finally {
  Pop-Location
}

$BundleName = 'InSightCare-BE-offline'
$Stage = Join-Path $OutDir $BundleName
if (Test-Path -LiteralPath $Stage) {
  Remove-Item -LiteralPath $Stage -Recurse -Force
}

$AppDir = Join-Path $Stage 'app'
$RuntimeDir = Join-Path $Stage 'runtime'
$ToolsDir = Join-Path $Stage 'tools'
$PostgresDir = Join-Path $Stage 'postgres'
New-Item -ItemType Directory -Force -Path $AppDir, $RuntimeDir, $ToolsDir, $PostgresDir, (Join-Path $AppDir 'public\uploads'), (Join-Path $AppDir 'logs') | Out-Null

Write-Host "Copying compiled app..."
Copy-Item -LiteralPath (Join-Path $RepoRoot 'dist') -Destination (Join-Path $AppDir 'dist') -Recurse
Copy-Item -LiteralPath (Join-Path $RepoRoot 'package.json') -Destination (Join-Path $AppDir 'package.json')
Copy-Item -LiteralPath (Join-Path $RepoRoot 'yarn.lock') -Destination (Join-Path $AppDir 'yarn.lock')
$UploadsKeep = Join-Path $RepoRoot 'public\uploads\.gitkeep'
if (Test-Path -LiteralPath $UploadsKeep) {
  Copy-Item -LiteralPath $UploadsKeep -Destination (Join-Path $AppDir 'public\uploads\.gitkeep')
}

Write-Host "Installing production node_modules into bundle..."
Push-Location $AppDir
try {
  $env:HUSKY = '0'
  & $Yarn install --frozen-lockfile --production
  if ($LASTEXITCODE -ne 0) { throw "production yarn install failed with exit code $LASTEXITCODE" }
}
finally {
  Pop-Location
}

if ($NodeRuntimeDir) {
  Write-Host "Copying installed Node.js runtime..."
  Copy-Item -Path (Join-Path $NodeRuntimeDir '*') -Destination $RuntimeDir -Recurse -Force
} else {
  Write-Host "Extracting portable Node.js..."
  $ExtractTmp = Join-Path $OutDir 'node-extract-tmp'
  if (Test-Path -LiteralPath $ExtractTmp) {
    Remove-Item -LiteralPath $ExtractTmp -Recurse -Force
  }
  Expand-Archive -LiteralPath $NodeZip -DestinationPath $ExtractTmp -Force
  $NodeRoot = Get-ChildItem -LiteralPath $ExtractTmp -Directory |
    Select-Object -First 1
  Copy-Item -Path (Join-Path $NodeRoot.FullName '*') -Destination $RuntimeDir -Recurse -Force
  Remove-Item -LiteralPath $ExtractTmp -Recurse -Force
}

Copy-Item -LiteralPath $WinSw -Destination (Join-Path $ToolsDir 'WinSW-x64.exe')
Copy-Item -LiteralPath $VcRedist -Destination (Join-Path $ToolsDir 'vc_redist.x64.exe')
Copy-Item -LiteralPath $PgInstaller.FullName -Destination (Join-Path $PostgresDir $PgInstaller.Name)
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'InSightCare-BE.xml') -Destination (Join-Path $AppDir 'InSightCare-BE.xml')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '.env.production.template') -Destination (Join-Path $AppDir '.env.production.template')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'generate-jwt-keys.js') -Destination (Join-Path $ToolsDir 'generate-jwt-keys.js')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'install.ps1') -Destination (Join-Path $Stage 'install.ps1')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'uninstall.ps1') -Destination (Join-Path $Stage 'uninstall.ps1')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'smoke-test.ps1') -Destination (Join-Path $Stage 'smoke-test.ps1')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'README-INSTALL-VI.md') -Destination (Join-Path $Stage 'README-INSTALL-VI.md')
Copy-Item -LiteralPath $WinSw -Destination (Join-Path $AppDir 'InSightCare-BE.exe')

$Checksums = @(
  "SHA256  $($actual)  runtime-source/$(Split-Path $nodeSourcePath -Leaf)"
  "SHA256  $(Get-Sha256 $WinSw)  kits/WinSW-x64.exe"
  "SHA256  $(Get-Sha256 $VcRedist)  kits/vc_redist.x64.exe"
  "SHA256  $(Get-Sha256 $PgInstaller.FullName)  kits/$($PgInstaller.Name)"
  "NodeRuntime  $((& (Join-Path $RuntimeDir 'node.exe') --version))"
  "BuiltAt  $([DateTimeOffset]::Now.ToString('o'))"
)
Set-Content -LiteralPath (Join-Path $Stage 'CHECKSUMS.txt') -Value $Checksums -Encoding UTF8

$ZipPath = Join-Path $OutDir "$BundleName.zip"
if (Test-Path -LiteralPath $ZipPath) {
  Remove-Item -LiteralPath $ZipPath -Force
}
Write-Host "Creating $ZipPath ..."
Compress-Archive -Path $Stage -DestinationPath $ZipPath -CompressionLevel Optimal

Write-Host "Offline bundle ready:"
Write-Host "  Folder: $Stage"
Write-Host "  Zip:    $ZipPath"
