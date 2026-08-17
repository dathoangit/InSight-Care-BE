#Requires -Version 5.1
<#
.SYNOPSIS
  Install InSight Care Backend on Windows Server (offline).
#>
[CmdletBinding()]
param(
  [string]$InstallRoot = 'C:\InSightCare\BE',
  [string]$DbPassword = 'postgres',
  [string]$DbName = 'insight-care',
  [string]$DbUser = 'postgres',
  [int]$AppPort = 8081,
  [int]$DbPort = 5432,
  [ValidateSet(17, 18)]
  [int]$PostgresMajor = 18,
  [string]$AdminPassword = '0123456789',
  [switch]$SkipPostgresInstall,
  [switch]$SkipVcRedist,
  [switch]$SkipFirewall
)

$ErrorActionPreference = 'Stop'

function Test-Administrator {
  $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal($identity)
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Set-EnvValue {
  param(
    [string]$Content,
    [string]$Name,
    [string]$Value
  )
  $escaped = [regex]::Escape($Name)
  $pattern = "(?m)^$escaped=.*$"
  $line = "$Name=$Value"
  if ($Content -match $pattern) {
    return [regex]::Replace($Content, $pattern, [System.Text.RegularExpressions.MatchEvaluator] { $line })
  }
  return $Content.TrimEnd() + "`r`n$line`r`n"
}

if (-not (Test-Administrator)) {
  throw 'install.ps1 must run from an elevated PowerShell (Run as Administrator).'
}

$BundleRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$AppSrc = Join-Path $BundleRoot 'app'
$RuntimeSrc = Join-Path $BundleRoot 'runtime'
$ToolsSrc = Join-Path $BundleRoot 'tools'
$PostgresSrc = Join-Path $BundleRoot 'postgres'

foreach ($required in @($AppSrc, $RuntimeSrc, $ToolsSrc, $PostgresSrc)) {
  if (-not (Test-Path -LiteralPath $required)) {
    throw "Bundle is incomplete. Missing: $required"
  }
}

New-Item -ItemType Directory -Force -Path $InstallRoot | Out-Null
Write-Host "Copying bundle to $InstallRoot ..."
Copy-Item -Path (Join-Path $BundleRoot '*') -Destination $InstallRoot -Recurse -Force

$AppDir = Join-Path $InstallRoot 'app'
$RuntimeDir = Join-Path $InstallRoot 'runtime'
$NodeExe = Join-Path $RuntimeDir 'node.exe'
$ServiceExe = Join-Path $AppDir 'InSightCare-BE.exe'
$EnvFile = Join-Path $AppDir '.env'
$EnvTemplate = Join-Path $AppDir '.env.production.template'

if (-not $SkipVcRedist) {
  $vc = Join-Path $InstallRoot 'tools\vc_redist.x64.exe'
  Write-Host 'Installing VC++ Redistributable (quiet)...'
  $vcProc = Start-Process -FilePath $vc -ArgumentList '/install', '/quiet', '/norestart' -Wait -PassThru
  if ($vcProc.ExitCode -notin 0, 1638, 3010) {
    Write-Warning "VC++ Redistributable exited with code $($vcProc.ExitCode)"
  }
}

$PostgresRoot = "C:\Program Files\PostgreSQL\$PostgresMajor"
$Psql = Join-Path $PostgresRoot 'bin\psql.exe'
if (-not $SkipPostgresInstall -and -not (Test-Path -LiteralPath $Psql)) {
  $pgInstaller = Get-ChildItem `
    -LiteralPath (Join-Path $InstallRoot 'postgres') `
    -Filter "postgresql-$PostgresMajor*-windows-x64.exe" |
    Select-Object -First 1
  if (-not $pgInstaller) {
    throw "PostgreSQL $PostgresMajor installer is missing from postgres\"
  }
  Write-Host "Installing PostgreSQL $PostgresMajor (unattended)..."
  $pgArgs = @(
    '--mode', 'unattended',
    '--unattendedmodeui', 'none',
    '--superpassword', $DbPassword,
    '--serverport', "$DbPort",
    '--servicename', "postgresql-x64-$PostgresMajor",
    '--prefix', $PostgresRoot,
    '--datadir', (Join-Path $PostgresRoot 'data'),
    '--enable_acledit', '1'
  )
  $pgProc = Start-Process -FilePath $pgInstaller.FullName -ArgumentList $pgArgs -Wait -PassThru
  if ($pgProc.ExitCode -ne 0) {
    throw "PostgreSQL installer exited with code $($pgProc.ExitCode)"
  }
}

if (-not (Test-Path -LiteralPath $Psql)) {
  throw "psql.exe not found at $Psql. Install PostgreSQL $PostgresMajor and retry."
}

Write-Host "Ensuring database '$DbName' exists..."
$env:PGPASSWORD = $DbPassword
$exists = & $Psql -U $DbUser -h 127.0.0.1 -p $DbPort -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '$DbName'"
if (-not $exists) {
  & $Psql -U $DbUser -h 127.0.0.1 -p $DbPort -d postgres -c "CREATE DATABASE `"$DbName`""
  if ($LASTEXITCODE -ne 0) { throw 'Failed to create database.' }
}

if (-not (Test-Path -LiteralPath $EnvFile)) {
  Copy-Item -LiteralPath $EnvTemplate -Destination $EnvFile
}

$keysJson = Join-Path $env:TEMP 'insightcare-jwt-keys.json'
& $NodeExe (Join-Path $InstallRoot 'tools\generate-jwt-keys.js') $keysJson
if ($LASTEXITCODE -ne 0) { throw 'Failed to generate JWT keys.' }
$keys = Get-Content -LiteralPath $keysJson -Raw | ConvertFrom-Json
Remove-Item -LiteralPath $keysJson -Force

$envContent = Get-Content -LiteralPath $EnvFile -Raw
$envContent = Set-EnvValue $envContent 'NODE_ENV' 'production'
$envContent = Set-EnvValue $envContent 'PORT' "$AppPort"
$envContent = Set-EnvValue $envContent 'DB_HOST' '127.0.0.1'
$envContent = Set-EnvValue $envContent 'DB_PORT' "$DbPort"
$envContent = Set-EnvValue $envContent 'DB_USERNAME' $DbUser
$envContent = Set-EnvValue $envContent 'DB_PASSWORD' $DbPassword
$envContent = Set-EnvValue $envContent 'DB_DATABASE' $DbName
$envContent = Set-EnvValue $envContent 'TYPEORM_MIGRATIONS_RUN' 'true'
$envContent = Set-EnvValue $envContent 'SEED_ADMIN_PASSWORD' $AdminPassword
$envContent = Set-EnvValue $envContent 'JWT_PRIVATE_KEY' ('"' + $keys.JWT_PRIVATE_KEY + '"')
$envContent = Set-EnvValue $envContent 'JWT_PUBLIC_KEY' ('"' + $keys.JWT_PUBLIC_KEY + '"')
Set-Content -LiteralPath $EnvFile -Value $envContent -Encoding UTF8

if (-not $SkipFirewall) {
  $ruleName = "InSight Care Backend $AppPort"
  if (-not (Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Protocol TCP -LocalPort $AppPort -Action Allow | Out-Null
  }
}

$existing = Get-Service -Name 'InSightCare-BE' -ErrorAction SilentlyContinue
if ($existing) {
  Write-Host 'Updating existing Windows service...'
  if ($existing.Status -eq 'Running') {
    & $ServiceExe stop
  }
  & $ServiceExe uninstall
}

Write-Host 'Installing Windows service...'
Push-Location $AppDir
try {
  & $ServiceExe install
  if ($LASTEXITCODE -ne 0) { throw "WinSW install failed with exit code $LASTEXITCODE" }
  & $ServiceExe start
  if ($LASTEXITCODE -ne 0) { throw "WinSW start failed with exit code $LASTEXITCODE" }
}
finally {
  Pop-Location
}

Write-Host "Installed. Waiting for HTTP :$AppPort ..."
$ok = $false
for ($i = 0; $i -lt 30; $i++) {
  try {
    $response = Invoke-WebRequest -Uri "http://127.0.0.1:$AppPort/" -UseBasicParsing -TimeoutSec 3
    if ($response.StatusCode -eq 200) {
      $ok = $true
      break
    }
  } catch {
    Start-Sleep -Seconds 2
  }
}

if (-not $ok) {
  Write-Warning "Service installed but HTTP check did not succeed yet. See $AppDir\logs"
} else {
  Write-Host "InSight Care Backend is running at http://127.0.0.1:$AppPort/"
}
