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
$service = Get-Service -Name 'InSightCare-BE' -ErrorAction SilentlyContinue

if (-not $service) {
  Write-Host 'Service InSightCare-BE is not installed.'
  exit 0
}

Push-Location $appDir
try {
  if ($service.Status -eq 'Running') {
    & $serviceExe stop
    if ($LASTEXITCODE -ne 0) {
      throw "WinSW stop failed with exit code $LASTEXITCODE"
    }
  }

  & $serviceExe uninstall
  if ($LASTEXITCODE -ne 0) {
    throw "WinSW uninstall failed with exit code $LASTEXITCODE"
  }
}
finally {
  Pop-Location
}

Write-Host 'Service InSightCare-BE removed.'
