#Requires -Version 5.1
[CmdletBinding()]
param(
  [string]$BaseUrl = 'http://127.0.0.1:8081'
)

$ErrorActionPreference = 'Stop'

$root = Invoke-RestMethod -Uri "$BaseUrl/" -TimeoutSec 10
if ($root.status -ne 'ok') {
  throw "GET / returned unexpected status: $($root.status)"
}
Write-Host 'OK  GET /'

$health = Invoke-RestMethod -Uri "$BaseUrl/health" -TimeoutSec 10
if ($health.status -ne 'ok' -or $health.info.database.status -ne 'up') {
  throw 'GET /health did not report database up.'
}
Write-Host 'OK  GET /health (database up)'

$docs = Invoke-WebRequest `
  -Uri "$BaseUrl/documentation" `
  -UseBasicParsing `
  -TimeoutSec 10
if ($docs.StatusCode -ne 200) {
  throw "GET /documentation returned HTTP $($docs.StatusCode)"
}
Write-Host 'OK  GET /documentation'
