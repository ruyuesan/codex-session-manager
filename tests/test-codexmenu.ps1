$ErrorActionPreference = 'Stop'

$root = Join-Path ([IO.Path]::GetTempPath()) ('CodexMenu-Test-' + [guid]::NewGuid().ToString('N'))
$testHome = Join-Path $root 'home'
$archived = Join-Path $testHome 'archived_sessions'
$sessions = Join-Path $testHome 'sessions'
$bin = Join-Path $root 'bin'
New-Item -ItemType Directory -Path $archived, $sessions, $bin -Force | Out-Null

$id = '11111111-2222-4333-8444-555555555555'
$title = '测试归档恢复'
$record = [ordered]@{
    id          = $id
    thread_name = $title
    updated_at  = '2026-12-12T10:00:00.0000000Z'
} | ConvertTo-Json -Compress

$utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $testHome 'session_index.jsonl'), $record + "`n", $utf8)

$rollout = Join-Path $archived ("rollout-2026-12-12T10-00-00-$id.jsonl")
$sessionMeta = [ordered]@{
    type    = 'session_meta'
    payload = [ordered]@{ id = $id; thread_name = $title }
} | ConvertTo-Json -Compress
[IO.File]::WriteAllText($rollout, $sessionMeta + "`n", $utf8)

$fakeCodex = Join-Path $bin 'fake-codex.cmd'
$fakeBody = @'
@echo off
echo %*>>"%~dp0codex-calls.log"
exit /b 0
'@
[IO.File]::WriteAllText($fakeCodex, $fakeBody, $utf8)

$env:CODEX_HOME = $testHome
$env:CODEXMENU_CODEX_EXE = $fakeCodex
$script = Join-Path (Split-Path -Parent $PSScriptRoot) 'codexmenu-main.ps1'
$calls = Join-Path $bin 'codex-calls.log'

try {
    $restoreOutput = @('1', 'y') |
        powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $script restore
    if ($LASTEXITCODE -ne 0) {
        throw "restore exited with $LASTEXITCODE"
    }
    $restoreCall = Get-Content -LiteralPath $calls -Encoding utf8 | Select-Object -First 1
    if ($restoreCall.Trim() -ne "unarchive $id") {
        throw "unexpected restore call: $restoreCall"
    }

    $deleteOutput = @('1', 'DELETE') |
        powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $script delete
    if ($LASTEXITCODE -ne 0) {
        throw "delete exited with $LASTEXITCODE"
    }
    $deleteCall = Get-Content -LiteralPath $calls -Encoding utf8 | Select-Object -Last 1
    if ($deleteCall.Trim() -ne "delete --force $id") {
        throw "unexpected delete call: $deleteCall"
    }

    $backupDirectory = Join-Path $testHome 'codexmenu-backups'
    if (Test-Path -LiteralPath $backupDirectory) {
        throw 'permanent delete unexpectedly created a backup'
    }

    Write-Host 'PASS restore argument'
    Write-Host 'PASS delete argument'
    Write-Host 'PASS permanent delete created no backup'
}
finally {
    Remove-Item Env:CODEX_HOME -ErrorAction SilentlyContinue
    Remove-Item Env:CODEXMENU_CODEX_EXE -ErrorAction SilentlyContinue
}
