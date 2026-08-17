#Requires -Version 5.1
<#
.SYNOPSIS
  Stop and remove the InSight Care Backend Windows service.
  PostgreSQL, database data, uploads, and application files are retained.
#>
[CmdletBinding()]
param(
  [string]$InstallRoot = ''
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
  throw 'Run uninstall.ps1 from an elevated PowerShell.'
}

if (-not $InstallRoot) {
  $InstallRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
}

$ServiceExe = Join-Path $InstallRoot 'app\InSightCare-BE.exe'
if (-not (Test-Path -LiteralPath $ServiceExe)) {
  throw "Service wrapper not found: $ServiceExe"
}

$service = Get-Service -Name 'InSightCare-BE' -ErrorAction SilentlyContinue
if (-not $service) {
  Write-Host 'Service InSightCare-BE is not installed.'
  exit 0
}

Push-Location (Join-Path $InstallRoot 'app')
try {
  if ($service.Status -eq 'Running') {
    & $ServiceExe stop
  }
  & $ServiceExe uninstall
  if ($LASTEXITCODE -ne 0) {
    throw "WinSW uninstall failed with exit code $LASTEXITCODE"
  }
}
finally {
  Pop-Location
}

Write-Host 'Service removed. Database, uploads, and files were retained.'
