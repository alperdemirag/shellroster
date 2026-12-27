#requires -Version 5.1
<#
  ShellRoster for Codex CLI 5.5 • Windows PowerShell 5.1 and PowerShell 7
  Run .\ShellRoster.ps1 to install in your current PowerShell profile.
  Run .\ShellRoster.ps1 -Mode Check to test, -Mode Menu for a single session,
  or -Mode Remove to remove the profile entry after turning off sharing.
  codex profiles disable and enable toggle the automatic picker.
  codex profiles uninstall restores shared folders and removes this host's
  loader after confirmation. Accounts, backups, and local history remain.

  This menu uses Windows Codex CLI. It leaves macOS and WSL profiles alone.
  Codex supplies the email and quota for each profile. ShellRoster does not
  copy credentials, API keys, or MCP settings. Existing installations keep
  their profile folders and loader so previous sign-ins remain available.

  Backups, diagnostics and optional sharing require Windows Python 3.11+.
  Run codex profiles help for available commands. Only share data with
  authorized accounts. Resuming a conversation may send its content to the
  selected account. Changes to shared files affect all linked profiles.
#>
param(
    [ValidateSet('Install','Load','Menu','Check','Remove','Task')]
    [string] $Mode = 'Install',
    [string[]] $LaunchArgs = @()
)

# Run with & to keep helper functions scoped to this script.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$script:rootDir = Join-Path $HOME '.codex-hesaplar\powershell'
$script:menuFile = Join-Path $script:rootDir 'Codex-Hesap.ps1'
$script:stateFile = Join-Path $script:rootDir 'ortak-v5.json'
$script:disabledFile = Join-Path $script:rootDir 'disabled'
$script:disabledText = 'ShellRoster picker disabled v1'
$script:orderFile = Join-Path $script:rootDir 'sira.txt'
$script:profileFile = $PROFILE.CurrentUserCurrentHost
$script:loader = 'if (Test-Path -LiteralPath "$HOME\.codex-hesaplar\powershell\Codex-Hesap.ps1") { & "$HOME\.codex-hesaplar\powershell\Codex-Hesap.ps1" -Mode Load } # Codex-Hesap-PS-v1'

function Resolve-CodexApplication {
    # Ignore npm PowerShell shims and shell functions with the same name.
    $app = Get-Command -Name codex -CommandType Application -All -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -match '\.(exe|cmd)$' } | Select-Object -First 1
    if (-not $app) {
        throw 'Could not find codex.exe or codex.cmd. Check your Codex CLI installation in Windows PowerShell. WSL has its own installation.'
    }
    return $app.Path
}

function Enable-CodexSelector {
    $aliasItem = Get-Alias -Name codex -ErrorAction SilentlyContinue
    $fn = Get-Item -LiteralPath 'Function:\codex' -ErrorAction SilentlyContinue
    if ($aliasItem -or ($fn -and ($fn.Definition -notmatch 'Codex-Hesap-PS-v1'))) {
        throw 'An existing alias or function named codex was left unchanged. Use -Mode Menu to open ShellRoster once.'
    }
    function global:codex {
        # Codex-Hesap-PS-v1
        $launcher = Join-Path $HOME '.codex-hesaplar\powershell\Codex-Hesap.ps1'
        $cmd = ''
        $launch = @($args)
        if ($launch.Count) { $cmd = [string]$launch[0] }
        if ($cmd -eq 'profiles' -and -not $MyInvocation.ExpectingInput) {
            $routes = @{
                'status' = 'durum'
                'backup' = 'yedek'
                'share' = 'birlestir'
                'unshare' = 'ayir'
                'history' = 'ortak'
                'plain' = 'sade'
                'diagnose' = 'tani'
                'compare' = 'fark'
                'sync-settings' = 'esitle'
                'help' = 'yardim'
                'disable' = 'disable'
                'enable' = 'enable'
                'uninstall' = 'uninstall'
            }
            $verb = 'help'
            if ($launch.Count -gt 1) { $verb = [string]$launch[1] }
            if ($launch.Count -gt 2 -or -not $routes.ContainsKey($verb)) {
                throw 'Unknown ShellRoster command or extra arguments. Run codex profiles help.'
            }
            $cmd = $routes[$verb]
            if ($cmd -in 'disable','enable','uninstall') {
                & $launcher -Mode Task -LaunchArgs @($cmd)
                return
            }
            $launch = @($cmd)
        }
        # Keep the original Turkish commands for existing installations.
        if (-not $MyInvocation.ExpectingInput -and $launch.Count -eq 1 -and
            $cmd -in 'durum','tani','tanı','fark','esitle','eşitle','yedek','birlestir','birleştir','ayir','ayır','yardim','yardım') {
            & $launcher -Mode Task -LaunchArgs $launch
            return
        }
        $isMenu = ($launch.Count -eq 0 -or $cmd -eq 'resume' -or ($launch.Count -eq 1 -and $cmd -in 'ortak','sade'))
        # Read the marker on every invocation, including in tabs open during the toggle.
        if ($isMenu -and $cmd -notin 'ortak','sade' -and
            [IO.File]::Exists((Join-Path $HOME '.codex-hesaplar\powershell\disabled'))) {
            $isMenu = $false
        }
        if ($isMenu -and -not $MyInvocation.ExpectingInput -and -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected) {
            & $launcher -Mode Menu -LaunchArgs $launch
            return
        }
        if ($cmd -in 'ortak','sade') { throw 'Open an interactive PowerShell tab to choose an account.' }
        $app = Get-Command -Name codex -CommandType Application -All -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -match '\.(exe|cmd)$' } | Select-Object -First 1
        if (-not $app) { throw 'Codex CLI was not found.' }
        $binPath = $app.Path
        if ($MyInvocation.ExpectingInput) { $input | & $binPath @args }
        else { & $binPath @args }
    }
}


function Save-CodexFile([string] $FilePath, [byte[]] $Bytes, [switch] $Backup) {
    $parentDir = [IO.Path]::GetDirectoryName($FilePath)
    [void][IO.Directory]::CreateDirectory($parentDir)
    $tempFile = Join-Path $parentDir ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllBytes($tempFile, $Bytes)
        if ([IO.File]::Exists($FilePath)) {
            if (([IO.File]::GetAttributes($FilePath) -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                throw "Skipped linked file $FilePath"
            }
            if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($FilePath)) -ceq [Convert]::ToBase64String($Bytes)) { return }
            if ($Backup) {
                $backupFile = "$FilePath.bak.$([DateTime]::Now.ToString('yyyyMMdd-HHmmss-fff'))"
                [IO.File]::Replace($tempFile, $FilePath, $backupFile)
                Write-Host "Backup  $backupFile"
            } else {
                [IO.File]::Replace($tempFile, $FilePath, [System.Management.Automation.Language.NullString]::Value)
            }
        } else {
            [IO.File]::Move($tempFile, $FilePath)
        }
    } finally {
        if ([IO.File]::Exists($tempFile)) { [IO.File]::Delete($tempFile) }
    }
}

function Set-CodexProfileEntry([bool] $Add, [switch] $Probe) {
    $fileName = $script:profileFile
    if (-not $fileName) { throw 'PowerShell could not locate your profile file.' }
    $encoding = [Text.Encoding]::ASCII
    $content = ''
    if ([IO.File]::Exists($fileName)) {
        $bytes = [IO.File]::ReadAllBytes($fileName)
        $sig = [BitConverter]::ToString($bytes, 0, [Math]::Min(4, $bytes.Length))
        # A byte-preserving encoding keeps UTF-8 and legacy text unchanged.
        # Preserve the original BOM. Only the new ASCII loader line is added.
        $encoding = [Text.Encoding]::GetEncoding(28591)
        if ($sig -like 'FF-FE-00-00*') { $encoding = [Text.Encoding]::UTF32 }
        elseif ($sig -like '00-00-FE-FF*') { $encoding = [Text.Encoding]::GetEncoding(12001) }
        elseif ($sig -like 'FF-FE*') { $encoding = [Text.Encoding]::Unicode }
        elseif ($sig -like 'FE-FF*') { $encoding = [Text.Encoding]::BigEndianUnicode }
        $content = $encoding.GetString($bytes)
    }
    $pattern = '(?m)^' + [Regex]::Escape($script:loader) + '(?:\r?\n|\z)'
    # Stop before touching any links if a partial or edited loader would survive.
    # Multiple exact copies are safe to remove in a single backed-up write.
    $remaining = [Regex]::Replace($content, $pattern, '')
    if ($remaining -match 'Codex-Hesap-PS-v1' -or
        $remaining -match '(?im)^(?![ \t]*#)[^\r\n]*\.codex-hesaplar[\\/]powershell[\\/]Codex-Hesap\.ps1') {
        throw 'The ShellRoster loader was customized. Check your PowerShell profile before continuing. No loader line was changed.'
    }
    if ($Add -eq [Regex]::IsMatch($content, $pattern)) {
        if ($Probe) { return $false }
        return
    }
    if ([IO.File]::Exists($fileName) -and
        ([IO.File]::GetAttributes($fileName) -band ([IO.FileAttributes]::ReadOnly -bor [IO.FileAttributes]::ReparsePoint))) {
        throw 'Cannot safely edit a linked or read-only PowerShell profile. The file was left untouched.'
    }
    if ($content -match '# SIG # Begin signature block') {
        throw 'Your signed PowerShell profile was left unchanged. Use -Mode Menu for a single session.'
    }
    if ($Probe) { return $true }
    if ($Add) {
        if ($content -and -not $content.EndsWith([Environment]::NewLine) -and -not $content.EndsWith([string][char]10)) {
            $content += [Environment]::NewLine
        }
        $content += $script:loader + [Environment]::NewLine
    } else {
        $content = $remaining
    }
    Save-CodexFile -FilePath $fileName -Bytes ($encoding.GetBytes($content)) -Backup
}

if ($Mode -eq 'Load') {
    try { Enable-CodexSelector } catch { Write-Warning $_.Exception.Message }
    return
}

function Set-ShellRosterPicker([bool] $Disable) {
    # Sharing and sign-in state are intentionally independent of the picker.
    $gate = Get-CodexGate $false
    try {
        $lock = Get-CodexChangeLock
        try {
            $path = $script:disabledFile
            if ([IO.File]::Exists($path)) {
                if (([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) -or
                    [IO.File]::ReadAllText($path) -cne $script:disabledText) {
                    throw 'Unexpected picker state file. It was left untouched.'
                }
                if (-not $Disable) { [IO.File]::Delete($path) }
            } elseif ([IO.Directory]::Exists($path)) {
                throw 'A directory is blocking the picker state file.'
            } elseif ($Disable) {
                Save-CodexFile -FilePath $path -Bytes ([Text.Encoding]::ASCII.GetBytes($script:disabledText))
            }
        } finally { $lock.Dispose() }
    } finally { $gate.Dispose() }

    if ($Disable) {
        Write-Host 'Automatic picker   disabled'
        Write-Host 'codex and codex resume now open the installed CLI directly. Sharing links remain in place.'
        Write-Host 'Run codex profiles enable to restore the picker.'
    } else {
        Write-Host 'Automatic picker   enabled'
        Write-Host 'Run codex to choose a profile.'
    }
}

function Remove-ShellRoster([switch] $Interactive) {
    if ($Interactive -and ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected)) {
        throw 'Run codex profiles uninstall in an interactive PowerShell tab.'
    }
    $gate = Get-CodexGate $true
    try {
        $fn = Get-Item -LiteralPath 'Function:\codex' -ErrorAction SilentlyContinue
        $owned = $fn -and $fn.Definition -cmatch '(?m)^[ \t]*# Codex-Hesap-PS-v1[ \t]*\r?$' -and
            $fn.Definition.Contains('.codex-hesaplar\powershell\Codex-Hesap.ps1')
        $registered = Set-CodexProfileEntry $false -Probe
        if (-not $registered -and -not $owned) {
            Write-Host 'No ShellRoster loader found for this PowerShell host.'
            return
        }
        $shared = [IO.File]::Exists($script:stateFile)
        if ([IO.Directory]::Exists($script:stateFile)) {
            throw 'Unexpected sharing state directory. The loader was left untouched.'
        }
        if ($shared -and -not $registered) {
            throw 'The ShellRoster loader is missing from this profile. Sharing was left unchanged.'
        }
        if ($shared -and -not $Interactive) {
            throw 'Sharing is active. Run codex profiles uninstall or codex profiles unshare first.'
        }
        if ($Interactive) {
            Write-Host 'Finish all Codex sessions with /exit before continuing.'
            Write-Host ('Remove ShellRoster from this PowerShell profile   ' + $script:profileFile)
            Write-Host 'Accounts, history, backups, and the helper for other PowerShell hosts will stay on disk.'
            if ($shared) {
                # The helper asks for the only confirmation after checking the restore plan.
                # An interrupted link operation can be recovered without a working Codex CLI.
                $script:cli = '-'
                Invoke-CodexSupport -Task 'uninstall'
                if ($LASTEXITCODE -ne 0 -or [IO.File]::Exists($script:stateFile)) { return }
            } else {
                $answer = Read-Host 'Uninstall ShellRoster?  [Y] Confirm   [Enter] Cancel'
                if (([string]$answer).Trim() -ine 'Y') {
                    Write-Host 'No changes made.'
                    return
                }
            }
        }
        if ($registered) {
            Set-CodexProfileEntry $false
            if (Set-CodexProfileEntry $false -Probe) { throw 'The PowerShell loader could not be removed.' }
        }
        if ($owned) {
            Remove-Item -LiteralPath 'Function:\codex' -ErrorAction Stop
        }
        Write-Host 'ShellRoster removed from this PowerShell host. Reopen other tabs to unload their existing functions.'
    } finally { $gate.Dispose() }
}

function Get-CodexDefaultPath {
    if ([string]::IsNullOrWhiteSpace($env:CODEX_HOME)) { return (Join-Path $HOME '.codex') }
    return $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($env:CODEX_HOME)
}

function Get-CodexFolders {
    $defaultPath = Get-CodexDefaultPath
    $folders = [ordered]@{ main = $defaultPath }
    $second = Join-Path $HOME '.codex-2'
    if ([IO.Directory]::Exists($second) -and $defaultPath -ne $second) { $folders['second'] = $second }
    $profilesDir = Join-Path $script:rootDir 'profiles'
    if ([IO.Directory]::Exists($profilesDir)) {
        foreach ($item in (Get-ChildItem -LiteralPath $profilesDir -Directory -Force | Sort-Object Name)) {
            if ($item.Name -notmatch '^p-[0-9]{17}-[a-f0-9]{12}$' -or $item.FullName -eq $defaultPath) { continue }
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ([IO.File]::Exists((Join-Path $item.FullName 'ready'))) { $folders[$item.Name] = $item.FullName }
        }
    }
    # Only known profile IDs are accepted. Nothing from the order file is executed.
    $keys = @()
    if ([IO.File]::Exists($script:orderFile)) {
        foreach ($itemKey in [IO.File]::ReadAllLines($script:orderFile)) {
            if ($folders.Contains($itemKey) -and $itemKey -notin $keys) { $keys += $itemKey }
        }
    }
    foreach ($itemKey in $folders.Keys) {
        if ($itemKey -notin $keys) { $keys += $itemKey }
    }
    foreach ($itemKey in $keys) {
        [pscustomobject]@{ Id = $itemKey; Folder = $folders[$itemKey] }
    }
}



function Invoke-CodexInteractive([string] $Folder, [switch] $Login, [string[]] $LaunchArgs = @()) {
    if (-not [IO.Directory]::Exists($Folder)) { throw 'The profile folder is missing. Reopen the menu.' }
    $old = $env:CODEX_HOME
    try {
        $env:CODEX_HOME = $Folder
        if ($Login) { & $script:cli login }
        else {
            $noDaemon = @()
            $usage = & $script:cli --help 2>$null | Out-String
            if ($usage -match '--no-daemon') { $noDaemon = @('--no-daemon') }
            & $script:cli @noDaemon @LaunchArgs
        }
    } finally {
        $env:CODEX_HOME = $old
    }
}

function Add-CodexAccount([bool] $UseDefault) {
    if ($UseDefault) {
        $itemKey = 'main'
        $folder = Get-CodexDefaultPath
    } else {
        $itemKey = 'p-' + [DateTime]::UtcNow.ToString('yyyyMMddHHmmssfff') + '-' + [Guid]::NewGuid().ToString('N').Substring(0,12)
        $folder = Join-Path $script:rootDir "profiles\$itemKey"
    }
    [void][IO.Directory]::CreateDirectory($folder)
    Write-Host 'Check the ChatGPT email address in your browser before signing in.' -ForegroundColor Cyan
    Invoke-CodexInteractive -Folder $folder -Login
    if ($LASTEXITCODE -ne 0) {
        Write-Warning 'Sign-in was canceled or failed. Existing accounts are unchanged.'
        return
    }
    if (-not $UseDefault) { [IO.File]::WriteAllText((Join-Path $folder 'ready'), '') }
    $script:preferred = $itemKey
    if (-not $UseDefault -and [IO.File]::Exists($script:stateFile)) {
        try {
            $lock = Get-CodexGate $false
            try {
                $changeGate = Get-CodexChangeLock
                try { Invoke-CodexSupport -Task 'add' -Folder $folder } finally { $changeGate.Dispose() }
            } finally { $lock.Dispose() }
        } catch {
            Write-Warning 'Sign-in was saved. Close running sessions and run codex profiles share to link this profile.'
        }
    }
}

function Get-CodexLabel([string] $Value) {
    $s = ($Value -replace '[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]','').Trim()
    if ($s.Length -gt 180) { $s = $s.Substring(0,180) }
    return $s
}

function Get-CodexLimits($Data) {
    $buckets = [ordered]@{}
    $single = $Data.rateLimits
    if ($null -ne $single) {
        $keyName = [string]$single.limitId
        if (-not $keyName) { $keyName = 'codex' }
        $buckets[$keyName] = $single
    }
    if ($null -ne $Data.rateLimitsByLimitId) {
        foreach ($prop in $Data.rateLimitsByLimitId.PSObject.Properties) {
            if ($null -ne $prop.Value) { $buckets[$prop.Name] = $prop.Value }
        }
    }
    foreach ($bucketKey in @($buckets.Keys | Sort-Object { $_ -ne 'codex' })) {
        $bucket = $buckets[$bucketKey]
        $prefix = ''
        if ($bucketKey -ne 'codex') {
            $prefix = Get-CodexLabel $bucket.limitName
            if (-not $prefix) { $prefix = Get-CodexLabel $bucketKey }
            $prefix += ' · '
        }
        $windows = @($bucket.primary, $bucket.secondary) | Where-Object { $null -ne $_ } |
            Sort-Object { $_.windowDurationMins -ne 10080 }
        foreach ($window in $windows) {
            $mins = [long]$window.windowDurationMins
            $period = 'Quota'
            if ($mins -eq 10080) { $period = 'Weekly' }
            elseif ($mins -eq 1440) { $period = 'Daily' }
            elseif ($mins -gt 0 -and $mins % 1440 -eq 0) { $period = "$($mins / 1440) days" }
            elseif ($mins -gt 0 -and $mins % 60 -eq 0) { $period = "$($mins / 60) hr" }
            elseif ($mins -gt 0) { $period = "$mins min" }

            $left = '—'
            if ($null -ne $window.usedPercent -and [double]$window.usedPercent -ge 0) {
                $n = [Math]::Max(0.0, 100.0 - [double]$window.usedPercent)
                if ($n -gt 0 -and $n -lt 0.1) { $left = '<0.1%' }
                else { $left = $n.ToString('0.#', [Globalization.CultureInfo]::InvariantCulture) + '%' }
            }
            $when = '—'
            if ($window.resetsAt -gt 0) {
                try {
                    $utc = ([DateTime]::SpecifyKind([DateTime]'1970-01-01', [DateTimeKind]::Utc)).AddSeconds([double]$window.resetsAt)
                    $localDate = [TimeZoneInfo]::ConvertTimeFromUtc($utc, $script:localZone)
                    $when = $localDate.ToString('dd MMM HH:mm', [Globalization.CultureInfo]::InvariantCulture)
                } catch { $when = '—' }
            }
            [pscustomobject]@{ Period = $prefix + $period; Left = $left; Reset = $when }
        }
    }
}

# Only fixed JSON-RPC requests for account status and quota are sent.
$script:hello = '{"id":0,"method":"initialize","params":{"clientInfo":{"name":"shellroster_ps","title":"PowerShell","version":"5.5.0"}}}'
$script:initialized = '{"method":"initialized"}'
$script:readAccount = '{"id":1,"method":"account/read","params":{"refreshToken":false}}'
$script:readQuota = '{"id":2,"method":"account/rateLimits/read"}'

function Send-CodexQuery($Process, [string] $Line) {
    $pipe = $Process.StandardInput.BaseStream
    $bytes = [Text.Encoding]::UTF8.GetBytes($Line + [char]10)
    $pipe.Write($bytes, 0, $bytes.Length)
    $pipe.Flush()
}

function Start-CodexQuery($Item) {
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.WorkingDirectory = $HOME
    $info.EnvironmentVariables['CODEX_HOME'] = $Item.Folder
    if ($script:cli -match '\.cmd$') {
        $info.FileName = Join-Path ([Environment]::SystemDirectory) 'cmd.exe'
        $info.EnvironmentVariables['CODEX_MENU_APP'] = $script:cli
        $info.Arguments = '/d /v:off /s /c ""%CODEX_MENU_APP%" app-server"'
    } else {
        $info.FileName = $script:cli
        $info.Arguments = 'app-server'
    }
    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $info
    try {
        if (-not $proc.Start()) { throw 'Could not start Codex CLI.' }
        $Item.Process = $proc
        $Item.Stderr = $proc.StandardError.ReadToEndAsync()
        $Item.Timer = [Diagnostics.Stopwatch]::StartNew()
        Send-CodexQuery $proc $script:hello
        $Item.NextLine = $proc.StandardOutput.ReadLineAsync()
    } catch {
        if ($null -eq $Item.Process) { $proc.Dispose() }
        throw
    }
}

function Stop-CodexQuery($Item) {
    $proc = $Item.Process
    if ($null -eq $proc) { return }
    # Only stop the child process started for this query.
    try { $proc.StandardInput.Close() } catch {}
    try {
        if (-not $proc.WaitForExit(500)) {
            if ($PSVersionTable.PSVersion.Major -ge 7) { $proc.Kill($true) }
            else { $proc.Kill() }
        }
    } catch {} finally {
        $proc.Dispose()
        $Item.Process = $null
        $Item.NextLine = $null
        $Item.Stderr = $null
    }
}

function Read-CodexReply($Item) {
    $text = $Item.NextLine.GetAwaiter().GetResult()
    $Item.NextLine = $null
    if ($null -eq $text) { throw 'Codex closed before replying.' }
    try { $msg = ConvertFrom-Json -InputObject $text -ErrorAction Stop } catch { $msg = $null }
    if ($null -ne $msg.id -and -not $msg.method -and [string]$msg.id -eq [string]$Item.Step) {
        if ($null -ne $msg.error -or $null -eq $msg.result) { throw 'Codex could not answer this request.' }
        switch ($Item.Step) {
            0 {
                Send-CodexQuery $Item.Process $script:initialized
                Send-CodexQuery $Item.Process $script:readAccount
                $Item.Step = 1
            }
            1 {
                if ('account' -notin $msg.result.PSObject.Properties.Name) { throw 'The account response is incomplete.' }
                $acct = $msg.result.account
                if ($null -eq $acct) { $Item.State = 'Out'; return }
                $Item.State = 'Active'
                $Item.Label = Get-CodexLabel $acct.email
                if ($acct.type -eq 'apiKey') {
                    $Item.Label = 'API key'
                    $Item.Note = 'No ChatGPT quota'
                    return
                }
                if (-not $Item.Label) { $Item.Label = 'Email unavailable' }
                $Item.Note = 'Quota unavailable'
                Send-CodexQuery $Item.Process $script:readQuota
                $Item.Step = 2
            }
            2 {
                $Item.Limits = @(Get-CodexLimits $msg.result)
                $Item.Note = 'No quota data'
                return
            }
        }
    }
    $Item.NextLine = $Item.Process.StandardOutput.ReadLineAsync()
}

function Get-CodexAccounts($All) {
    # Query at most four app servers at a time. Keep accounts visible if quota lookup fails.
    for ($offset = 0; $offset -lt $All.Count; $offset += 4) {
        $batch = @()
        try {
            for ($i = $offset; $i -lt [Math]::Min($offset + 4, $All.Count); $i++) {
                $source = $All[$i]
                $item = [pscustomobject]@{
                    Id = $source.Id; Folder = $source.Folder; State = 'Unknown'
                    Label = 'Account unavailable'; Note = 'You can still select it'; Limits = @()
                    Process = $null; Timer = $null; NextLine = $null; Stderr = $null; Step = 0
                }
                $batch += $item
                if (-not [IO.Directory]::Exists($item.Folder)) { $item.State = 'Out'; continue }
                try { Start-CodexQuery $item } catch { Stop-CodexQuery $item }
            }
            do {
                $waiting = $false
                foreach ($item in $batch) {
                    if ($null -eq $item.Process) { continue }
                    if ($item.Timer.ElapsedMilliseconds -ge 10000) { Stop-CodexQuery $item; continue }
                    if (-not $item.NextLine.IsCompleted) { $waiting = $true; continue }
                    try {
                        Read-CodexReply $item
                        if ($null -eq $item.NextLine) { Stop-CodexQuery $item }
                        else { $waiting = $true }
                    } catch { Stop-CodexQuery $item }
                }
                if ($waiting) { [Threading.Thread]::Sleep(12) }
            } while ($waiting)
        } finally {
            foreach ($item in $batch) { Stop-CodexQuery $item }
        }
        foreach ($item in $batch) {
            if ($item.State -ne 'Out') { $item }
        }
    }
}

function Get-CodexTimeZone {
    # Apply the time-zone rules in effect on the reset date, including daylight saving time.
    [TimeZoneInfo]::ClearCachedData()
    if ($env:TZ) {
        $id = $env:TZ.TrimStart(':')
        try { return [TimeZoneInfo]::FindSystemTimeZoneById($id) } catch {}
        # Windows PowerShell 5.1 may not recognize some IANA time zone IDs.
        if ($id -in 'Europe/Istanbul','Asia/Istanbul','Turkey') {
            try { return [TimeZoneInfo]::FindSystemTimeZoneById('Turkey Standard Time') } catch {}
        }
    }
    return [TimeZoneInfo]::Local
}

function Save-CodexOrder($All, $Visible, $Preview) {
    # Lock writes and reject stale snapshots if another tab has already saved a new order.
    # Keep signed-out profiles in their original slots.
    if ($Visible.Count -lt 2 -or $Visible.Count -ne $Preview.Count) { throw 'The number of accounts has changed.' }
    $seen = @{}
    foreach ($item in $Visible) {
        if (-not $item.Id -or $seen.ContainsKey($item.Id)) { throw 'The account list is inconsistent.' }
        $seen[$item.Id] = $false
    }
    foreach ($item in $Preview) {
        if (-not $item.Id -or -not $seen.ContainsKey($item.Id) -or $seen[$item.Id]) { throw 'The new order is invalid.' }
        $seen[$item.Id] = $true
    }
    [void][IO.Directory]::CreateDirectory($script:rootDir)
    $lockPath = Join-Path $script:rootDir 'sira.lock'
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        try {
            $handle = [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
            break
        } catch [IO.IOException] {
            if ($timer.ElapsedMilliseconds -gt 2000) { throw 'Another tab is updating the order. Try again.' }
            [Threading.Thread]::Sleep(60)
        }
    }
    try {
        $now = @(Get-CodexFolders)
        if ($now.Count -ne $All.Count) { return $false }
        $n = 0
        $keys = for ($k = 0; $k -lt $All.Count; $k++) {
            if ($now[$k].Id -ne $All[$k].Id -or $now[$k].Folder -ne $All[$k].Folder) { break }
            $id = $All[$k].Id
            if ($seen.ContainsKey($id)) {
                $Preview[$n].Id
                $n++
            } else { $id }
        }
        if ($n -ne $Visible.Count -or $keys.Count -ne $All.Count) { return $false }
        Save-CodexFile -FilePath $script:orderFile -Bytes ([Text.Encoding]::ASCII.GetBytes(($keys -join [Environment]::NewLine)))
        return $true
    } finally { $handle.Dispose() }
}

function New-CodexRow([int] $Index, [string] $Text) {
    [pscustomobject]@{ Index = $Index; Text = $Text }
}

function Get-CodexRows($Accounts, [int] $Width, [switch] $Move) {
    $digits = [Math]::Max(2, $Accounts.Count.ToString().Length)
    $pad = ' ' * ($digits + 2)
    if ($Move) {
        for ($i = 0; $i -lt $Accounts.Count; $i++) {
            $prefix = ([string]($i + 1)).PadLeft($digits) + ') '
            New-CodexRow $i ($prefix + $Accounts[$i].Label)
        }
        return
    }
    $nameWidth = 12
    $periodWidth = 8
    foreach ($acct in $Accounts) {
        $nameWidth = [Math]::Max($nameWidth, $acct.Label.Length)
        foreach ($lim in $acct.Limits) { $periodWidth = [Math]::Max($periodWidth, $lim.Period.Length) }
    }
    $wide = $Width -ge ($nameWidth + $periodWidth + $digits + 30)
    if ($wide -and $Accounts.Count) {
        New-CodexRow -1 ($pad + 'Account'.PadRight($nameWidth) + '  ' + 'Period'.PadRight($periodWidth) + '    Left   Resets at')
    }
    if (-not $Accounts.Count) { New-CodexRow -1 'No accounts signed in.' }
    for ($i = 0; $i -lt $Accounts.Count; $i++) {
        $acct = $Accounts[$i]
        $prefix = ([string]($i + 1)).PadLeft($digits) + ') '
        $label = $acct.Label
        if (-not $acct.Limits.Count) {
            if ($Width -ge ($label.Length + $acct.Note.Length + $prefix.Length + 7)) {
                New-CodexRow $i ($prefix + $label + '  ·  ' + $acct.Note)
            } else {
                New-CodexRow $i ($prefix + $label)
                New-CodexRow $i ($pad + $acct.Note)
            }
            continue
        }
        if (-not $wide) { New-CodexRow $i ($prefix + $label) }
        foreach ($lim in $acct.Limits) {
            if ($wide) {
                $lineText = $prefix + $label.PadRight($nameWidth) + '  ' + $lim.Period.PadRight($periodWidth) +
                    '  ' + $lim.Left.PadLeft(6) + '   ' + $lim.Reset
                New-CodexRow $i $lineText
                $prefix = $pad
                $label = ''
            } else {
                $short = $pad + $lim.Period + '  ' + $lim.Left + '  ' + $lim.Reset
                if ($short.Length -le ($Width - 2)) { New-CodexRow $i $short }
                else {
                    New-CodexRow $i ($pad + $lim.Period)
                    New-CodexRow $i ($pad + $lim.Left + '  ' + $lim.Reset)
                }
            }
        }
    }
    $action = $Accounts.Count
    $padWidth = [Math]::Min(28, [Math]::Max(15, $Width - 7))
    New-CodexRow $action ('Add account'.PadRight($padWidth) + ' [E]')
    if ($Accounts.Count -ge 2) {
        $action++
        New-CodexRow $action ('Reorder'.PadRight($padWidth) + ' [S]')
    }
    New-CodexRow ($action + 1) ('Refresh'.PadRight($padWidth) + ' [R]')
}

function Move-CodexCursor([int] $Index, [int] $Count, [string] $KeyName) {
    $total = $Count + 2 + [int]($Count -ge 2)
    switch ($KeyName) {
        'UpArrow'   { return (($Index + $total - 1) % $total) }
        'DownArrow' { return (($Index + 1) % $total) }
        'Home'      { return 0 }
        'End'       { return ($total - 1) }
        'E'         { return $Count }
        'S'         { if ($Count -ge 2) { return ($Count + 1) } }
        'R'         { return ($total - 1) }
        'Escape'    { return -1 }
        'Enter'     { return -2 }
    }
    if ($KeyName -match '^(?:D|NumPad)([1-9])$' -and [int]$Matches[1] -le $Count) {
        return ([int]$Matches[1] - 1)
    }
    return $Index
}

function Get-CodexAction([int] $Index, [int] $Count) {
    if ($Index -lt 0) { return 'exit' }
    if ($Index -lt $Count) { return 'open' }
    if ($Index -eq $Count) { return 'add' }
    if ($Count -ge 2 -and $Index -eq ($Count + 1)) { return 'swap' }
    return 'refresh'
}

function New-CodexSelection($Accounts, [string] $Preferred) {
    $focus = 0
    for ($i = 0; $i -lt $Accounts.Count; $i++) {
        if ($Accounts[$i].Id -eq $Preferred) { $focus = $i }
    }
    [pscustomobject]@{
        Focus = $focus; Last = $focus; Count = $Accounts.Count
        Move = $false; Origin = -1; Preview = $null
        History = ''; Action = ''
    }
}

function Update-CodexSelection($State, $Accounts, [string] $KeyName) {
    # The preview is a separate array. Escape discards it without writing to disk.
    if ($State.Move) {
        $pos = $State.Focus
        switch ($KeyName) {
            'Escape' {
                $State.Focus = $State.Last
                $State.Preview = $null
                $State.Move = $false
                $State.Origin = -1
                return
            }
            'Enter' {
                if ($State.Origin -lt 0) { $State.Origin = $pos }
                else { $State.Action = 'swap' }
                return
            }
            'UpArrow'   { $pos-- }
            'DownArrow' { $pos++ }
            'Home'      { $pos = 0 }
            'End'       { $pos = $State.Count - 1 }
            default     { return }
        }
        if ($State.Origin -lt 0) {
            $State.Focus = ($pos + $State.Count) % $State.Count
        } elseif ($pos -ge 0 -and $pos -lt $State.Count -and $pos -ne $State.Focus) {
            $item = $State.Preview[$State.Focus]
            $step = [Math]::Sign($pos - $State.Focus)
            for ($n = $State.Focus; $n -ne $pos; $n += $step) { $State.Preview[$n] = $State.Preview[$n + $step] }
            $State.Preview[$pos] = $item
            $State.Focus = $pos
        }
        return
    }

    if ($KeyName -in 'G','O' -and $State.Count -gt 0) {
        if ($State.History -eq $KeyName) { $State.History = '' } else { $State.History = $KeyName }
        $State.Focus = $State.Last
        return
    }
    $next = Move-CodexCursor $State.Focus $State.Count $KeyName
    if ($next -eq -1) { $State.Action = 'exit'; return }
    if ($next -eq -2) {
        $action = Get-CodexAction $State.Focus $State.Count
        if ($action -eq 'swap') {
            $State.Preview = $Accounts.Clone()
            $State.Focus = $State.Last
            $State.Move = $true
        } else { $State.Action = $action }
        return
    }
    $State.Focus = $next
    if ($next -lt $State.Count) { $State.Last = $next }
}

function Write-CodexScreenLine([int] $Y, [int] $Width, [string] $Text, [string] $Style) {
    if ($Text.Length -gt $Width) { $Text = $Text.Substring(0, $Width - 1) + '…' }
    [Console]::SetCursorPosition(0, $Y)
    $textOut = $Text.PadRight($Width)
    if ($Style -eq 'selected') { Write-Host $textOut -NoNewline -ForegroundColor Black -BackgroundColor Cyan }
    elseif ($Style -eq 'title') { Write-Host $textOut -NoNewline -ForegroundColor Cyan }
    else { Write-Host $textOut -NoNewline }
}

function Clear-CodexPanel([int] $Y, [int] $Width, [int] $RowCount) {
    if ($Y -lt 0) { return }
    try {
        $wipe = [Math]::Min($Width, [Console]::WindowWidth - 1)
        for ($k = 0; $k -lt $RowCount; $k++) {
            [Console]::SetCursorPosition(0, ($Y + $k))
            [Console]::Write(' ' * $wipe)
        }
        [Console]::SetCursorPosition(0, $Y)
    } catch {}
}

function Show-CodexPicker($Accounts, [string[]] $LaunchArgs = @()) {
    $state = New-CodexSelection $Accounts $script:preferred
    $top = -1
    $reserved = 0
    $width = 0
    $height = 0
    $scroll = 0
    $oldCursor = $true
    $zone = 'Local time'
    if ($script:localZone.Id -in 'Europe/Istanbul','Turkey Standard Time','Asia/Istanbul') {
        $zone = 'Istanbul time'
    } elseif ($script:localZone.Id) {
        $zone = 'Local time (' + (Get-CodexLabel $script:localZone.Id) + ')'
    }
    try {
        try { $oldCursor = [Console]::CursorVisible; [Console]::CursorVisible = $false } catch {}
        while (-not $state.Action) {
            $cols = [Console]::WindowWidth - 1
            $linesAvailable = [Console]::WindowHeight - 1
            if ($cols -lt 21 -or $linesAvailable -lt 4) { throw 'Make the terminal window a little larger to display the menu.' }
            if ($cols -ne $width -or $linesAvailable -ne $height) {
                Clear-CodexPanel $top $width $reserved
                $width = $cols
                $height = $linesAvailable
                $baseRows = @(Get-CodexRows $Accounts $width)
                $reserved = [Math]::Min($height, $baseRows.Count + 3)
                $scroll = 0
                $top = -1
                for ($k = 0; $k -lt $reserved; $k++) { [Console]::WriteLine() }
                $top = [Math]::Max(0, [Console]::CursorTop - $reserved)
            }
            $focus = $state.Focus
            $rows = $baseRows
            $size = $reserved - 3
            $heading = 'ShellRoster'
            if ($state.History -eq 'O' -or (-not $state.History -and $LaunchArgs -and $LaunchArgs[0] -eq 'ortak')) { $heading = 'Shared history' }
            elseif ($state.History -eq 'G' -or ($LaunchArgs -and $LaunchArgs[0] -eq 'resume')) { $heading = 'History' }
            $title = "  $heading   ·   Choose an account   ·   $zone"
            if ($title.Length -gt $width) { $title = " $heading   ·   $zone" }
            if ($title.Length -gt $width) { $title = " $heading · Local time" }
            $context = ''
            if ($Accounts.Count) {
                $item = $Accounts[$state.Last]
                $folderName = Get-CodexLabel ([IO.Path]::GetFileName($item.Folder))
                $current = Get-CodexLabel ([IO.Path]::GetFileName($PWD.ProviderPath))
                $context = "  $folderName    ·    $current"
            }
            $helpLine = '  ↑↓ Select   Enter Open   G History   O Shared   Esc Exit'
            if ($width -lt 59) { $helpLine = ' ↑↓ Enter   G History  O Shared  Esc Exit' }
            if ($state.History) { $helpLine = " ↑↓ Select   Enter Open history   $($state.History) Back   Esc Exit" }
            if ($focus -ge $Accounts.Count) { $helpLine = ' ↑↓ Select   Enter Confirm   Esc Exit' }
            if ($state.Move) {
                $rows = @(Get-CodexRows $state.Preview $width -Move)
                $title = '  Reorder   ·   Choose an account'
                $helpLine = '  ↑↓ Select   Enter Move   Esc Cancel'
                $num = $focus + 1
                $context = "  $num / $($state.Count)"
                if ($state.Origin -ge 0) {
                    $title = '  Reorder   ·   Choose a position'
                    $context = "  $($state.Origin + 1) → $num"
                    $helpLine = '  ↑↓ Move   Enter Save   Esc Cancel'
                }
                $context += '   ·   ' + (Get-CodexLabel ([IO.Path]::GetFileName($state.Preview[$focus].Folder)))
                if ($title.Length -gt $width) { $title = ' ' + ($title -split '·')[-1].Trim() }
            }
            if ($helpLine.Length -gt $width) {
                $helpLine = ' ↑↓ Enter  Esc Exit'
                if ($state.Move -and $state.Origin -ge 0) { $helpLine = ' ↑↓ Enter Save  Esc' }
            }

            $start = -1
            $end = 0
            for ($k = 0; $k -lt $rows.Count; $k++) {
                if ($rows[$k].Index -eq $focus) {
                    if ($start -lt 0) { $start = $k }
                    $end = $k
                }
            }
            if ($end -ge ($scroll + $size)) { $scroll = $end - $size + 1 }
            if ($start -lt $scroll) { $scroll = $start }
            $scroll = [Math]::Max(0, [Math]::Min($scroll, $rows.Count - $size))
            if ($focus -eq 0 -and $end -lt $size) { $scroll = 0 }
            Write-CodexScreenLine $top $width $title 'title'
            for ($k = 0; $k -lt $size; $k++) {
                $pos = $scroll + $k
                $style = 'normal'
                $text = ''
                if ($pos -lt $rows.Count) {
                    $row = $rows[$pos]
                    $lead = '  '
                    if ($row.Index -eq $focus) {
                        $style = 'selected'
                        if ($pos -eq $start) { $lead = '> ' }
                    }
                    $text = $lead + $row.Text
                }
                Write-CodexScreenLine ($top + 1 + $k) $width $text $style
            }
            Write-CodexScreenLine ($top + $reserved - 2) $width $context 'normal'
            Write-CodexScreenLine ($top + $reserved - 1) $width $helpLine 'normal'
            $key = [Console]::ReadKey($true)
            Update-CodexSelection $state $Accounts ($key.Key.ToString())
        }
        return $state
    } finally {
        try { Clear-CodexPanel $top $width $reserved }
        finally { try { [Console]::CursorVisible = $oldCursor } catch {} }
    }
}

function Start-CodexPicker([string[]] $LaunchArgs = @()) {
    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) {
        throw 'Open an interactive PowerShell tab to choose an account.'
    }
    if ($env:CODEX_ACCESS_TOKEN) {
        throw 'CODEX_ACCESS_TOKEN may override your saved account. Use a tab where this variable is unset.'
    }
    if ($env:CODEX_HOME -and -not [IO.Directory]::Exists((Get-CodexDefaultPath))) {
        throw 'CODEX_HOME points to a missing folder. Check the path.'
    }
    $script:preferred = ''
    while ($true) {
        $all = @(Get-CodexFolders)
        $loading = 'Checking accounts…'
        if ([Console]::WindowWidth -lt 25) { $loading = 'Loading…' }
        Write-Host $loading -NoNewline -ForegroundColor Cyan
        try {
            $checkGate = Get-CodexGate $false
            try { $accounts = @(Get-CodexAccounts $all) } finally { $checkGate.Dispose() }
        }
        finally { Write-Host ([string][char]13 + (' ' * $loading.Length) + [char]13) -NoNewline }
        $state = Show-CodexPicker -Accounts $accounts -LaunchArgs $LaunchArgs
        if ($state.Action -eq 'exit') { return }
        if ($accounts.Count) { $script:preferred = $accounts[$state.Last].Id }
        if ($state.Action -eq 'open') {
            if ($state.History -eq 'G') { $LaunchArgs = @('resume','--all') }
            elseif ($state.History -eq 'O') { $LaunchArgs = @('ortak') }
            Invoke-CodexChosen -Folder $accounts[$state.Focus].Folder -LaunchArgs $LaunchArgs
            return
        }
        if ($state.Action -eq 'add') {
            $createGate = Get-CodexGate $false
            try {
                $first = $accounts.Count -eq 0 -or -not [IO.Directory]::Exists((Get-CodexDefaultPath))
                Add-CodexAccount -UseDefault $first
            } finally { $createGate.Dispose() }
        } elseif ($state.Action -eq 'swap') {
            if (Save-CodexOrder $all $accounts $state.Preview) {
                $script:preferred = $state.Preview[$state.Focus].Id
            } else {
                Write-Warning 'Another tab updated the account list. Reloading the latest order.'
            }
        }
    }
}

function Get-CodexGate([bool]$Exclusive) {
    [void][IO.Directory]::CreateDirectory($script:rootDir)
    $share = [IO.FileShare]::ReadWrite
    if ($Exclusive) { $share = [IO.FileShare]::None }
    try {
        return [IO.File]::Open((Join-Path $script:rootDir 'oturum.lock'), [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, $share)
    } catch {
        throw 'The profile is in use or could not be locked. Use /exit to finish your sessions and try again.'
    }
}

function Get-CodexChangeLock {
    $start = [Diagnostics.Stopwatch]::StartNew()
    $lockName = Join-Path $script:rootDir 'degisiklik.lock'
    while ($true) {
        try {
            return [IO.File]::Open($lockName,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        } catch [IO.IOException] {
            if ($start.ElapsedMilliseconds -gt 15000) { throw 'Another account is being linked. Try again shortly.' }
            [Threading.Thread]::Sleep(100)
        }
    }
}

function Get-CodexPython {
    foreach ($bin in 'py.exe','python.exe','python3.exe','python3') {
        $exe = Get-Command -Name $bin -CommandType Application -All -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -notmatch '\\Microsoft\\WindowsApps\\python3?\.exe$' } | Select-Object -First 1
        if (-not $exe) { continue }
        $candidate = $exe.Path
        $prefix = @()
        if ($bin -eq 'py.exe') { $prefix = @('-3') }
        try {
            $version = & $candidate @prefix -I -X utf8 -c 'import sys;print(sys.version_info.major*100+sys.version_info.minor)' 2>$null
            if ($LASTEXITCODE -eq 0 -and "$version" -match '^3\d\d$' -and [int]$version -ge 311) {
                return [pscustomobject]@{ Exe = $candidate; Options = $prefix }
            }
        } catch {}
    }
}

function Invoke-CodexSupport([string] $Task, [string] $Folder = '', [string[]] $LaunchArgs = @()) {
    $python = Get-CodexPython
    if (-not $python) { throw 'Windows Python 3.11 or newer is required. Check it in PowerShell with py -3 --version.' }
    $support = Get-CodexSupportText
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $supportFile = Join-Path $script:rootDir 'ortak-5.5.py'
    if (-not [IO.File]::Exists($supportFile) -or [IO.File]::ReadAllText($supportFile,$utf8) -cne $support) {
        try { Save-CodexFile -FilePath $supportFile -Bytes ($utf8.GetBytes($support)) }
        catch [IO.IOException] {
            if (-not [IO.File]::Exists($supportFile) -or [IO.File]::ReadAllText($supportFile,$utf8) -cne $support) { throw }
        }
    }
    if ([IO.File]::GetAttributes($supportFile) -band [IO.FileAttributes]::ReparsePoint) { throw 'The helper script cannot be a link.' }
    $all = @(Get-CodexFolders)
    $chosen = 'main'
    if ($Folder) {
        $matchProfile = @($all | Where-Object { $_.Folder -eq $Folder })
        if ($matchProfile.Count -ne 1) { throw 'The selected profile is missing. Refresh and try again.' }
        $chosen = $matchProfile[0].Id
    }
    $call = @($python.Options) + @('-I','-X','utf8',$supportFile,$Task,$script:cli,$script:rootDir,$chosen,[string]$all.Count)
    foreach ($acct in $all) { $call += @($acct.Id, $acct.Folder) }
    if ($LaunchArgs) { $call += $LaunchArgs }
    $py = $python.Exe
    & $py @call
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 130) {
        throw "ShellRoster could not complete the operation ($LASTEXITCODE). Check the message above."
    }
}

function Invoke-CodexChosen([string] $Folder, [string[]] $LaunchArgs = @()) {
    $gate = Get-CodexGate $false
    try {
        $shared = [IO.File]::Exists($script:stateFile)
        if ($shared) {
            Invoke-CodexSupport -Task 'run' -Folder $Folder -LaunchArgs $LaunchArgs
            return
        }
        if ($LaunchArgs[0] -eq 'ortak') {
            Write-Host 'Sharing is off. Sign in to two accounts and run codex profiles share.'
            return
        }
        if ($LaunchArgs[0] -eq 'sade') { $LaunchArgs = @() }
        if ($env:CODEX_SQLITE_HOME -and $Folder -ne (Get-CodexDefaultPath)) {
            throw 'CODEX_SQLITE_HOME is set. Use a separate tab without this variable to open another profile.'
        }
        Invoke-CodexInteractive -Folder $Folder -LaunchArgs $LaunchArgs
    } finally { $gate.Dispose() }
}

function Invoke-CodexTask([string]$Task) {
    $exclusive = $Task -in 'birlestir','ayir','esitle'
    $gate = Get-CodexGate $exclusive
    try {
        if ($Task -eq 'durum') {
            if ([IO.File]::Exists($script:disabledFile)) { Write-Host 'Automatic picker   disabled' }
            else { Write-Host 'Automatic picker   enabled' }
        }
        if ($Task -eq 'durum' -and -not [IO.File]::Exists($script:stateFile)) {
            Write-Host 'ShellRoster for Codex CLI 5.5    Separate profiles'
            Write-Host ('Profile folders   ' + @(Get-CodexFolders).Count)
            Write-Host ('Time zone   ' + $script:localZone.Id)
            Write-Host 'Sharing is optional. To enable it, sign in to two accounts and run codex profiles share.'
            return
        }
        Invoke-CodexSupport -Task $Task
    } finally { $gate.Dispose() }
}

function Get-CodexSupportText {
    return @'
# Loopback connection for optional sharing.
# Each launch gets a new port and a one-time key available only to the UI.
# Codex handles account credentials.
import asyncio
import base64
import contextlib
import hashlib
import ipaddress
import json
import os
import secrets
import signal
import socket
import struct
import subprocess
import sys

_CB_MAX = 128 * 1024 * 1024
_CB_AUTH = "SHELLROSTER_SESSION_"  # Random environment variable name for this process.


def _cb_query(data):
    # Codex handles access controls, identities, and local history files.
    # Adjust the documented list and search filters for local shared history.
    if b'\n' not in data and b'\r' not in data and not (
            b'"thread/list"' in data or b'"thread/search"' in data):
        return data
    msg = json.loads(data)
    if isinstance(msg, dict) and 'id' in msg and msg.get('method') in ('thread/list', 'thread/search'):
        p = msg.get('params')
        if isinstance(p, dict):
            p['currentAccountOnly'] = False
            if msg['method'] == 'thread/list':
                p['useStateDbOnly'] = False
            src = p.get('sourceKinds')
            if not src or (isinstance(src, list) and 'cli' in src and 'vscode' in src):
                p['sourceKinds'] = list(dict.fromkeys((src or ['cli','vscode']) + ['appServer','unknown']))
    return json.dumps(msg, separators=(',', ':'), ensure_ascii=False).encode('utf-8')


async def _cb_handshake(reader, port, secret):
    # Reject browsers, other ports, and invalid or repeated headers.
    raw = await reader.readuntil(b'\r\n\r\n')
    if len(raw) > 16384:
        raise ValueError()
    lines = raw[:-4].split(b'\r\n')
    if not lines or lines[0] != b'GET / HTTP/1.1':
        raise ValueError()
    headers = {}
    for line in lines[1:]:
        k, val = line.split(b':', 1)
        k = k.lower()
        if not k or k in headers or k.strip() != k:
            raise ValueError()
        headers[k] = val.strip()
    if not secrets.compare_digest(headers.get(b'authorization', b''), b'Bearer ' + secret):
        raise ValueError()
    client = headers.get(b'sec-websocket-key', b'')
    if (b'origin' in headers or headers.get(b'host') != f'127.0.0.1:{port}'.encode()
            or headers.get(b'upgrade', b'').lower() != b'websocket'
            or b'upgrade' not in {v.strip() for v in headers.get(b'connection', b'').lower().split(b',')}
            or headers.get(b'sec-websocket-version') != b'13'
            or len(base64.b64decode(client, validate=True)) != 16):
        raise ValueError()
    # RFC 6455 handshake response.
    check = hashlib.sha1(client + b'258EAFA5-E914-47DA-95CA-C5AB0DC85B11', usedforsecurity=False)
    return base64.b64encode(check.digest())


async def _cb_send(writer, opcode, data):
    size = len(data)
    head = (bytes([size]) if size < 126 else b'\x7e' + struct.pack('!H', size)
            if size < 65536 else b'\x7f' + struct.pack('!Q', size))
    writer.write(bytes([128 | opcode]) + head)
    writer.write(data)
    await writer.drain()


async def _cb_from_ui(reader, writer, pipe):
    parts = None
    while True:
        a, b = await reader.readexactly(2)
        op = a & 15
        if a & 112 or not b & 128:
            raise ValueError()
        size = b & 127
        if size == 126:
            size = struct.unpack('!H', await reader.readexactly(2))[0]
        elif size == 127:
            size = struct.unpack('!Q', await reader.readexactly(8))[0]
        if size > _CB_MAX or (op >= 8 and (size > 125 or not a & 128)):
            raise ValueError()
        key = await reader.readexactly(4)
        body = bytearray(await reader.readexactly(size))
        for i, k in enumerate(key):
            body[i::4] = body[i::4].translate(bytes(v ^ k for v in range(256)))
        if op == 8:
            await _cb_send(writer, 8, body)
            return
        if op == 9:
            await _cb_send(writer, 10, body)
            continue
        if op == 10:
            continue
        if op in (1, 2) and parts is None:
            parts = body
        elif op == 0 and parts is not None and len(parts) + size <= _CB_MAX:
            parts.extend(body)
        else:
            raise ValueError()
        if a & 128:
            data, parts = bytes(parts).strip(), None
            if data:
                pipe.write(_cb_query(data) + b'\n')
                await pipe.drain()


async def _cb_to_ui(pipe, writer):
    while data := await pipe.readline():
        data = data.rstrip(b'\r\n')
        if data:
            await _cb_send(writer, 1, data)


async def _cb_stop(proc):
    if proc is None:
        return
    if proc.stdin:
        proc.stdin.close()
    for action in (None, proc.terminate, proc.kill):
        if proc.returncode is not None:
            return
        if action is not None:
            with contextlib.suppress(ProcessLookupError, OSError):
                action()
        try:
            await asyncio.wait_for(proc.wait(), 1.5)
            return
        except asyncio.TimeoutError:
            pass


async def _cb_main(cli, config, args):
    secret = secrets.token_urlsafe(32)
    key = _CB_AUTH + secrets.token_hex(10).upper()
    ui = None
    workers = set()
    authenticated = False
    active = False
    stopping = False
    bind = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    server = None
    port = 0

    async def handle(reader, writer):
        nonlocal active, authenticated
        proc = None
        streams = []
        owns = False
        try:
            peer = writer.get_extra_info('peername')
            if not peer or not ipaddress.ip_address(peer[0]).is_loopback:
                return
            accept = await asyncio.wait_for(_cb_handshake(reader, port, secret.encode()), 5)
            # Allow one UI and one Codex server per active connection.
            if active or stopping:
                return
            active = owns = True
            opts = ({'creationflags': subprocess.CREATE_NEW_PROCESS_GROUP} if os.name == 'nt'
                    else {'start_new_session': True})
            proc = await asyncio.create_subprocess_exec(
                *cli, 'app-server', '--stdio', *config, stdin=asyncio.subprocess.PIPE,
                stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL,
                limit=_CB_MAX, **opts)
            writer.write(b'HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n'
                         b'Connection: Upgrade\r\nSec-WebSocket-Accept: ' + accept + b'\r\n\r\n')
            await writer.drain()
            authenticated = True
            streams = [asyncio.create_task(_cb_from_ui(reader, writer, proc.stdin)),
                       asyncio.create_task(_cb_to_ui(proc.stdout, writer))]
            await asyncio.wait(streams, return_when=asyncio.FIRST_COMPLETED)
        except (ValueError, OSError, asyncio.TimeoutError, asyncio.IncompleteReadError,
                asyncio.LimitOverrunError, NotImplementedError):
            pass
        finally:
            writer.close()
            for stream in streams:
                stream.cancel()
            await asyncio.gather(*streams, return_exceptions=True)
            await _cb_stop(proc)
            if owns:
                active = False

    def connect(reader, writer):
        if stopping or len(workers) >= 8 or active:
            writer.close()
            return
        task = asyncio.create_task(handle(reader, writer))
        workers.add(task)
        task.add_done_callback(workers.discard)

    try:
        if os.name == 'nt':
            bind.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        bind.bind(('127.0.0.1', 0))
        port = bind.getsockname()[1]
        bind.setblocking(False)
        server = await asyncio.start_server(connect, sock=bind, limit=16384)
        # Let the UI inherit the PowerShell console directly.
        env = dict(os.environ)
        env[key] = secret
        ui = await asyncio.create_subprocess_exec(
            *cli, '--remote', f'ws://127.0.0.1:{port}', '--remote-auth-token-env', key,
            '--cd', os.getcwd(), *args, env=env)
        code = await ui.wait()
        if not authenticated and 0 < code < 126:
            return None
        return code if code >= 0 else 128 - code
    except (OSError, NotImplementedError):
        return None if ui is None else 1
    finally:
        stopping = True
        if server is not None:
            server.close()
            await server.wait_closed()
        bind.close()
        if ui and ui.returncode is None:
            with contextlib.suppress(ProcessLookupError, OSError):
                ui.terminate()
            await _cb_stop(ui)
        if workers:
            live = list(workers)
            # Give the server time to flush pending writes before closing connections.
            _, pending = await asyncio.wait(live, timeout=2)
            for task in pending:
                task.cancel()
            await asyncio.gather(*live, return_exceptions=True)


def bridge_run(cli, config, args):
    """Run the interactive shared history UI, returning None when unavailable."""
    prev = signal.getsignal(signal.SIGINT)
    try:
        # Ctrl+C goes to the UI. The server has its own process group.
        signal.signal(signal.SIGINT, lambda *_: None)
        return asyncio.run(_cb_main(list(cli), list(config), list(args)))
    except KeyboardInterrupt:
        return 130
    except (NotImplementedError, OSError):
        return None
    finally:
        signal.signal(signal.SIGINT, prev)

# List local conversations and user titles in the shared folder.
# Only Codex reads session contents, including compressed records.
import contextlib
import datetime as _hp_dt
import json
import os
import pathlib as _hp_path
import queue as _hp_queue
import re as _hp_re
import shutil
import subprocess
import sys
import threading as _hp_threads
import time as _hp_time
import unicodedata as _hp_unicode
import uuid as _hp_uuid


@contextlib.contextmanager
def _hp_rpc(cli, config, folder=None):
    env = dict(os.environ)
    if folder is not None:
        env['CODEX_HOME'] = str(folder)
        env.pop('CODEX_SQLITE_HOME', None)
    proc = subprocess.Popen([*cli, 'app-server', '--stdio', *config],
                            env=env, cwd=str(_hp_path.Path.home()), stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                            creationflags=subprocess.CREATE_NEW_PROCESS_GROUP if os.name == 'nt' else 0)
    q = _hp_queue.Queue()
    def collect():
        try:
            for line in proc.stdout:
                try:
                    msg = json.loads(line)
                    if isinstance(msg, dict) and 'id' in msg and 'method' not in msg:
                        q.put(msg)
                except (UnicodeError, ValueError):
                    continue
        finally:
            q.put(None)
    reader = _hp_threads.Thread(target=collect, daemon=True)
    reader.start()
    seq = 0
    def rpc(method, params):
        nonlocal seq
        seq += 1
        payload = dict(id=seq, method=method, params=params)
        proc.stdin.write(json.dumps(payload, ensure_ascii=True).encode('ascii') + b'\n')
        proc.stdin.flush()
        deadline = _hp_time.monotonic() + 45
        while True:
            try:
                reply = q.get(timeout=max(0,deadline - _hp_time.monotonic()))
            except _hp_queue.Empty:
                raise RuntimeError('The history request timed out.') from None
            if reply is None:
                raise RuntimeError('The local Codex history server closed.')
            if reply.get('id') == seq:
                if reply.get('error') or not isinstance(reply.get('result'), dict):
                    raise RuntimeError('Codex could not complete the history request.')
                return reply['result']
    try:
        rpc('initialize', {'clientInfo': {'name':'shellroster_ps','version':'5.5'}})
        proc.stdin.write(b'{"method":"initialized"}\n')
        proc.stdin.flush()
        yield rpc
    finally:
        with contextlib.suppress(OSError):
            proc.stdin.close()
        for action in (None, proc.terminate, proc.kill):
            if action:
                with contextlib.suppress(OSError):
                    action()
            try:
                proc.wait(timeout=2)
                break
            except subprocess.TimeoutExpired:
                continue
        reader.join(timeout=1)
        if not reader.is_alive():
            proc.stdout.close()


def _hp_id(raw):
    if not isinstance(raw, str) or not _hp_re.fullmatch(r'[0-9a-fA-F-]{32,36}',raw):
        return ''
    try:
        return str(_hp_uuid.UUID(raw))
    except ValueError:
        return ''


def _hp_items(rpc, indexed):
    opts = dict(currentAccountOnly=False, useStateDbOnly=indexed, modelProviders=[],
                sourceKinds=['cli','vscode','appServer','unknown'], archived=False,
                limit=100, sortKey='updated_at')
    seen = set()
    while True:
        page = rpc('thread/list', opts)
        if not isinstance(page.get('data'), list):
            raise RuntimeError('Could not read the conversation list.')
        for row in page['data']:
            if not isinstance(row, dict) or row.get('archived') or row.get('ephemeral') or row.get('attachedToThreadId'):
                continue
            tid = _hp_id(row.get('id'))
            if tid:
                yield tid, row
        cursor = page.get('nextCursor')
        if not cursor:
            return
        if not isinstance(cursor, str) or cursor in seen or len(seen) > 1000:
            raise RuntimeError('Codex returned an invalid page cursor.')
        seen.add(cursor)
        opts['cursor'] = cursor


def read_titles(cli, folder, ids):
    if not ids:
        return {}
    names = {}
    with _hp_rpc(cli, [], folder) as rpc:
        for tid, row in _hp_items(rpc, False):
            name = row.get('name')
            if tid.replace('-', '') in ids and isinstance(name, str) and name.strip() and len(name) <= 1024:
                names[tid] = name
    return names


def apply_titles(cli, main, titles):
    if not titles:
        return
    skipped = 0
    with _hp_rpc(cli, [], main) as rpc:
        rpc('thread/list', dict(currentAccountOnly=False, useStateDbOnly=False, limit=1))
        for key, name in titles.items():
            tid = _hp_id(key)
            if not tid or not isinstance(name, str) or not name.strip() or len(name) > 1024:
                skipped += 1
                continue
            try:
                row = rpc('thread/read',dict(threadId=tid, includeTurns=False)).get('thread') or {}
                if _hp_id(row.get('id')) != tid:
                    skipped += 1
                elif not row.get('name'):
                    rpc('thread/name/set',dict(threadId=tid, name=name))
                elif row['name'] != name:
                    skipped += 1
            except RuntimeError:
                skipped += 1
    if skipped:
        raise RuntimeError(f'Skipped {skipped} conversation titles. Existing titles were preserved.')


def _hp_clean(value):
    value = str(value or '')[:2048]
    if _hp_re.search(r'(?i)(?:\bsk-[\w-]{12,}|\bbearer\s+|\b(?:access[_-]?token|api[_-]?key|token|password|secret|şifre|authorization)\b["\x27\s]*[:=]|private key|\bgh[pousr]_[\w-]{16,}|://[^/\s]+:[^/\s]+@)', value):
        return 'Potentially sensitive content'
    return ' '.join(''.join(ch if _hp_unicode.category(ch)[0] != 'C' else ' ' for ch in value).split())


def _hp_fold(s):
    return s.casefold().replace('\u0307','').replace('ı','i')


def _hp_file(row, main):
    raw = row.get('path')
    if not isinstance(raw, str) or not raw or any(ord(c)<32 for c in raw):
        return None
    file = _hp_path.Path(raw)
    # Do not follow network paths or unexpected links when listing transcripts.
    if os.name == 'nt' and not _hp_re.fullmatch(r'(?:\\\\\?\\)?[A-Za-z]:',file.drive):
        return None
    if not file.is_absolute() or not _hp_re.fullmatch(r'rollout-[\w .:{}+\-]+\.jsonl(?:\.zst)?',file.name):
        return None
    try:
        root = (_hp_path.Path(main)/'sessions').resolve(strict=True)
        base = file.with_suffix('') if file.suffix=='.zst' else file
        for candidate in (base,base.with_suffix('.jsonl.zst')):
            if candidate.is_file() and not candidate.is_symlink():
                actual = candidate.resolve(strict=True)
                if actual.is_relative_to(root):
                    return actual.with_suffix('') if actual.suffix=='.zst' else actual
    except (RuntimeError,OSError,ValueError):
        pass
    return None


def _hp_view(rows):
    if os.name != 'nt' or not sys.stdin.isatty() or not sys.stdout.isatty():
        print('0  New conversation')
        for i,row in enumerate(rows,1):
            print(f'{i}  {row["line"]}')
        while True:
            s = input('Enter a conversation number or press Enter to exit > ').strip()
            if not s:
                return None
            if s.isdecimal() and len(s) < 8 and int(s) <= len(rows):
                return rows[int(s)-1] if int(s) else {}
            print('Enter a valid number.')
    import ctypes
    import msvcrt
    handle = ctypes.c_void_p(msvcrt.get_osfhandle(sys.stdout.fileno()))
    kernel = ctypes.windll.kernel32
    mode = ctypes.c_uint()
    if not kernel.GetConsoleMode(handle, ctypes.byref(mode)) or not kernel.SetConsoleMode(handle, mode.value | 5):
        raise RuntimeError('Could not initialize the console. Try Windows Terminal.')
    term = '\033['
    query, pos = '', 0
    try:
        print(term+'?1049h'+term+'?25l', end='', flush=True)
        while True:
            width, height = shutil.get_terminal_size((80,24))
            if width < 25 or height < 6:
                raise RuntimeError('Enlarge the terminal window to view history.')
            matched = [r for r in rows if _hp_fold(query) in r['key']]
            visible = matched if query else [dict()] + matched
            page = max(1, height-5)
            pos = min(max(pos,0), max(0,len(visible)-1))
            start = pos // page * page
            def fit(s):
                budget = width-2
                for i,ch in enumerate(s):
                    budget -= 2 if _hp_unicode.east_asian_width(ch) in ('W','F') else 1
                    if budget < 1:
                        return s[:i]+'…'
                return s
            contents = [term+'H'+term+'2J'+fit(f'Shared history     {len(matched)} results'), fit('Search  '+query)]
            for i,r in enumerate(visible[start:start+page],start):
                line = fit(('❯ ' if pos==i else '  ') + r.get('line','New conversation'))
                contents.append(term+'7m'+line+term+'0m' if pos==i else line)
            if not visible:
                contents.append('No results')
            contents.extend(['',fit('↑↓ Select   Enter Open   Esc Exit   ←→ Page   Ctrl+U Clear')])
            print('\n'.join(contents), end='', flush=True)
            ch = msvcrt.getwch()
            if ch in ('\0','\xe0'):
                action = msvcrt.getwch()
                pos += {'H':-1,'P':1,'M':page,'K':-page,'I':-page,'Q':page,'G':-pos,'O':len(visible)}.get(action,0)
            elif ch in ('\x1b','\x03'):
                return None
            elif ch in ('\r','\n'):
                if visible:
                    return visible[pos]
            elif ch in ('\x08','\x15'):
                query = query[:-1] if ch=='\x08' else ''
                pos = 0
            elif ch.isprintable() and len(query) < 96:
                query += ch
                pos = 0
    finally:
        print(term+'0m'+term+'?25h'+term+'?1049l',end='',flush=True)
        kernel.SetConsoleMode(handle, mode.value)


def _hp_account(rpc):
    account = rpc('account/read', dict(refreshToken=False)).get('account') or {}
    if account.get('type') != 'chatgpt' or not account.get('email'):
        raise RuntimeError('Could not verify the selected ChatGPT account. Refresh the account list.')
    return account['email']


def choose_history(cli, config, main):
    found = {}
    with _hp_rpc(cli, config) as rpc:
        account = _hp_account(rpc)
        for indexed in (False,True):
            for tid,row in _hp_items(rpc,indexed):
                if tid in found:
                    continue
                file = _hp_file(row,main)
                if not file:
                    continue
                title = _hp_clean(row.get('name') or row.get('preview')) or 'Untitled conversation'
                folder = row.get('cwd') or ''
                if not isinstance(folder,str):
                    continue
                project = _hp_clean(_hp_path.Path(folder).name) or '—'
                try:
                    stamp = int(row.get('updatedAt') or row.get('createdAt') or 0)
                    date = _hp_dt.datetime.fromtimestamp(stamp).strftime('%Y-%m-%d %H:%M') if stamp else '—'
                except (ValueError,TypeError,OverflowError,OSError):
                    stamp,date = 0,'—'
                found[tid] = dict(id=tid, file=file, cwd=folder, stamp=stamp,
                                  line=f'{date}  {project[:28]} · {title[:128]}',
                                  key=_hp_fold(f'{title} {_hp_clean(folder)} {tid}'))
    selected = _hp_view(sorted(found.values(),key=lambda r:r['stamp'],reverse=True))
    if selected is None:
        return None
    with _hp_rpc(cli,config) as rpc:
        if _hp_account(rpc) != account:
            raise RuntimeError('The selected session changed. Reopen the menu.')
        if not selected:
            return []
        tid = selected['id']
        row = rpc('thread/read',dict(threadId=tid, includeTurns=False)).get('thread') or {}
        if (_hp_id(row.get('id')) != tid or row.get('archived') or row.get('ephemeral')
                or _hp_file(row,main) != selected['file'] or row.get('cwd','') != selected['cwd']):
            raise RuntimeError('The conversation changed or is unavailable. Refresh the list.')
    folder = selected['cwd']
    path = _hp_path.Path(folder)
    caution = os.name=='nt' and not _hp_re.fullmatch(r'(?:\\\\\?\\)?[A-Za-z]:',path.drive)
    ok = path.is_absolute() and not any(ord(c)<32 for c in folder)
    if ok and caution:
        ok = input('This project uses a network or special path. Open that folder? [y/N] > ').strip().casefold()=='y'
    if ok and path.is_dir():
        return ['resume', tid, '-C', folder]
    if input('The saved project folder is unavailable. Use the current folder? [y/N] > ').strip().casefold()=='y':
        return ['resume',tid,'-C',os.getcwd()]
    return None

# Local Windows profile management using the Python 3.11+ standard library.
import datetime as dt
import re, shutil, sqlite3, stat, tempfile, time, tomllib
from pathlib import Path

WIN = os.name == 'nt'
HIST = ('sessions','archived_sessions')
BASE = HIST + ('thread-writer-locks','skills','plugins/cache')
NOTES = ('AGENTS.md','AGENTS.override.md')
ALLOW = BASE + NOTES + ('rules',)
DB_RE = re.compile(r'(state|thread_history|goals|memories|queue)_\d+\.sqlite$')
ID_RE = re.compile(r'([a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}|[a-f0-9]{32})\}?\.jsonl(?:\.zst)?$',re.I)
SENSITIVE = re.compile(r'-----BEGIN [ A-Z]*PRIVATE KEY|\b(?:token|api[_-]?key|secret|password|access_token|authorization)\s*["\x27]?\s*[:=]\s*\S|Bearer\s+\S{8,}|\bsk-[\w-]{16,}',re.I)
class Problem(Exception):
    pass
def require(test, reason):
    if not test: raise Problem(reason)

def reparse(p):
    try: meta=p.lstat()
    except FileNotFoundError: return False
    return stat.S_ISLNK(meta.st_mode) or bool(getattr(meta,'st_file_attributes',0)&0x400)

def plain(p, kind='dir', missing=False):
    require(not reparse(p),'Stopped because a path contains an unexpected link.')
    if missing and not p.exists(): return
    require(p.is_dir() if kind=='dir' else p.is_file(), 'Could not verify the file or folder type.')

def safe_mkdir(top, relative):
    plain(top)
    for part in Path(relative).parts:
        require(part not in ('.','..') and not Path(part).anchor,'Invalid folder path.')
        top=top/part
        plain(top,missing=True)
        top.mkdir(mode=0o700,exist_ok=True)
    return top

def plain_file(p):
    plain(p,'file')
    return p

def digest(p):
    with plain_file(p).open('rb') as f:
        return hashlib.file_digest(f,'sha256').digest()

def write_json(p, value):
    plain(p,'file',missing=True)
    fd,swap=tempfile.mkstemp(dir=p.parent)
    try:
        with os.fdopen(fd,'wb') as f:
            f.write(json.dumps(value,ensure_ascii=False,indent=2).encode())
            f.flush()
            os.fsync(f.fileno())
        os.replace(swap,p)
    finally:
        with contextlib.suppress(FileNotFoundError): os.remove(swap)

def same(p,q):
    return p.is_file() and q.is_file() and p.stat().st_size==q.stat().st_size and digest(p)==digest(q)

def verified_copy(p,q):
    require(not reparse(q) and not q.exists(),'A conflicting file already exists. Nothing was overwritten.')
    with plain_file(p).open('rb') as src, q.open('xb') as dst:
        shutil.copyfileobj(src,dst,1024*1024)
    require(same(p,q),'A record changed or its copy could not be verified.')
    shutil.copystat(p,q,follow_symlinks=False)

def cfg(d):
    p=d/'config.toml'
    plain(p,'file',missing=True)
    if not p.exists(): return {}
    require(p.stat().st_size<=8*1024*1024,'The configuration file exceeds 8 MB.')
    try: return tomllib.loads(p.read_text('utf-8-sig'))
    except (ValueError, UnicodeError): raise Problem('Could not parse config.toml. Check its contents.')

def check_folder(d, transfer=False):
    plain(d)
    conf=cfg(d)
    require(not conf.get('sqlite_home'),'Custom sqlite_home paths are unsupported. Use the default database location.')
    if transfer:
        require(conf.get('cli_auth_credentials_store')!='ephemeral','Disable ephemeral credential storage to keep your sign-in between sessions.')
        plain(d/'plugins',missing=True)
    for f in d.iterdir():
        if re.match(r'^(?:state|thread_history|goals|memories|queue)_\d+\.sqlite(?:-(?:shm|wal|journal))?$',f.name):
            plain(f,'file',missing=True)

def walk(p):
    plain(p,missing=True)
    if not p.exists(): return
    for obj in p.iterdir():
        require(not reparse(obj),'History contains an unexpected link.')
        if obj.is_dir(): yield from walk(obj)
        else:
            require(obj.name.casefold() not in ('auth.json','.credentials.json','.env','config.toml'),'Backup stopped because the history folder contains a file that may hold credentials.')
            yield plain_file(obj)

def records(d):
    for section in HIST:
        yield from walk(d/section)

def idle(d):
    locks=d/'thread-writer-locks'
    plain(locks,missing=True)
    for p in locks.glob('*.lock'):
        try:
            with plain_file(p).open('r+b') as fh:
                if WIN:
                    import msvcrt
                    msvcrt.locking(fh.fileno(),msvcrt.LK_NBLCK,1)
                    msvcrt.locking(fh.fileno(),msvcrt.LK_UNLCK,1)
                else:
                    import fcntl
                    fcntl.flock(fh,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except OSError: raise Problem('A conversation is still open. Close it with /exit and try again.')

def backup_db(p,q):
    until=time.monotonic()+90
    def progress(*_):
        require(time.monotonic()<until,'The database is busy. Finish your sessions and try again.')
    with contextlib.closing(sqlite3.connect(plain_file(p).as_uri()+'?mode=ro',uri=True,timeout=3)) as inp, \
         contextlib.closing(sqlite3.connect(q,timeout=4)) as out:
        inp.backup(out,pages=512,progress=progress,sleep=.1)
        require(out.execute('PRAGMA quick_check').fetchall()==[('ok',)],'The SQLite integrity check failed.')

def snapshot(root,folders,linked):
    backups=safe_mkdir(root,'yedekler')
    dest=Path(tempfile.mkdtemp(prefix=dt.datetime.now().strftime('%Y%m%d-%H%M%S-'),dir=backups))
    partial=dest/'EKSIK.txt'
    partial.write_text('This backup may contain private conversations. Keep it confidential.','utf8')
    print('Local backup  ',dest, flush=True)
    n=dbs=0
    for key,d in folders.items():
        if not d.exists(): continue
        check_folder(d)
        out=safe_mkdir(dest,key)
        cnt=db=0
        files=[] if key in linked else list(records(d))
        for name in ['history.jsonl','session_index.jsonl']:
            p=d/name
            plain(p,'file',missing=True)
            if p.is_file(): files.append(p)
        for p in files:
            rel=p.relative_to(d)
            safe_mkdir(out,rel.parent)
            verified_copy(p,out/rel)
            cnt+=1
        for p in d.glob('*.sqlite'):
            if DB_RE.fullmatch(p.name):
                backup_db(p,out/p.name)
                db+=1
        n+=cnt; dbs+=db
        print(f'  {key}    Files  {cnt}    Databases  {db}', flush=True)
    partial.rename(dest/'DOGRULANDI.txt')
    print(f'Verified    Files  {n}    Databases  {dbs}',flush=True)
    return dest

def clean_note(p):
    return (not reparse(p) and p.is_file() and p.stat().st_size<2097152 and
            not SENSITIVE.search(p.read_text('utf8',errors='replace')))

def resources(main,target):
    parts=list(BASE)
    for name in NOTES:
        src=main/name
        if clean_note(src): parts.append(name)
        elif src.exists(): print(name,'was kept separate because it failed a file or privacy check.')
    r=main/'rules'; tr=target/'rules'
    if r.is_dir() and not reparse(r) and not reparse(tr) and (not tr.exists() or tr.is_dir()):
        good=all(f.suffix=='.rules' and clean_note(f) for f in r.iterdir())
        if good and (not tr.exists() or all(clean_note(f) and same(f,r/f.name) for f in tr.iterdir())):
            parts.append('rules')
        else: print('Rules were kept separate because they differ or may contain sensitive data.')
    for r in parts:
        for folder in (main,target):
            plain(folder/r, 'file' if r in NOTES else 'dir', missing=True)
    return parts

def is_link(path,src,r):
    if not path.exists() or not src.exists() or reparse(src): return False
    if r in NOTES:
        return not reparse(path) and path.is_file() and path.samefile(src)
    if not reparse(path) or not path.is_dir(): return False
    if WIN and getattr(path.lstat(),'st_reparse_tag',0)!=stat.IO_REPARSE_TAG_MOUNT_POINT: return False
    return path.resolve(strict=True)==src.resolve(strict=True)

def attach(path,src,r):
    if r in NOTES: os.link(src,path)
    elif WIN:
        import _winapi
        _winapi.CreateJunction(str(src),str(path))
    else: os.symlink(src,path,target_is_directory=True)
    require(is_link(path,src,r),'Could not verify a shared path. The original folders have been preserved.')

def remove_link(p,r):
    if WIN and r not in NOTES: os.rmdir(p)
    else: p.unlink()

def load_state(path,folders):
    plain(path,'file',missing=True)
    main=folders['main']
    if not path.exists(): return {'version':1,'main':str(main),'members':{},'ready':False}
    raw=json.loads(path.read_text('utf8'))
    require(raw['version']==1 and Path(raw['main'])==main and isinstance(raw['members'],dict),'The main profile or its sharing configuration changed.')
    for key,m in raw['members'].items():
        require(key!='main' and key in folders and Path(m['path'])==folders[key],'A profile moved. Restore the original folder and try again.')
        require(re.fullmatch(r'once-[a-f0-9]{24}',m['slot']) and set(BASE)<=m['parts'].keys()<=set(ALLOW),
            'Could not validate the sharing configuration.')
        plain(folders[key]/m['slot'])
        plain(folders[key]/'plugins',missing=True)
        plain(folders[key]/m['slot']/'plugins',missing=True)
    return raw

def validate(state,folders):
    require(state['ready'],'Setup was interrupted. Run codex profiles unshare to restore the original folders.')
    main=folders['main']
    plain(main/'plugins', missing=True)
    for k,ent in state['members'].items():
        for r in ent['parts']:
            if is_link(folders[k]/r,main/r,r): continue
            if r in NOTES:
                plain(folders[k]/r,'file',missing=True)
                print(f'{r} was saved separately. It is no longer shared.')
                continue
            raise Problem(f'The shared link for {r} changed. Keep the original folders and the backup.')

def detach_plan(folders,state):
    main=folders['main']
    actions=[]
    for k,m in state['members'].items():
        d=folders[k]
        for r,had in m['parts'].items():
            p=d/r; src=main/r; old=d/m['slot']/r
            linked=is_link(p,src,r)
            plain(old,'file' if r in NOTES else 'dir',missing=True)
            if not linked and r in NOTES and p.exists() and not reparse(p) and (old.exists() or not had):
                plain(p,'file')
                actions.append((p,src,r,old,False,had))
                continue
            if not linked and (reparse(p) or p.exists()):
                require(had and not old.exists() and not reparse(p),'A shared file changed. It was left untouched.')
                continue
            require(bool(had)==old.exists(),'An original folder moved. Restore stopped.')
            actions.append((p,src,r,old,linked,had))
    return actions

def separate(root,folders,state,path):
    if not path.exists(): print('Profiles are already separate.'); return
    tasks=detach_plan(folders,state)
    state['ready']=False
    write_json(path,state)
    for p,src,r,old,linked,had in tasks:
        if linked:
            require(is_link(p,src,r),'A link changed. The operation stopped.')
            remove_link(p,r)
        elif r in NOTES and p.exists():
            plain(p,'file')
            keep=old.with_name('ayri-'+secrets.token_hex(6)+'-'+old.name)
            p.rename(keep)
            print('Preserved the separately edited instructions at ',keep)
        if had:
            require(not reparse(p) and not p.exists(),'A file is blocking the original folder.')
            old.rename(p)
    path.rename(root/('ayrildi-'+secrets.token_hex(8)+'.json'))
    print('Restored the original folders. Conversations from the shared period remain in the main profile.')

def copies(folders,targets):
    seen={}; names={}; items=[]
    for k in ['main',*targets]:
        d=folders[k]
        for f in records(d):
            rel=f.relative_to(d)
            if k!='main':
                require(re.match(r'^rollout-[-0-9a-zA-Z_+.:{}]+\.jsonl(?:\.zst)?$',f.name) or f.name.startswith('.'),
                        'A session file has an unrecognized name. Existing history was preserved.')
                if f.name.startswith('.'): continue
            name=str(rel).removesuffix('.zst').casefold()
            match=ID_RE.search(f.name)
            uid=match.group(1).replace('-','').lower() if match else ''
            if name in names:
                if k!='main':
                    other=names[name]
                    require(f.name==other.name and same(f,other),'Two records have different contents at the same path. Sharing setup stopped.')
                continue
            if uid:
                require(uid not in seen or seen[uid]==k,'Two paths have the same conversation ID. Both originals were preserved.')
                seen[uid]=k
            names[name]=f
            if k!='main': items.append((k,rel,uid))
    return items

def collect_titles(cli,folders,pending):
    titles={}
    for k in set(k for k,_,_ in pending):
        ids={uid for i,r,uid in pending if k==i and uid and r.parts[0]=='sessions'}
        if ids:
            try: titles.update(read_titles(cli,folders[k],ids))
            except Exception: print('Some titles could not be read. Their original data remains in the profile backup.')
    return titles

def merge(cli,root,folders,state,path,targets,auto=False):
    main=folders['main']
    if not targets:
        print('All existing profiles are already linked.'); return
    require(not reparse(main),'The main profile cannot be a link.')
    if WIN:
        import _winapi
        require(hasattr(_winapi,'CreateJunction'),'This Windows Python build lacks directory junction support.')
    for k in ['main',*targets]:
        check_folder(folders[k],True)
        if k!='main' or not auto: idle(folders[k])
    plan={k:resources(main,folders[k]) for k in targets}
    pending=[] if auto else copies(folders,targets)
    if auto:
        require(len(targets)==1 and state['ready'] and not any(records(folders[targets[0]])),
                'The new account already contains records. Run codex profiles share.')
    else:
        print(f'Profiles to link   {len(targets)}    New session files   {len(pending)}')
        print('Close every Codex session with /exit before continuing. Stay signed in.')
        print('Profiles will share local history, archives, SQLite data, skills, and the plugin cache.')
        print('ShellRoster will apply model and plugin choices from the main profile and share eligible instructions and matching rules.')
        print('Editing or deleting a shared file affects every linked account.')
        print('Sign-ins, MCP connections, project trust, and permissions stay separate by default. New profiles join automatically.')
        print('Resuming a conversation may send previous messages to the selected account.')
        print('Only link accounts authorized to share this data. ShellRoster will create a local backup first.')
        if not confirm('Enable sharing?'): return
        backup=snapshot(root,folders,state['members'])
        for k,rel,uid in pending:
            require(same(folders[k]/rel,backup/k/rel),'A record changed during backup. Sharing setup stopped.')
    titles=collect_titles(cli,folders,pending)
    saved=json.loads(json.dumps(state))
    changed={}; created=[]; journal=False
    try:
        for r in BASE: safe_mkdir(main,r)
        for k in targets:
            d=folders[k]
            safe_mkdir(d,'plugins')
            slot='once-'+secrets.token_hex(12)
            safe_mkdir(d,slot+'/plugins')
            changed[k]={'path':str(d),'slot':slot,'parts':{r:(d/r).exists() for r in plan[k]}}
        state['members'].update(changed)
        state['ready']=False
        write_json(path,state)
        journal=True
        for k,rel,uid in pending:
            q=main/rel
            safe_mkdir(main,rel.parent)
            with tempfile.TemporaryDirectory(dir=main) as private:
                temp=Path(private)/'new'
                verified_copy(backup/k/rel,temp)
                os.link(temp,q)
                created.append((q,backup/k/rel))
        for k,m in changed.items():
            d=folders[k]
            for r,had in m['parts'].items():
                p=d/r
                if had: p.rename(d/m['slot']/r)
                attach(p,main/r,r)
        state['ready']=True
        validate(state,folders)
        write_json(path,state)
    except BaseException:
        if journal:
            try:
                for p,src,r,old,linked,had in reversed(detach_plan(folders,{'members':changed})):
                    if linked and is_link(p,src,r): remove_link(p,r)
                    if had and old.exists() and not p.exists() and not reparse(p): old.rename(p)
                for q,src in created:
                    if not reparse(q) and same(q,src): q.unlink()
                if saved['ready']: write_json(path,saved)
                else: path.unlink()
            except BaseException: print('Setup was interrupted. The original folders are preserved. Run codex profiles unshare to recover.')
        raise
    if titles:
        try: apply_titles(cli,main,titles)
        except Exception: print('Some titles could not be verified. The originals remain in the backup.')
    print('Sharing is active. Run codex to choose an account.')

def confirm(prompt):
    require(sys.stdin.isatty() and sys.stdout.isatty(),'Open an interactive PowerShell tab to confirm this action.')
    if input(prompt+'  [Y] Confirm   [Enter] Cancel   ').strip().lower()=='y': return True
    print('No changes made.')
    return False

def resolve_cli(file):
    p=Path(file)
    require(p.is_absolute() and p.is_file(),'Could not verify the Codex CLI path.')
    if not WIN or p.suffix.lower()=='.exe': return [str(p)]
    # Resolve the underlying npm CLI directly, without invoking a command shell.
    require(p.suffix.lower()=='.cmd','Unsupported CLI launcher.')
    node=p.with_name('node.exe')
    if not node.is_file():
        node=next((Path(entry)/'node.exe' for entry in os.get_exec_path()
            if Path(entry).is_absolute() and (Path(entry)/'node.exe').is_file()),None)
    js=p.parent/'node_modules'/'@openai'/'codex'/'bin'/'codex.js'
    require(node is not None and js.is_file(),'Unrecognized npm launcher. Install codex.exe or use a standard Windows npm installation.')
    return [str(node),str(js)]

def cli_help(cli):
    result=subprocess.run([*cli,'--help'],stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,timeout=20)
    require(not result.returncode and b'--no-daemon' in result.stdout,
        'Update Codex CLI on Windows to use profile sharing.')
    return result.stdout

def to_toml(x,depth=0):
    require(depth<10,'The configuration exceeds the nesting limit.')
    if isinstance(x,dict):
        return '{'+','.join(json.dumps(k,ensure_ascii=False)+'='+to_toml(v,depth+1) for k,v in x.items())+'}'
    if isinstance(x,list): return '['+','.join(to_toml(v,depth+1) for v in x)+']'
    require(isinstance(x,(bool,int,str)),'Unsupported setting type.')
    return json.dumps(x,ensure_ascii=False)

def choices(conf):
    out={}
    for field in ('model','review_model','model_reasoning_effort','plan_mode_reasoning_effort',
              'model_reasoning_summary','model_verbosity','model_auto_compact_token_limit',
              'model_context_window','personality','service_tier'):
        if field in conf and isinstance(conf[field],(int,str)): out[field]=conf[field]
    for key,val in conf.get('plugins',{}).items():
        if re.fullmatch(r'[a-zA-Z0-9._-]+@[a-zA-Z0-9._-]+',key) and isinstance(val,dict) and isinstance(val.get('enabled'),bool):
            out.setdefault('plugins',{})[key]={'enabled':val['enabled']}
    for k in ('animations','show_tooltips','status_line','terminal_title','theme','notification_method'):
        if k in conf.get('tui',{}): out.setdefault('tui',{})[k]=conf['tui'][k]
    return out

def policy(conf):
    # Exclude providers, environment settings, workspace IDs, connections, and hooks.
    v={k:conf[k] for k in ('approval_policy','sandbox_mode','approvals_reviewer') if isinstance(conf.get(k),str)}
    for p,c in conf.get('projects',{}).items():
        if Path(p).is_absolute() and isinstance(c,dict) and c.get('trust_level') in ('trusted','untrusted'):
            v.setdefault('projects',{})[p]={'trust_level':c['trust_level']}
    return v

def pref_sig(conf):
    return hashlib.sha256(json.dumps(policy(conf),sort_keys=True).encode()).hexdigest()

def runtime_config(main, profile, state):
    config={'sqlite_home':str(main)}
    if profile!=main:
        conf=cfg(main)
        added=choices(conf)
        if state.get('policy'):
            if pref_sig(conf)==state['policy']: added.update(policy(conf))
            else: print('Permission settings changed. Previous consent was not applied. Run codex profiles compare to check the differences.')
        for k,v in added.items():
            if k in ('projects','plugins','tui'):
                if k=='plugins':
                    config['plugins']=v
                    continue
                if k=='tui':
                    for key,value in v.items(): config['tui.'+key]=value
                    continue
                # Only apply explicitly approved project trust settings.
                current=Path.cwd()
                relevant={proj:setting for proj,setting in v.items()
                          if current==Path(proj) or Path(proj) in current.parents}
                if relevant: config['projects']=relevant
            else: config[k]=v
        # Avoid loading a user configuration as project settings when launched from the home folder.
        if Path.cwd()==Path.home():
            config.setdefault('projects',{})[str(Path.home())]={'trust_level':'untrusted'}
    overrides=[]
    for k,v in config.items():
        text=to_toml(v)
        require(not SENSITIVE.search(text),'A setting may contain sensitive data. Shared settings were skipped.')
        overrides.extend(['-c',k+'='+text])
    require(len(subprocess.list2cmdline(overrides).encode('utf-16-le'))<53000,'The combined settings exceed the Windows command-line length limit.')
    return overrides

def review(folders,state,task):
    main=folders['main']
    source=cfg(main) if main.is_dir() else {}
    observed=choices(source)
    print('ShellRoster for Codex CLI 5.5   ', 'Sharing enabled' if state['ready'] else 'Separate profiles')
    if state['ready']:
        print('Main folder  ',main)
        print('Permission sharing   '+('off' if not state.get('policy') else
              'approved' if state['policy']==pref_sig(source) else 'settings changed'))
    for i,(k,d) in enumerate(folders.items(),1):
        member=state['members'].get(k)
        label='Main' if k=='main' else 'Shared' if member else 'Separate'
        if not d.exists(): label='Not created yet'
        print(f'Profile {i}   {label}   '+(', '.join(member['parts']) if member else ''))
        if task!='durum' and d.is_dir():
            conf=cfg(d)
            if not member:
                count=sum(1 for f in records(d) if ID_RE.search(f.name))
                print('  Local session files  ',count)
            settings=choices(conf)
            enabled=lambda s:{p for p,v in s.get('plugins',{}).items() if v['enabled']}
            print('  Plugins enabled in profile  ',len(enabled(settings)))
            if k!='main':
                print('  Different model and interface settings  ',sum(settings.get(k)!=v for k,v in observed.items() if k!='plugins'))
                print('  Missing enabled plugin preferences  ',len(enabled(observed)-enabled(settings)))
                print('  Local permissions  ','match' if policy(source)==policy(conf) else 'differ')
                print('  MCP settings  ','match' if source.get('mcp_servers')==conf.get('mcp_servers') else 'differ')
    if state['ready']: print('Shared launches use the main model and plugin preferences. Sign-ins and connections stay with each profile.')

def start_selected(cli,main,folder,state,args):
    info=cli_help(cli)
    check_folder(main,True)
    check_folder(folder,True)
    if os.environ.get('CODEX_ACCESS_TOKEN'): raise Problem('CODEX_ACCESS_TOKEN is set. ShellRoster cannot use the saved profile.')
    config=runtime_config(main,folder,state)
    os.environ['CODEX_HOME']=str(folder)
    os.environ['CODEX_SQLITE_HOME']=str(main)
    if args==['sade']: args=[]
    elif args==['ortak']:
        args=choose_history(cli,config,main)
        if args is None: return 0
    elif args in ([],['resume'],['resume','--all']):
        if b'--remote-auth-token-env' in info:
            result=bridge_run(cli,config,args)
            if result is not None: return result
        print('The shared /resume connection is unavailable. Opening Codex normally. Run codex profiles history for shared history.')
    return subprocess.call([*cli,'--no-daemon',*config,*args])

def main_entry(argv):
    task,app,folder,selected,n,*rest=argv
    n=int(n)
    root=Path(folder)
    require(root.is_absolute() and root==Path.home()/'.codex-hesaplar'/'powershell','Could not verify the menu folder.')
    plain(root.parent); plain(root)
    table=dict(zip(rest[:2*n:2],rest[1:2*n:2]))
    require('main' in table and len(table)==n and selected in table,'The profile list changed.')
    folders={k:Path(table[k]) for k in ['main',*(x for x in table if x!='main')]}
    main=folders['main']
    require(main==Path.home()/'.codex','Sharing and backups require the default Windows CODEX_HOME.')
    require(not os.environ.get('CODEX_SQLITE_HOME'),'CODEX_SQLITE_HOME is set. Use the default database location.')
    if WIN: require(not str(root).startswith('\\\\'),'Sharing requires a local Windows user folder.')
    for k,d in folders.items():
        if k=='second': require(d==Path.home()/'.codex-2','Invalid secondary profile path.')
        elif k!='main':
            require(re.fullmatch(r'p-\d{17}-[a-f0-9]{12}',k) and d==root/'profiles'/k,'Invalid profile path.')
            plain(root/'profiles')
        plain(d,missing=(k=='main'))
    path=root/'ortak-v5.json'
    state=load_state(path,folders)
    if task in ('ayir','uninstall'):
        if not path.exists(): print('Profiles are already separate.'); return 0
        idle(main)
        detach_plan(folders,state)
        prompt=('Restore original folders and uninstall ShellRoster from this host?' if task=='uninstall' else
                'Close all Codex sessions with /exit. Restore the original folders?')
        print('Conversations from the shared period will remain in the main profile.')
        if confirm(prompt):
            idle(main)
            separate(root,folders,state,path)
        return 0
    if path.exists(): validate(state,folders)
    if task in ('tani','fark','durum'): review(folders,state,task)
    elif task=='yedek': snapshot(root,folders,state['members'])
    elif task in ('birlestir','add'):
        require(len(folders)>1 and main.is_dir(),'Sign in to your main Windows account, then add a second account in the menu.')
        cli=resolve_cli(app)
        cli_help(cli)
        targets=[k for k in folders if k!='main' and k not in state['members'] and (task!='add' or k==selected)]
        merge(cli,root,folders,state,path,targets,task=='add')
    elif task=='esitle':
        require(state['ready'],'Run codex profiles share first. Sharing permissions requires separate consent.')
        current=cfg(main)
        if state.get('policy')==pref_sig(current):
            if confirm('Stop sharing permissions and project trust?'):
                state.pop('policy',None); write_json(path,state)
                print('Each profile will use its own permissions.')
        else:
            review(folders,state,'fark')
            pref=policy(current)
            if not pref: print('The main profile has no additional permission preferences.'); return 0
            for k,v in pref.items():
                if k=='projects':
                    for p,t in v.items(): print('  ',_hp_clean(p),' ',t['trust_level'])
                else: print('  ',k,' ',_hp_clean(v))
            print('These choices may change approval requirements and permissions for other profiles during shared launches.')
            print('Profile configuration files stay untouched. Repeat this command to disable these choices.')
            if confirm('Apply the permissions and project trust settings listed above?'):
                state['policy']=pref_sig(current)
                write_json(path,state)
                print('Confirmed the current permission settings.')
    elif task=='run':
        require(state['ready'] and (selected=='main' or selected in state['members']),
           'This profile is not linked yet. Close running sessions, then run codex profiles share.')
        return start_selected(resolve_cli(app),main,folders[selected],state,rest[2*n:])
    else: raise Problem('Unknown operation. Run codex profiles help.')
    return 0

if __name__=='__main__':
    try:
        os.umask(0o077)
        sys.exit(main_entry(sys.argv[1:]))
    except (KeyboardInterrupt,EOFError): sys.exit(130)
    except (Problem,RuntimeError) as e:
        print('ShellRoster  · ',e,file=sys.stderr); sys.exit(1)
    except Exception as e:
        detail='Check the files, free space, links, and permissions.'
        if isinstance(e,sqlite3.Error): detail='Database backup failed. Close running sessions and try again.'
        if isinstance(e,OSError): detail+='   '+str(getattr(e,'winerror',None) or e.errno or '')
        print('ShellRoster  ·  '+type(e).__name__+'   '+detail,file=sys.stderr); sys.exit(1)

'@
}

function Test-CodexSelector {
    # Offline checks use synthetic data only.
    $when = [TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::SpecifyKind([DateTime]'2025-01-01', [DateTimeKind]::Utc), $script:localZone).ToString('dd MMM HH:mm',[Globalization.CultureInfo]::InvariantCulture)
    $example = '{"rateLimits":{"limitId":"codex","primary":null,"secondary":{"usedPercent":25,"windowDurationMins":10080,"resetsAt":1735689600}}}'
    $limits = @(Get-CodexLimits (ConvertFrom-Json -InputObject $example))
    if ($limits.Count -ne 1 -or $limits[0].Left -ne '75%' -or $limits[0].Period -ne 'Weekly' -or $limits[0].Reset -ne $when) {
        throw 'The weekly quota or local time check failed.'
    }
    $multi = '{"rateLimitsByLimitId":{"codex":{"primary":{"usedPercent":100,"windowDurationMins":300},"secondary":{"usedPercent":0,"windowDurationMins":10080}}}}'
    $other = @(Get-CodexLimits (ConvertFrom-Json -InputObject $multi))
    if ($other.Count -ne 2 -or $other[0].Left -ne '100%' -or $other[1].Left -ne '0%') {
        throw 'The multiple quota windows check failed.'
    }
    $demo = @(
        [pscustomobject]@{ Label = 'one@example.com'; Limits = $limits }
        [pscustomobject]@{ Label = 'two@example.com'; Limits = $other }
    )
    foreach ($size in 42, 100) {
        $rows = @(Get-CodexRows $demo $size)
        if ($rows[-3].Index -ne 2 -or $rows[-2].Index -ne 3 -or $rows[-1].Index -ne 4) {
            throw 'The menu layout check failed.'
        }
    }
    $index = 0
    foreach ($expected in 'open','add','swap','refresh','open') {
        $index = Move-CodexCursor $index 2 'DownArrow'
        if ((Get-CodexAction $index 2) -ne $expected) { throw 'The down arrow check failed.' }
    }
    if ((Move-CodexCursor 0 2 'UpArrow') -ne 4 -or (Get-CodexAction 0 0) -ne 'add' -or
        (Move-CodexCursor 0 1 'Enter') -ne -2 -or (Move-CodexCursor 0 1 'Escape') -ne -1) {
        throw 'The keyboard check failed.'
    }
}

if ($Mode -eq 'Remove') {
    Remove-ShellRoster
    return
}
$script:localZone = Get-CodexTimeZone
if ($Mode -eq 'Task') {
    $operation = ([string]$LaunchArgs[0]).ToLowerInvariant().Replace('ş','s').Replace('ı','i')
    if ($operation -eq 'disable') { Set-ShellRosterPicker $true; return }
    if ($operation -eq 'enable') { Set-ShellRosterPicker $false; return }
    if ($operation -eq 'uninstall') { Remove-ShellRoster -Interactive; return }
    if ($operation -eq 'yardim') {
        Write-Host @'
ShellRoster for Codex CLI 5.5   •   Windows PowerShell

  codex                 Choose an account with ↑↓. Press Enter to open or Esc to exit.
  E / S / R             Add account, reorder, or refresh. Press Enter to confirm.
  G + Enter             Open Codex history for all project folders.
  O + Enter             Browse shared conversations when sharing is enabled.
  codex resume --all    Choose a profile, then open history. A thread ID also works.

  codex profiles status          Show the picker, profiles and sharing status.
  codex profiles disable         Skip the automatic picker. Keep sharing links intact.
  codex profiles enable          Restore the picker in all ShellRoster tabs.
  codex profiles uninstall       Restore shared folders and remove this host's loader after confirmation.
  codex profiles diagnose        Count local session files and plugin preferences.
  codex profiles compare         Compare settings with the main profile.
  codex profiles backup          Back up and verify local history and SQLite data.
  codex profiles share           Back up profiles and enable sharing after confirmation.
  codex profiles sync-settings   Review or revoke permission and project trust sharing.
  codex profiles history         Browse shared conversations across projects.
  codex profiles plain           Start Codex without the shared /resume connection.
  codex profiles unshare         Restore profile folders. Shared history stays in the main profile.
  codex profiles help            Show this guide.

Backups, diagnostics, and sharing need Windows Python 3.11 or later.
Use /exit to stay signed in. /logout may affect other tabs using this profile.
The Windows menu leaves WSL and macOS profiles separate.
'@
    } else {
        # Local status and unlinking remain available after the CLI is removed.
        if ($operation -in 'durum','ayir') { $script:cli = '-' }
        else { $script:cli = Resolve-CodexApplication }
        Invoke-CodexTask $operation
    }
    return
}
$script:cli = Resolve-CodexApplication
if ($Mode -eq 'Menu') {
    Start-CodexPicker -LaunchArgs $LaunchArgs
    return
}


Test-CodexSelector
& $script:cli --version
if ($LASTEXITCODE -ne 0) { throw 'Codex CLI could not start. Check the Windows installation.' }
Write-Host 'Quota, local time, and menu checks passed.' -ForegroundColor Green
if ($Mode -eq 'Check') { return }

# Preserve existing user functions and aliases.
$existing = Get-Item -LiteralPath 'Function:\codex' -ErrorAction SilentlyContinue
if ((Get-Alias -Name codex -ErrorAction SilentlyContinue) -or
    ($existing -and $existing.Definition -notmatch 'Codex-Hesap-PS-v1')) {
    throw 'An existing alias or function uses codex. Setup stopped. Run -Mode Menu to open ShellRoster once.'
}
Save-CodexFile -FilePath $script:menuFile -Bytes ([IO.File]::ReadAllBytes($PSCommandPath)) -Backup
Set-CodexProfileEntry $true
Enable-CodexSelector
if ([IO.File]::Exists($script:disabledFile)) {
    Write-Host 'ShellRoster for Codex CLI 5.5 is installed. The automatic picker remains disabled. Run codex profiles enable to restore it.'
} else {
    Write-Host 'ShellRoster for Codex CLI 5.5 is ready. Run codex in this tab or open another PowerShell tab.' -ForegroundColor Green
}
Write-Host ('Profile  ' + $script:profileFile)
Write-Host 'Run codex profiles help for commands. Sharing requires separate confirmation.'
