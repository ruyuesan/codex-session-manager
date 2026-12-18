[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$projectRoot = $PSScriptRoot
$mainScript = Join-Path $projectRoot 'codexmenu-main.ps1'
$projectLauncher = Join-Path $projectRoot 'codexmenu.cmd'

if (-not (Test-Path -LiteralPath $mainScript)) {
    throw "Main script not found: $mainScript"
}
if (-not (Test-Path -LiteralPath $projectLauncher)) {
    throw "Project launcher not found: $projectLauncher"
}

$windowsApps = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'
New-Item -ItemType Directory -Path $windowsApps -Force | Out-Null

$bridgePath = Join-Path $windowsApps 'codexmenu.cmd'
$bridgeContent = @"
@echo off
call "$projectLauncher" %*
exit /b %ERRORLEVEL%
"@

[IO.File]::WriteAllText(
    $bridgePath,
    ($bridgeContent -replace "`r?`n", "`r`n") + "`r`n",
    (New-Object System.Text.ASCIIEncoding)
)

$legacyMain = Join-Path $windowsApps 'codexmenu-main.ps1'
if (Test-Path -LiteralPath $legacyMain) {
    Remove-Item -LiteralPath $legacyMain -Force
}

Write-Host "Installed command bridge: $bridgePath"
Write-Host "Program directory: $projectRoot"
