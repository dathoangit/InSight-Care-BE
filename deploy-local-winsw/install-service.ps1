#Requires -Version 5.1
[CmdletBinding()]
param(
  [switch]$Elevated
)

$ErrorActionPreference = 'Stop'

function Test-Administrator {
  $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal($identity)
  return $principal.IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
  )
}

if (-not (Test-Administrator)) {
  if ($Elevated) {
    throw 'Administrator elevation was not granted.'
  }

  $arguments = @(
    '-NoProfile'
    '-ExecutionPolicy'
    'Bypass'
    '-File'
    "`"$PSCommandPath`""
    '-Elevated'
  )
  $process = Start-Process `
    -FilePath 'powershell.exe' `
    -ArgumentList $arguments `
    -Verb RunAs `
    -Wait `
    -PassThru
  exit $process.ExitCode
}

$appDir = Join-Path $PSScriptRoot 'app'
$serviceExe = Join-Path $appDir 'InSightCare-BE.exe'

if (-not (Test-Path -LiteralPath $serviceExe)) {
  throw "WinSW wrapper not found: $serviceExe"
}

$portOwner = Get-NetTCPConnection `
  -LocalPort 8081 `
  -State Listen `
  -ErrorAction SilentlyContinue
if ($portOwner) {
  throw "Port 8081 is already in use by PID $($portOwner.OwningProcess)."
}

$existing = Get-Service -Name 'InSightCare-BE' -ErrorAction SilentlyContinue
if ($existing) {
  throw 'Service InSightCare-BE is already installed. Run uninstall-service.ps1 first.'
}

Push-Location $appDir
try {
  & $serviceExe install
  if ($LASTEXITCODE -ne 0) {
    throw "WinSW install failed with exit code $LASTEXITCODE"
  }

  & $serviceExe start
  if ($LASTEXITCODE -ne 0) {
    throw "WinSW start failed with exit code $LASTEXITCODE"
  }
}
finally {
  Pop-Location
}

Start-Sleep -Seconds 5
$service = Get-Service -Name 'InSightCare-BE'
Write-Host "Service status: $($service.Status)"
if ($service.Status -ne 'Running') {
  throw "Service did not stay running. Check $appDir\logs"
}
