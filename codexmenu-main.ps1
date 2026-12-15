[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Action = 'menu',

    [Parameter(Position = 1)]
    [string]$Session
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

try {
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [Console]::InputEncoding = $utf8
    [Console]::OutputEncoding = $utf8
    $OutputEncoding = $utf8
}
catch {
    # Encoding setup is best-effort; the menu still works with the host defaults.
}

function Resolve-CodexHome {
    $candidates = @(
        $env:CODEX_HOME,
        $(if ($env:USERPROFILE) { Join-Path $env:USERPROFILE '.codex' }),
        $(if ($env:HOME) { Join-Path $env:HOME '.codex' })
    )

    foreach ($candidate in $candidates) {
        if (
            -not [string]::IsNullOrWhiteSpace($candidate) -and
            (Test-Path -LiteralPath (Join-Path $candidate 'session_index.jsonl'))
        ) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }

    throw "找不到 Codex 数据目录。请检查 `$env:CODEX_HOME 或 $env:USERPROFILE\.codex。"
}

function Resolve-CodexExecutable {
    if ($env:CODEXMENU_CODEX_EXE) {
        if (Test-Path -LiteralPath $env:CODEXMENU_CODEX_EXE) {
            return (Resolve-Path -LiteralPath $env:CODEXMENU_CODEX_EXE).Path
        }
        throw "CODEXMENU_CODEX_EXE 指向的文件不存在：$env:CODEXMENU_CODEX_EXE"
    }

    $command = Get-Command codex.exe -CommandType Application -ErrorAction SilentlyContinue
    if (-not $command) {
        $command = Get-Command codex -CommandType Application -ErrorAction SilentlyContinue
    }
    if ($command) {
        return $command.Source
    }

    $installRoot = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\bin'
    if (Test-Path -LiteralPath $installRoot) {
        $match = Get-ChildItem -LiteralPath $installRoot -Filter 'codex.exe' -File -Recurse -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1
        if ($match) {
            return $match.FullName
        }
    }

    throw "找不到 codex.exe。请先安装或启动 Codex Desktop。"
}

$script:CodexHome = Resolve-CodexHome
$script:SessionIndex = Join-Path $script:CodexHome 'session_index.jsonl'
$script:ArchivedDirectory = Join-Path $script:CodexHome 'archived_sessions'
$script:BackupRoot = Join-Path $script:CodexHome 'codexmenu-backups'
$script:LogPath = Join-Path $script:CodexHome 'codexmenu.log'
$script:CodexExecutable = Resolve-CodexExecutable

function Get-ArchivedSessionIds {
    $ids = @{}
    if (-not (Test-Path -LiteralPath $script:ArchivedDirectory)) {
        return $ids
    }

    $uuidPattern = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
    Get-ChildItem -LiteralPath $script:ArchivedDirectory -File -Filter '*.jsonl' -ErrorAction SilentlyContinue |
        ForEach-Object {
            if ($_.Name -match $uuidPattern) {
                $ids[$Matches[0].ToLowerInvariant()] = $true
            }
        }
    return $ids
}

function Get-CodexThreads {
    if (-not (Test-Path -LiteralPath $script:SessionIndex)) {
        throw "找不到会话索引：$script:SessionIndex"
    }

    $archivedIds = Get-ArchivedSessionIds
    $threads = @{}

    foreach ($line in [System.IO.File]::ReadLines($script:SessionIndex, [System.Text.Encoding]::UTF8)) {
        if ([string]::IsNullOrWhiteSpace($line)) {
            continue
        }

        try {
            $record = $line | ConvertFrom-Json
        }
        catch {
            continue
        }

        if (-not $record.id) {
            continue
        }

        $id = ([string]$record.id).ToLowerInvariant()
        $title = [string]$record.thread_name
        if ([string]::IsNullOrWhiteSpace($title)) {
            $title = '(无标题)'
        }
        $title = ($title -replace '\s+', ' ').Trim()

        $updated = [DateTimeOffset]::MinValue
        if ($record.updated_at) {
            try {
                $updated = [DateTimeOffset]::Parse(
                    [string]$record.updated_at,
                    [Globalization.CultureInfo]::InvariantCulture,
                    [Globalization.DateTimeStyles]::RoundtripKind
                )
            }
            catch {
                $updated = [DateTimeOffset]::MinValue
            }
        }

        if (-not $threads.ContainsKey($id) -or $threads[$id].UpdatedAt -lt $updated) {
            $threads[$id] = [pscustomobject]@{
                Id        = $id
                Title     = $title
                UpdatedAt = $updated
                Archived  = [bool]$archivedIds[$id]
            }
        }
    }

    @($threads.Values | Sort-Object UpdatedAt -Descending)
}

function Get-DisplayText {
    param(
        [AllowEmptyString()]
        [string]$Text,
        [int]$Width
    )

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    if ($Text.Length -le $Width) {
        return $Text
    }
    if ($Width -le 1) {
        return $Text.Substring(0, $Width)
    }
    return $Text.Substring(0, $Width - 1) + '…'
}

function Write-ThreadTable {
    param(
        [object[]]$Threads,
        [string]$Heading
    )

    Write-Host ''
    Write-Host "  $Heading" -ForegroundColor Cyan
    Write-Host ('  {0,3}  {1,-11}  {2,-4}  {3}' -f '#', '更新时间', '状态', '标题') -ForegroundColor DarkGray
    Write-Host ('  ' + ('-' * 78)) -ForegroundColor DarkGray

    $index = 1
    foreach ($thread in $Threads) {
        $updatedAt = if ($thread.UpdatedAt -eq [DateTimeOffset]::MinValue) {
            '未知'
        }
        else {
            $thread.UpdatedAt.LocalDateTime.ToString('MM-dd HH:mm')
        }
        $state = if ($thread.Archived) { '归档' } else { '活动' }
        $title = Get-DisplayText -Text $thread.Title -Width 48
        $color = if ($thread.Archived) { 'DarkGray' } else { 'White' }

        Write-Host ('  {0,3}  {1,-11}  {2,-4}  {3}' -f $index, $updatedAt, $state, $title) -ForegroundColor $color
        $index++
    }
}

function Select-CodexThread {
    param(
        [object[]]$Threads,
        [string]$Heading,
        [scriptblock]$Filter
    )

    $search = ''
    $showAll = $false
    $source = @($Threads)
    if ($Filter) {
        $source = @($source | Where-Object $Filter)
    }

    while ($true) {
        $matching = @(
            $source | Where-Object {
                [string]::IsNullOrWhiteSpace($search) -or
                $_.Title -like "*$search*" -or
                $_.Id -like "*$search*"
            }
        )

        $limit = if ($showAll) { $matching.Count } else { 25 }
        $visible = @($matching | Select-Object -First $limit)

        if ($matching.Count -eq 0) {
            Write-ThreadTable -Threads @() -Heading $Heading
            Write-Host '  没有匹配的会话。' -ForegroundColor Yellow
        }
        else {
            $suffix = if ($matching.Count -gt $limit) {
                "（显示前 $limit 条，共 $($matching.Count) 条）"
            }
            else {
                "（共 $($matching.Count) 条）"
            }
            Write-ThreadTable -Threads $visible -Heading ($Heading + $suffix)
        }

        if ($search) {
            Write-Host "  当前搜索：$search" -ForegroundColor DarkYellow
        }
        Write-Host '  输入编号选择；输入 /关键词 搜索；A 显示全部；0 返回。' -ForegroundColor DarkGray
        $choice = Read-Host '  选择'

        if ($null -eq $choice) {
            return $null
        }
        if ($choice -eq '0') {
            return $null
        }
        if ($choice -eq 'A' -or $choice -eq 'a') {
            $showAll = $true
            continue
        }
        if ($choice.StartsWith('/')) {
            $search = $choice.Substring(1).Trim()
            $showAll = $false
            continue
        }

        $number = 0
        if ([int]::TryParse($choice, [ref]$number) -and $number -ge 1 -and $number -le $visible.Count) {
            return $visible[$number - 1]
        }

        Write-Host '  无效选择。' -ForegroundColor Yellow
    }
}

function Invoke-CodexCli {
    param(
        [ValidateSet('archive', 'unarchive', 'delete')]
        [string]$Verb,
        [string]$ThreadId,
        [switch]$Force
    )

    $originalHome = $env:CODEX_HOME
    try {
        $env:CODEX_HOME = $script:CodexHome
        $arguments = @($Verb)
        if ($Force) {
            $arguments += '--force'
        }
        $arguments += $ThreadId

        $output = @(& $script:CodexExecutable @arguments 2>&1 | ForEach-Object { $_.ToString() })
        $exitCode = $LASTEXITCODE
    }
    finally {
        if ($null -eq $originalHome) {
            Remove-Item Env:CODEX_HOME -ErrorAction SilentlyContinue
        }
        else {
            $env:CODEX_HOME = $originalHome
        }
    }

    return [pscustomobject]@{
        ExitCode = $exitCode
        Output   = $output
    }
}

function Write-OperationLog {
    param(
        [string]$Verb,
        [object]$Thread,
        [bool]$Succeeded
    )

    $entry = [ordered]@{
        timestamp = (Get-Date).ToString('o')
        action    = $Verb
        id        = $Thread.Id
        title     = $Thread.Title
        succeeded = $Succeeded
    }
    $line = ($entry | ConvertTo-Json -Compress) + [Environment]::NewLine
    [System.IO.File]::AppendAllText($script:LogPath, $line, (New-Object System.Text.UTF8Encoding($false)))
}

function Invoke-ThreadOperation {
    param(
        [ValidateSet('archive', 'restore', 'delete')]
        [string]$Operation,
        [object]$Thread
    )

    if ($null -eq $Thread) {
        return
    }

    Write-Host ''
    Write-Host '  目标会话' -ForegroundColor Cyan
    Write-Host "  标题：$($Thread.Title)"
    Write-Host "  ID：  $($Thread.Id)"
    Write-Host "  状态：$(if ($Thread.Archived) { '已归档' } else { '活动' })"

    $verb = switch ($Operation) {
        'archive' { 'archive' }
        'restore' { 'unarchive' }
        'delete'  { 'delete' }
    }

    switch ($Operation) {
        'archive' {
            if ($Thread.Archived) {
                Write-Host '  该会话已经归档。' -ForegroundColor Yellow
                return
            }
            $answer = Read-Host '  确认归档？[y/N]'
            if ($null -eq $answer) {
                Write-Host '  已取消。' -ForegroundColor DarkGray
                return
            }
            if ($answer -notmatch '^(?i)y(es)?$') {
                Write-Host '  已取消。' -ForegroundColor DarkGray
                return
            }
        }
        'restore' {
            if (-not $Thread.Archived) {
                Write-Host '  该会话当前不在归档中。' -ForegroundColor Yellow
                return
            }
            $answer = Read-Host '  确认恢复到会话列表？[Y/n]'
            if ($null -eq $answer) {
                Write-Host '  已取消。' -ForegroundColor DarkGray
                return
            }
            if ($answer -match '^(?i)n(o)?$') {
                Write-Host '  已取消。' -ForegroundColor DarkGray
                return
            }
        }
        'delete' {
            Write-Host '  这是永久删除。不会创建本地备份，删除后无法通过本菜单恢复。' -ForegroundColor Red
            $answer = Read-Host '  输入 DELETE 继续'
            if ($null -eq $answer) {
                Write-Host '  已取消。' -ForegroundColor DarkGray
                return
            }
            if ($answer -cne 'DELETE') {
                Write-Host '  已取消。' -ForegroundColor DarkGray
                return
            }
        }
    }

    Write-Host "  正在执行 codex $verb ..." -ForegroundColor DarkGray
    try {
        $result = Invoke-CodexCli -Verb $verb -ThreadId $Thread.Id -Force:($Operation -eq 'delete')
        $succeeded = ($result.ExitCode -eq 0)

        if ($result.Output.Count -gt 0) {
            $result.Output | ForEach-Object { Write-Host "  $_" -ForegroundColor DarkGray }
        }

        if ($succeeded) {
            $successText = switch ($Operation) {
                'archive' { '归档完成。' }
                'restore' { '恢复完成，重新打开 Codex 或刷新列表后可见。' }
                'delete'  { '永久删除完成；未创建本地备份。' }
            }
            Write-Host "  $successText" -ForegroundColor Green
        }
        else {
            Write-Host "  操作失败，退出码：$($result.ExitCode)" -ForegroundColor Red
        }
    }
    catch {
        $succeeded = $false
        Write-Host "  操作失败：$($_.Exception.Message)" -ForegroundColor Red
    }

    try {
        Write-OperationLog -Verb $Operation -Thread $Thread -Succeeded $succeeded
    }
    catch {
        Write-Host "  警告：操作日志写入失败：$($_.Exception.Message)" -ForegroundColor Yellow
    }
}

function Pause-CodexMenu {
    if ($Host.Name -eq 'ConsoleHost') {
        Write-Host ''
        $null = Read-Host '  按 Enter 返回菜单'
    }
}

function Open-BackupDirectory {
    if (-not (Test-Path -LiteralPath $script:BackupRoot)) {
        Write-Host '  没有旧版本留下的备份目录。当前删除操作也不会创建备份。' -ForegroundColor Yellow
        return
    }
    Start-Process -FilePath explorer.exe -ArgumentList @($script:BackupRoot)
    Write-Host "  已打开：$script:BackupRoot" -ForegroundColor Green
}

function Show-Help {
    Write-Host ''
    Write-Host '  codexmenu - Codex 会话管理菜单' -ForegroundColor Cyan
    Write-Host '  用法：'
    Write-Host '    codexmenu                 打开交互菜单'
    Write-Host '    codexmenu list            列出已保存的会话'
    Write-Host '    codexmenu archived        只列出已归档会话'
    Write-Host '    codexmenu archive         选择并归档会话'
    Write-Host '    codexmenu restore         选择并恢复已归档会话'
    Write-Host '    codexmenu delete          选择并永久删除会话（不备份）'
    Write-Host '    codexmenu backups         打开旧版本留下的备份目录'
    Write-Host '    codexmenu help            显示帮助'
}

function Start-CodexMenu {
    while ($true) {
        $threads = Get-CodexThreads
        $activeCount = @($threads | Where-Object { -not $_.Archived }).Count
        $archivedCount = @($threads | Where-Object { $_.Archived }).Count

        Write-Host ''
        Write-Host '  ╭──────────────────────────────────────────────╮' -ForegroundColor Cyan
        Write-Host '  │                Codex Menu                    │' -ForegroundColor Cyan
        Write-Host '  ╰──────────────────────────────────────────────╯' -ForegroundColor Cyan
        Write-Host "  活动 $activeCount 个  |  归档 $archivedCount 个" -ForegroundColor DarkGray
        Write-Host ''
        Write-Host '  1  浏览活动会话'
        Write-Host '  2  浏览并恢复归档会话'
        Write-Host '  3  归档会话'
        Write-Host '  4  恢复归档会话'
        Write-Host '  5  永久删除会话'
        Write-Host '  6  打开旧版本备份目录'
        Write-Host '  H  帮助'
        Write-Host '  0  退出'
        Write-Host ''
        $choice = Read-Host '  请选择'

        if ($null -eq $choice) {
            return
        }
        switch ($choice) {
            '1' {
                $selected = Select-CodexThread -Threads $threads -Heading '活动会话' -Filter { -not $_.Archived }
                if ($selected) {
                    Write-Host ''
                    Write-Host "  $($selected.Title)" -ForegroundColor Cyan
                    Write-Host "  $($selected.Id)" -ForegroundColor DarkGray
                    Pause-CodexMenu
                }
            }
            '2' {
                $selected = Select-CodexThread -Threads $threads -Heading '归档会话' -Filter { $_.Archived }
                if ($selected) {
                    Invoke-ThreadOperation -Operation restore -Thread $selected
                    Pause-CodexMenu
                }
            }
            '3' {
                $selected = Select-CodexThread -Threads $threads -Heading '选择要归档的活动会话' -Filter { -not $_.Archived }
                Invoke-ThreadOperation -Operation archive -Thread $selected
                if ($selected) {
                    Pause-CodexMenu
                }
            }
            '4' {
                $selected = Select-CodexThread -Threads $threads -Heading '选择要恢复的归档会话' -Filter { $_.Archived }
                Invoke-ThreadOperation -Operation restore -Thread $selected
                if ($selected) {
                    Pause-CodexMenu
                }
            }
            '5' {
                $selected = Select-CodexThread -Threads $threads -Heading '选择要永久删除的会话'
                Invoke-ThreadOperation -Operation delete -Thread $selected
                if ($selected) {
                    Pause-CodexMenu
                }
            }
            '6' {
                Open-BackupDirectory
                Pause-CodexMenu
            }
            { $_ -in @('H', 'h', '?') } {
                Show-Help
                Pause-CodexMenu
            }
            '0' {
                return
            }
            default {
                Write-Host '  无效选择。' -ForegroundColor Yellow
            }
        }
    }
}

if ($Action -in @('help', '-h', '--help', '/?')) {
    Show-Help
    exit 0
}

switch ($Action.ToLowerInvariant()) {
    'menu' {
        Start-CodexMenu
    }
    'list' {
        $threads = @(Get-CodexThreads)
        Write-ThreadTable -Threads $threads -Heading '全部会话'
    }
    'archived' {
        $threads = @(Get-CodexThreads | Where-Object { $_.Archived })
        Write-ThreadTable -Threads $threads -Heading '归档会话'
    }
    'archive' {
        $threads = @(Get-CodexThreads | Where-Object { -not $_.Archived })
        $selected = if ($Session) {
            $threads | Where-Object { $_.Id -eq $Session.ToLowerInvariant() } | Select-Object -First 1
        }
        else {
            Select-CodexThread -Threads $threads -Heading '选择要归档的活动会话'
        }
        if ($Session -and -not $selected) {
            throw "找不到活动会话：$Session"
        }
        Invoke-ThreadOperation -Operation archive -Thread $selected
    }
    'restore' {
        $threads = @(Get-CodexThreads | Where-Object { $_.Archived })
        $selected = if ($Session) {
            $threads | Where-Object { $_.Id -eq $Session.ToLowerInvariant() } | Select-Object -First 1
        }
        else {
            Select-CodexThread -Threads $threads -Heading '选择要恢复的归档会话'
        }
        if ($Session -and -not $selected) {
            throw "找不到归档会话：$Session"
        }
        Invoke-ThreadOperation -Operation restore -Thread $selected
    }
    'delete' {
        $threads = @(Get-CodexThreads)
        $selected = if ($Session) {
            $threads | Where-Object { $_.Id -eq $Session.ToLowerInvariant() } | Select-Object -First 1
        }
        else {
            Select-CodexThread -Threads $threads -Heading '选择要永久删除的会话'
        }
        if ($Session -and -not $selected) {
            throw "找不到会话：$Session"
        }
        Invoke-ThreadOperation -Operation delete -Thread $selected
    }
    'backups' {
        Open-BackupDirectory
    }
    default {
        Write-Host "未知命令：$Action" -ForegroundColor Red
        Show-Help
        exit 2
    }
}
