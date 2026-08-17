#Requires -Version 5.1
<#
.SYNOPSIS
  Smoke-test a running InSight Care Backend instance.
#>
[CmdletBinding()]
param(
  [string]$BaseUrl = 'http://127.0.0.1:8081',
  [string]$Username = 'admin',
  [string]$Password = '0123456789'
)

$ErrorActionPreference = 'Stop'

function Assert-Status {
  param(
    [string]$Name,
    [int]$Actual,
    [int]$Expected
  )
  if ($Actual -ne $Expected) {
    throw "$Name expected HTTP $Expected but got $Actual"
  }
  Write-Host "OK  $Name ($Actual)"
}

$root = Invoke-WebRequest -Uri "$BaseUrl/" -UseBasicParsing -TimeoutSec 10
Assert-Status 'GET /' $root.StatusCode 200
$rootJson = $root.Content | ConvertFrom-Json
if ($rootJson.status -ne 'ok') {
  throw "GET / status is '$($rootJson.status)'"
}

$health = Invoke-WebRequest `
  -Uri "$BaseUrl/health" `
  -UseBasicParsing `
  -TimeoutSec 10
Assert-Status 'GET /health' $health.StatusCode 200
$healthJson = $health.Content | ConvertFrom-Json
if ($healthJson.status -ne 'ok') {
  throw "GET /health status is '$($healthJson.status)'"
}

$docs = Invoke-WebRequest `
  -Uri "$BaseUrl/documentation" `
  -UseBasicParsing `
  -TimeoutSec 15
if ($docs.StatusCode -notin 200, 301, 302) {
  throw "GET /documentation returned HTTP $($docs.StatusCode)"
}
Write-Host "OK  GET /documentation ($($docs.StatusCode))"

$loginBody = @{
  username = $Username
  password = $Password
} | ConvertTo-Json
$login = Invoke-WebRequest `
  -Uri "$BaseUrl/auth/login" `
  -Method POST `
  -Body $loginBody `
  -ContentType 'application/json' `
  -UseBasicParsing `
  -TimeoutSec 15
Assert-Status 'POST /auth/login' $login.StatusCode 200
$loginJson = $login.Content | ConvertFrom-Json
$token = $loginJson.data.token.accessToken
if (-not $token) {
  throw 'Login succeeded but accessToken is missing.'
}

Write-Host "Smoke test passed against $BaseUrl"
