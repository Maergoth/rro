# Downloaded by the stable Windows launcher. The release convention is
# a published GitHub release containing both Windows ZIPs with SHA-256 digests.
param($PinnedRelease = $null)
$ErrorActionPreference = 'Stop'
$kind = $env:RRO_KIND
$root = Join-Path $env:LOCALAPPDATA "RushRevenue\$kind"
if ($kind -eq 'Client' -and $env:RRO_CLIENT_ROOT) { $root = $env:RRO_CLIENT_ROOT }
# Pointer paths and enumerated children must agree even with a short user
# profile path. Keep the immediate-child and reparse-point checks below.
$root = [IO.Path]::GetFullPath($root)
if ($env:RRO_GUI_LAUNCHER -eq '1') { $ProgressPreference = 'SilentlyContinue' }
$assetName = "RRO-$kind-Windows.zip"
$pointer = Join-Path $root 'current.txt'
$api = 'https://api.github.com/repos/Maergoth/rro/releases?per_page=100'
$fullScan = $env:RRO_FULL_SCAN -eq '1'
$script:pendingPatch = $null

function Test-Install($path) {
    if (!$path -or ![IO.Directory]::Exists($path) -or
        ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint)) { return $false }
    $required = if ($kind -eq 'Client') { @('godot.exe','game\project.godot') } else { @('node.exe','app\index.js') }
    foreach ($name in $required + 'installed.ok') {
        $file = Join-Path $path $name
        if (![IO.File]::Exists($file) -or ([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint)) { return $false }
    }
    return $true
}

function Get-CachedInstall {
    if (Test-Path -LiteralPath $pointer) {
        $name = (Get-Content -LiteralPath $pointer -Raw).Trim()
        if ($name -match '^[a-zA-Z0-9_-]+$') {
            $path = Join-Path $root $name
            if (Test-Install $path) { return $path }
        }
    }
    # The previous launcher already verified this exact release before
    # writing its installed marker. Preserve it on the first upgrade.
    $initial = Join-Path $root $env:RRO_INITIAL_TAG
    if (Test-Install $initial) { return $initial }
    return $null
}

function Get-InstallEntries([string]$path) {
    foreach ($file in [IO.Directory]::EnumerateFileSystemEntries($path,'*','AllDirectories')) {
        $file.Substring($path.Length + 1)
    }
}

function Test-RetiredBuild([IO.DirectoryInfo]$candidate, [string]$active, [string[]]$running) {
    # The install location can be a user-selected, shared folder. Only the
    # launcher's own marked children may ever be removed.
    $path = $candidate.FullName
    if ($candidate.Parent.FullName -ne $root.TrimEnd('\') -or $path -eq $active) { return $false }
    if ($candidate.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }
    $interrupted = $candidate.Name -match '^\.install-[0-9a-f]{32}$'
    if ($interrupted) {
        $marker = [IO.FileInfo]::new((Join-Path $path 'pending.rro'))
        if (!$marker.Exists -or ($marker.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            $marker.Length -gt 100 -or [IO.File]::ReadAllText($marker.FullName) -cne "$kind/$($candidate.Name)") { return $false }
    } elseif ($candidate.Name -notmatch '^(build-\d+-[a-f0-9]{16}|playtest-\d+-\d+(-\d+)?)$' -or !(Test-Install $path)) { return $false }
    foreach ($exe in $running) {
        # Process paths can still contain an 8.3 profile alias or dot segment.
        # Match the same full-path spelling used for the root and candidate.
        if ($exe -and [IO.Path]::GetFullPath($exe).StartsWith($path+'\',[StringComparison]::OrdinalIgnoreCase)) { return $false }
    }
    $directories = if ($kind -eq 'Client') {
        @('game','rtx-game','rtx-engine')
    } else {
        @('app','packages','node_modules','run','logs')
    }
    $files = if ($kind -eq 'Client') {
        @('godot.exe','client-launch.log','godot.windows.editor.x86_64.exe')
    } else {
        @('node.exe','package.json','config.json')
    }
    $directories += 'licenses'
    $files += @('installed.ok','THIRD_PARTY_NOTICES.md','sbom.cdx.json')
    # New markers list the files extracted from the verified archive. Older
    # empty markers can only identify nested content shared by the new build.
    $inventory = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    if ($interrupted) {
        # A killed process can leave an uncommitted download. Only allow our
        # staging files and paths recognized by the now working package.
        $files += @('pending.rro','download.zip','update.index.gz','update.part')
        $inventoryPath = Join-Path $active 'installed.ok'
    } else { $inventoryPath = Join-Path $path 'installed.ok' }
    foreach ($entry in [IO.File]::ReadLines($inventoryPath)) { [void]$inventory.Add($entry) }
    if ($inventory.Contains('rro-release.json')) { $files += 'rro-release.json' }
    $scan = New-Object 'System.Collections.Generic.Stack[IO.DirectoryInfo]'
    $scan.Push($candidate)
    while ($scan.Count) {
        $folder = $scan.Pop()
        foreach ($item in $folder.EnumerateFileSystemInfos()) {
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
                $item.Name -match '^(world|saves?|userdata|user_data|display\.cfg|settings\.json)$|\.(sqlite3?|db|sav)(-.+)?$') { return $false }
            $directory = $item -is [IO.DirectoryInfo]
            $relative = $item.FullName.Substring($path.Length + 1)
            if ($folder.FullName -eq $path) {
                # Empty legacy markers have no list of packaged files. Recognize
                # only the two-field release stamp, never arbitrary user JSON.
                if (!$inventory.Count -and !$directory -and $item.Name -eq 'rro-release.json') {
                    if ($item.Length -gt 512 -or ![IO.File]::Exists("$active\rro-release.json")) { return $false }
                    try { $stamp = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($item.FullName)) }
                    catch { return $false }
                    if (@($stamp.PSObject.Properties).Count -ne 2 -or $stamp.tag -notmatch '^playtest-\d+-\d+$' -or
                        $stamp.version -notmatch '^\d+\.\d+\.\d+(-[a-z0-9.-]+)?\+build\.\d+\.\d+$') { return $false }
                    continue
                }
                if (($directory -and $item.Name -notin $directories) -or (!$directory -and $item.Name -notin $files)) { return $false }
            } elseif ($relative -like 'logs\*') {
                if ($directory -or $item.Name -notmatch '^server(\.log|-(hitches|capacity)\.jsonl(\.1)?)$') { return $false }
            } elseif ($relative -like 'run\*') {
                if ($directory -or $item.Name -notin @('rro-server.pid','rro-control.token')) { return $false }
            } elseif (!$directory -and $relative -eq 'rtx-game\shared-assets.ready') {
                continue
            } else {
                # The NVIDIA runtime hydrates a second copy of the shared assets.
                $shared = $relative -replace '^rtx-game\\(assets|scripts|runtime3d)(\\|$)','game\$1$2'
                if ($inventory.Count) {
                    if (!$inventory.Contains($relative) -and !$inventory.Contains($shared)) { return $false }
                } else {
                    # An empty legacy marker needs the same type of entry in the
                    # active build. Avoid a PowerShell provider call per asset.
                    $peer = [IO.Path]::Combine($active,$relative)
                    $alias = [IO.Path]::Combine($active,$shared)
                    if ($directory) {
                        if (![IO.Directory]::Exists($peer) -and ![IO.Directory]::Exists($alias)) { return $false }
                    } elseif (![IO.File]::Exists($peer) -and ![IO.File]::Exists($alias)) { return $false }
                }
            }
            if ($directory) { $scan.Push($item) }
        }
    }
    # Also catches an executable held open by a different Windows session.
    foreach ($name in @('godot.exe','godot.windows.editor.x86_64.exe','rtx-engine\godot.windows.editor.x86_64.exe','node.exe')) {
        $exe = Join-Path $path $name
        if ([IO.File]::Exists($exe)) { [IO.File]::Open($exe,'Open','ReadWrite','None').Dispose() }
    }
    return $true
}

function Save-RetiredLogs([IO.DirectoryInfo]$candidate) {
    $logs = Join-Path $candidate.FullName 'logs'
    if (![IO.Directory]::Exists($logs)) { return }
    $history = [IO.Directory]::CreateDirectory((Join-Path $root 'log-history'))
    if ($history.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked log history.' }
    $archive = Join-Path $history.FullName $candidate.Name
    if (Test-Path -LiteralPath $archive) { $archive += '-' + [Guid]::NewGuid().ToString('N') }
    # A same-volume rename keeps the logs together even if interrupted. If
    # moving fails, leave the entire build in place for the next startup.
    [IO.Directory]::Move($logs,$archive)
    Write-Host "Saved previous server logs in $archive."
}

function Remove-RetiredBuilds($active, $lastAttempt) {
    $retry = $false
    try {
        $base = Get-Item -LiteralPath $root
        $active = (Get-Item -LiteralPath $active).FullName
        if (($base.Attributes -band [IO.FileAttributes]::ReparsePoint) -or !(Test-Install $active) -or
            (Get-CachedInstall) -ne $active -or [IO.Path]::GetDirectoryName($active) -ne $base.FullName) { return }
        $running = @(Get-Process -Name 'godot','godot.windows.editor.x86_64','node' -ErrorAction SilentlyContinue | ForEach-Object { $_.Path })
        foreach ($candidate in $base.GetDirectories()) {
            try {
                if (!(Test-RetiredBuild $candidate $active $running)) {
                    if ($candidate.FullName -ne $active -and $candidate.Name -like 'build-*') {
                        Write-Verbose "Kept $($candidate.Name) after checking process paths and package contents."
                    }
                    continue
                }
                $target = (Resolve-Path -LiteralPath $candidate.FullName).ProviderPath
                if ($target -ne $candidate.FullName -or [IO.Path]::GetDirectoryName($target) -ne $base.FullName -or $target -eq $active) { continue }
                if ($kind -eq 'Server') { Save-RetiredLogs $candidate }
                Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop
                Write-Host "Retired previous $kind version $($candidate.Name)."
            } catch {
                $reason = $_.Exception.GetBaseException()
                if (!$lastAttempt -and ($reason -is [IO.IOException] -or $reason -is [UnauthorizedAccessException])) {
                    $retry = $true
                    Write-Verbose "Retrying $($candidate.Name) after $($reason.Message)"
                } else {
                    Write-Warning "Skipping $($candidate.Name). $($reason.Message) Will retry on a later launch."
                }
            }
        }
    } catch {
        if (!$lastAttempt) { return $true }
        Write-Warning "Old version cleanup deferred until next launch. $($_.Exception.Message)"
    }
    return $retry
}

function Confirm-Install($active) {
    if ($script:pendingPatch) {
        $patch = $script:pendingPatch
        [IO.File]::Move("$patch\patch.json","$patch\applied.json")
        $script:pendingPatch = $null
        try { Remove-Patch $patch } catch { Write-Warning 'Patch cleanup deferred until next launch.' }
    }
    $script:booted = $true
    # A just-exited process or file scanner can briefly hold an executable
    # or log open. Revalidate the pointer, process list and entire inventory
    # each time. A running game or unrecognized file never qualifies.
    foreach ($delay in @(0,150,350,750)) {
        if ($delay) { Start-Sleep -Milliseconds $delay }
        if (!(Remove-RetiredBuilds $active ($delay -eq 750))) { break }
    }
}

function Get-LatestAsset($releaseInfo = $PinnedRelease) {
    $releases = if ($releaseInfo) { @($releaseInfo) } else { Invoke-RestMethod -Uri $api -TimeoutSec 15 -Headers @{
        Accept = 'application/vnd.github+json'
        'User-Agent' = 'RRO-Windows-Launcher'
    } }
    foreach ($release in ($releases | Where-Object { !$_.draft -and $_.published_at } | Sort-Object published_at -Descending)) {
        $ready = @($release.assets | Where-Object {
            $_.state -eq 'uploaded' -and $_.digest -match '^sha256:[0-9a-f]{64}$'
        })
        if (!($ready.name -contains 'RRO-Client-Windows.zip') -or !($ready.name -contains 'RRO-Server-Windows.zip')) { continue }
        $asset = $ready | Where-Object name -eq $assetName | Select-Object -First 1
        $uri = [Uri]$asset.browser_download_url
        if ($uri.Scheme -ne 'https' -or $uri.Host -ne 'github.com' -or !$uri.AbsolutePath.StartsWith('/Maergoth/rro/releases/download/')) { continue }
        $index = $ready | Where-Object name -eq "RRO-$kind-Windows.index.gz" | Select-Object -First 1
        if ($index) {
            if ($index.browser_download_url -cne ($asset.browser_download_url -creplace '\.zip$','.index.gz')) {
                throw 'The update index belongs to another release.'
            }
            $asset | Add-Member -NotePropertyName RroIndex -NotePropertyValue $index -Force
        }
        return $asset
    }
    throw 'GitHub has no complete Windows playtest release.'
}

function Read-UpdateIndex($asset,$digest,$file) {
    $expected = $asset.RroIndex.digest.Substring(7)
    if (![IO.File]::Exists($file) -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $expected) {
        Invoke-WebRequest -UseBasicParsing -Uri $asset.RroIndex.browser_download_url -OutFile $file -TimeoutSec 60
        if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $expected) {
            throw 'The file index failed its SHA-256 check.'
        }
    }
    $stream = [IO.File]::OpenRead($file)
    try {
        $gzip = [IO.Compression.GZipStream]::new($stream,[IO.Compression.CompressionMode]::Decompress)
        $reader = [IO.StreamReader]::new($gzip)
        try { $index = ConvertFrom-Json -InputObject $reader.ReadToEnd() } finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
    if ($index.format -ne 1 -or $index.digest -ne $digest -or $index.length -ne $asset.size -or !$index.files.Count) {
        throw 'The file index does not match the selected ZIP.'
    }
    return ,$index.files
}

function Read-PackageRange([ref]$url,[long]$first,[long]$last,[long]$length,$stream) {
    $request = [Net.HttpWebRequest]::Create($url.Value)
    $request.UserAgent = 'RRO-Windows-Launcher'
    $request.Timeout = 30000
    $request.ReadWriteTimeout = 60000
    $request.AddRange($first,$last)
    $response = $request.GetResponse()
    try {
        if ([int]$response.StatusCode -ne 206 -or $response.Headers['Content-Range'] -ne "bytes $first-$last/$length") {
            throw 'Expected a partial ZIP download. Check your connection and retry.'
        }
        # Reuse the short-lived asset URL for this update only.
        $url.Value = $response.ResponseUri.AbsoluteUri
        $response.GetResponseStream().CopyTo($stream)
    } finally { $response.Dispose() }
}

function Test-PackageHash($path,$hash,$entry) {
    $inputFile = [IO.File]::OpenRead($path)
    try {
        return $inputFile.Length -eq $entry.size -and
            [BitConverter]::ToString($hash.ComputeHash($inputFile)).Replace('-','') -eq $entry.sha
    } finally { $inputFile.Dispose() }
}

# The two release indexes are authenticated by the asset digests in GitHub's
# release feed. Comparing them works even if the user missed several updates.
# Never use the writable local file list as a source of trusted hashes.
function Get-IndexMap($asset,$file) {
    $entries = Read-UpdateIndex $asset $asset.digest.Substring(7) $file
    $map = @{}
    $last = -1L
    foreach ($entry in $entries) {
        $name = [string]$entry.path
        if (!$name -or $name -match '[:\\\x00]|(^|/)(\.{1,2}|)(/|$)|[. ](/|$)' -or
            $map.ContainsKey($name) -or $name -match '^(update\.part|installed\.ok|update\.index\.gz|pending\.rro|patch\.json|applied\.json)$' -or
            $entry.sha -notmatch '^[a-f0-9]{64}$' -or $entry.method -notin @(0,8) -or
            $entry.offset -le $last -or $entry.compressed -lt 0 -or $entry.size -lt 0 -or
            $entry.offset + $entry.compressed -gt $asset.size) { throw 'Invalid package index entry.' }
        $last = [long]$entry.offset + $entry.compressed - 1
        $map.Add($name,$entry)
    }
    return $map
}

function Get-PatchFile($directory,$name) {
    # Only called on the paths being changed, or during an explicit repair.
    if (!$name -or $name -match '[:\\\x00]|(^|/)(\.{1,2}|)(/|$)|[. ](/|$)' -or
        $name -match '(^|/)(world|userdata|user_data|saves?)(/|$)|\.(db|sav|sqlite3?)(-.+)?$') {
        throw "Invalid patch path: $name"
    }
    $item = [IO.FileInfo]::new([IO.Path]::Combine($directory,$name))
    if (!$item.FullName.StartsWith($directory+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Invalid patch location.' }
    for ($dir=$item.Directory; $dir; $dir=$dir.Parent) {
        if ($dir.Attributes -ne -1 -and ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Cannot patch through a linked folder: $name"
        }
        if ($dir.FullName -eq $directory) { break }
    }
    if (!$dir -or ($item.Attributes -ne -1 -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
        throw "Cannot patch a linked file: $name"
    }
    return $item
}

# A staged package is separate from the current installation. Downloads and
# digest checks finish before the first rename. On the fast path only the
# files being replaced or retired need a rollback copy.
function Test-PatchFolder($stage) {
    $folder = [IO.DirectoryInfo]::new($stage)
    if ($folder.Parent.FullName -ne $root.TrimEnd('\') -or $folder.Name -notmatch '^\.install-[a-f0-9]{32}$' -or
        !$folder.Exists -or ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
    $marker = [IO.FileInfo]::new("$stage\pending.rro")
    return $marker.Exists -and !($marker.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
        $marker.Length -le 100 -and [IO.File]::ReadAllText($marker.FullName) -ceq "$kind/$($folder.Name)"
}

function Remove-Patch($stage) {
    if (!(Test-PatchFolder $stage)) { throw 'Unrecognized update folder.' }
    $target = (Resolve-Path -LiteralPath $stage).ProviderPath
    if ($target -ne $stage -or [IO.Path]::GetDirectoryName($target) -ne $root.TrimEnd('\')) { throw 'Invalid update folder.' }
    # A previous launch may have been killed during download or cleanup.
    # Never retire a linked directory or anything outside the patch inventory.
    $owned = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($file in 'pending.rro','update.index.gz','previous.gz','patch.tmp','applied.json','delta.list','new\update.part') {
        [void]$owned.Add($file)
    }
    $list = Get-PatchFile $stage 'delta.list'
    if ($list.Exists) {
        foreach ($name in [IO.File]::ReadLines($list.FullName)) {
            $relative = $name.Replace('/','\')
            [void]$owned.Add("old\$relative")
            [void]$owned.Add("new\$relative")
        }
    }
    $scan = [Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    $scan.Push([IO.DirectoryInfo]::new($stage))
    while ($scan.Count) {
        foreach ($item in $scan.Pop().EnumerateFileSystemInfos()) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return }
            if ($item -is [IO.DirectoryInfo]) { $scan.Push($item); continue }
            if (!$owned.Contains($item.FullName.Substring($stage.Length+1))) { return }
        }
    }
    Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop
}

function Undo-Patch($stage) {
    if (!(Test-PatchFolder $stage)) { throw 'Unrecognized rollback folder.' }
    $journal = Get-PatchFile $stage 'patch.json'
    $plan = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($journal.FullName))
    if ($plan.before -notmatch '^build-\d+-[a-f0-9]{16}$' -or $plan.after -notmatch '^build-\d+-[a-f0-9]{16}$') {
        throw 'Unknown patch target. The recovery files have been preserved.'
    }
    $active = Join-Path $root $plan.before
    $next = Join-Path $root $plan.after
    if (![IO.Directory]::Exists($active)) {
        if (!(Test-Install $next)) { throw 'Unable to locate the interrupted installation.' }
        [IO.Directory]::Move($next,$active)
    }
    foreach ($change in $plan.files) {
        $dst = Get-PatchFile $active $change.path
        $old = Get-PatchFile $stage ("old/"+$change.path)
        $new = Get-PatchFile $stage ("new/"+$change.path)
        if ($old.Exists -or (!$change.existed -and !$new.Exists)) {
            if ($dst.Exists) {
                [void][IO.Directory]::CreateDirectory($new.DirectoryName)
                [IO.File]::Move($dst.FullName,$new.FullName)
            }
            if ($old.Exists) { [IO.File]::Move($old.FullName,$dst.FullName) }
        }
    }
    Set-Content -LiteralPath $pointer -Value $plan.before -Encoding ASCII
    [IO.File]::Move($journal.FullName,"$stage\applied.json")
    $script:pendingPatch = $null
    Remove-Patch $stage
}

function Restore-InterruptedPatch {
    foreach ($stage in [IO.Directory]::EnumerateDirectories($root,'.install-*')) {
        if (!(Test-PatchFolder $stage)) { continue }
        if ([IO.File]::Exists("$stage\patch.json")) {
            Write-Host 'Restoring the previous build after an interrupted patch...'
            Undo-Patch $stage
        } elseif ([IO.File]::Exists("$stage\applied.json") -or [IO.File]::Exists("$stage\delta.list")) {
            try { Remove-Patch $stage } catch { Write-Warning 'Previous patch cleanup deferred.' }
        }
    }
}

function Set-PatchFiles($stage,$cached,$path,$changes,$old,$copies) {
    $files = [Collections.Generic.List[object]]::new()
    foreach ($name in $changes.Keys) {
        $dst = Get-PatchFile $cached $name
        if (!$dst.Exists -and !$changes[$name]) { continue }
        if ($dst.Exists -and $name -ne 'installed.ok' -and !$old.ContainsKey($name) -and
            !($copies -and $name -match '^rtx-game/(assets|runtime3d|scripts)/' -and $old.ContainsKey($name.Substring(4)))) {
            throw "A personal file occupies a new game path: $name"
        }
        $files.Add(@{path=$name;existed=$dst.Exists;write=$changes[$name]})
    }
    if (!$files.Count) { return }
    $before = [IO.Path]::GetFileName($cached)
    $after = [IO.Path]::GetFileName($path)
    if ($before -notmatch '^build-\d+-[a-f0-9]{16}$' -or $after -notmatch '^build-\d+-[a-f0-9]{16}$') { throw 'Unexpected patch target.' }
    $plan = ConvertTo-Json -InputObject @{before=$before;after=$after;files=$files.ToArray()} -Depth 4 -Compress
    [IO.File]::WriteAllText("$stage\patch.tmp",$plan)
    [IO.File]::Move("$stage\patch.tmp","$stage\patch.json")
    $script:pendingPatch = $stage
    Write-Host "Applying $($files.Count) changes..."
    foreach ($file in $files) {
        $name = $file.path
        $dest = [IO.Path]::Combine($cached,$name)
        if ($file.existed) {
            $backup = [IO.Path]::Combine("$stage\old",$name)
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($backup))
            [IO.File]::Move($dest,$backup)
        }
        if ($file.write) {
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::Move([IO.Path]::Combine("$stage\new",$name),$dest)
        }
    }
    if (!(Test-Install $cached)) { throw 'Missing required files after update.' }
    if ($cached -ne $path) { [IO.Directory]::Move($cached,$path) }
}

function Install-IndexDelta($asset,$previous,$cached,$path,$stage) {
    if ($cached -ne $path -and (Test-Path -LiteralPath $path)) { throw 'Update destination already exists.' }
    foreach ($exe in @('godot.exe','rtx-engine/godot.windows.editor.x86_64.exe','node.exe')) {
        $file = Get-PatchFile $cached $exe
        if ($file.Exists) { [IO.File]::Open($file.FullName,'Open','Read','None').Dispose() }
    }
    if ($fullScan) { Write-Host 'Full file scan in progress...' }
    else { Write-Host 'Comparing release indexes...' }
    $cache = [IO.Directory]::CreateDirectory((Join-Path $root 'launcher-cache'))
    if ($cache.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked index cache.' }
    $indexFile = (Get-PatchFile $cache.FullName "$kind.index.gz").FullName
    $new = Get-IndexMap $asset "$stage\update.index.gz"
    $old = $new
    if ($cached -ne $path) {
        if ([IO.File]::Exists($indexFile)) { [IO.File]::Copy($indexFile,"$stage\previous.gz") }
        $old = Get-IndexMap $previous "$stage\previous.gz"
    }
    $changes = @{}
    $mirrors = @{}
    $copies = $kind -eq 'Client' -and (Get-PatchFile $cached 'rtx-game/shared-assets.ready').Exists
    $needed = [Collections.Generic.List[object]]::new()
    $inventory = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $hash = [Security.Cryptography.SHA256]::Create()
    $target = [IO.Directory]::CreateDirectory("$stage\new").FullName
    try {
        foreach ($entry in $new.Values) {
            $name = $entry.path
            $rel = $name.Replace('/','\')
            [void]$inventory.Add($rel)
            $dir = [IO.Path]::GetDirectoryName($rel)
            while ($dir -and $inventory.Add($dir)) { $dir = [IO.Path]::GetDirectoryName($dir) }
            $prior = $old[$name]
            $same = $prior -and $prior.sha -eq $entry.sha
            if ($fullScan) {
                $file = Get-PatchFile $cached $name
                $same = $file.Exists -and (Test-PackageHash $file.FullName $hash $entry)
            }
            if (!$same) {
                $changes[$name] = $true
                $needed.Add($entry)
            }
            if ($copies -and $name -match '^game/(assets|runtime3d|scripts)/') {
                $alias = 'rtx-'+$name
                if (!$new.ContainsKey($alias)) {
                    $refresh = !$same -or $old.ContainsKey($alias)
                    if ($fullScan -and !$refresh) {
                        $file = Get-PatchFile $cached $alias
                        $refresh = !$file.Exists -or !(Test-PackageHash $file.FullName $hash $entry)
                    }
                    if ($refresh) { $mirrors[$alias] = $name }
                }
            }
        }
        foreach ($name in $old.Keys) {
            if ($new.ContainsKey($name)) { continue }
            $changes[$name] = $false
            if ($copies -and $name -match '^game/(assets|runtime3d|scripts)/' -and !$new.ContainsKey('rtx-'+$name)) {
                $changes['rtx-'+$name] = $false
            }
        }
        if ($cached -ne $path) { $changes['installed.ok'] = $true }
        foreach ($alias in $mirrors.Keys) { $changes[$alias] = $true }
        [IO.File]::WriteAllLines("$stage\delta.list",[string[]]$changes.Keys)
        if ($needed.Count) {
            Install-ChangedFiles $asset $target ($needed | Sort-Object offset)
        }
        foreach ($alias in $mirrors.Keys) {
            $name = $mirrors[$alias]
            $src = if ($changes[$name]) { $target } else { $cached }
            $dest = Get-PatchFile $target $alias
            [void][IO.Directory]::CreateDirectory($dest.DirectoryName)
            [IO.File]::Copy((Get-PatchFile $src $name).FullName,$dest.FullName)
            if (!(Test-PackageHash $dest.FullName $hash $new[$name])) { throw "Shared asset mismatch: $alias" }
        }
        if ($cached -ne $path) {
            [IO.File]::WriteAllLines("$target\installed.ok",[string[]]$inventory)
        }
        Set-PatchFiles $stage $cached $path $changes $old $copies
        try {
            # Never write through a hard link. A cache miss costs one small index request.
            [IO.File]::Delete($indexFile)
            [IO.File]::Move("$stage\update.index.gz",$indexFile)
        } catch { Write-Verbose 'Index will be fetched on the next patch.' }
    } finally { $hash.Dispose() }
}

function Install-ChangedFiles($asset,$stage,$entries,$cached=$null) {
    $hash = [Security.Cryptography.SHA256]::Create()
    $ranges = [Collections.Generic.List[object]]::new()
    $range = $null
    $changed = 0
    $directories = @{}
    $checked = 0
    try {
        foreach ($entry in $entries) {
            if (++$checked % 1000 -eq 0) { Write-Host "Checking installed files... $checked of $($entries.Count)" }
            $name = [string]$entry.path
            $last = [long]$entry.offset + $entry.compressed - 1
            $target = [IO.Path]::GetFullPath([IO.Path]::Combine($stage,$name))
            if (!$target.StartsWith($stage+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Invalid staging path.' }
            $parent = [IO.Path]::GetDirectoryName($target)
            if ($cached) { $source = [IO.FileInfo]::new([IO.Path]::Combine($cached,$name)) }
            if (!$directories.ContainsKey($parent)) {
                [void][IO.Directory]::CreateDirectory($parent)
                $directories[$parent] = $true
                for ($dir = $source.Directory; $cached -and $dir -and $dir.FullName -ne $cached; $dir = $dir.Parent) {
                    if (!$dir.Exists -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                        $directories[$parent] = $false
                        break
                    }
                }
            }
            if ($cached -and $directories[$parent] -and $source.Exists -and $source.Length -eq $entry.size -and !($source.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                # Hash the staged bytes. A mod, corrupt file or concurrent edit
                # cannot leak into the verified build, even at the same size.
                [IO.File]::Copy($source.FullName,$target)
                [IO.File]::SetAttributes($target,[IO.FileAttributes]::Normal)
                if (Test-PackageHash $target $hash $entry) { continue }
                [IO.File]::Delete($target)
            }
            if ($entry.size -eq 0) {
                [IO.File]::Create($target).Dispose()
                if (!(Test-PackageHash $target $hash $entry)) { throw 'Invalid empty file.' }
                continue
            }
            # Merge nearby ZIP entries so a script update needs a handful
            # of requests instead of a request per modified file.
            if (!$range -or $entry.offset - $range.last -gt 16384 -or $last - $range.first -gt 8MB) {
                $range = @{first=$entry.offset; last=$last; files=[Collections.Generic.List[object]]::new()}
                $ranges.Add($range)
            }
            $range.last = $last
            $range.files.Add($entry)
            $changed++
        }
        $bytes = 0L
        foreach ($range in $ranges) { $bytes += $range.last - $range.first + 1 }
        Write-Verbose "Updating $changed files ($bytes bytes in $($ranges.Count) requests)."
        $size = if ($bytes -lt 1MB) { "$([Math]::Ceiling($bytes / 1KB)) KB" } else { '{0:N1} MB' -f ($bytes / 1MB) }
        Write-Host "Downloading $size for $changed changed files..."
        $url = $asset.browser_download_url
        foreach ($range in $ranges) {
            $part = [IO.FileStream]::new((Join-Path $stage 'update.part'),[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,
                [IO.FileShare]::None,65536,[IO.FileOptions]::DeleteOnClose)
            try {
                Read-PackageRange ([ref]$url) $range.first $range.last $asset.size $part
                if ($part.Length -ne $range.last - $range.first + 1) { throw 'Incomplete ZIP range.' }
                foreach ($entry in $range.files) {
                    $part.Position = $entry.offset - $range.first
                    $target = [IO.Path]::Combine($stage,$entry.path)
                    $out = [IO.File]::Create($target)
                    try {
                        if ($entry.method -eq 8) {
                            $raw = [IO.Compression.DeflateStream]::new($part,[IO.Compression.CompressionMode]::Decompress,$true)
                            try { $raw.CopyTo($out) } finally { $raw.Dispose() }
                        } else {
                            $remaining = $entry.compressed
                            $buffer = [byte[]]::new(65536)
                            while ($remaining -gt 0) {
                                $read = $part.Read($buffer,0,[Math]::Min([long]$remaining,65536L))
                                if (!$read) { throw 'Incomplete stored ZIP entry.' }
                                $out.Write($buffer,0,$read)
                                $remaining -= $read
                            }
                        }
                    } finally { $out.Dispose() }
                    if (!(Test-PackageHash $target $hash $entry)) { throw "Update verification failed for $($entry.path)." }
                }
            } finally { $part.Dispose() }
        }
    } finally { $hash.Dispose() }
}

function Install-Package($asset,$digest,$path,$cached,$previous=$null) {
    # Extract into a private staging folder. Never adopt an unmarked or
    # interrupted installation's files as part of a verified package.
    if ($path -ne $cached -and (Test-Path -LiteralPath $path)) { throw "Unrecognized install folder: $path" }
    $temporary = Join-Path $root ('.install-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temporary | Out-Null
    try {
        $pending = Join-Path $temporary 'pending.rro'
        [IO.File]::WriteAllText($pending,"$kind/$([IO.Path]::GetFileName($temporary))")
        if ($previous) {
            Install-IndexDelta $asset $previous $cached $path $temporary
            return
        } elseif ($cached -and $asset.RroIndex) {
            Write-Host 'Checking installed files for an older release...'
            $map = Get-IndexMap $asset "$temporary\update.index.gz"
            [IO.File]::Delete("$temporary\update.index.gz")
            Install-ChangedFiles $asset $temporary ($map.Values | Sort-Object offset) $cached
        } else {
            $zip = Join-Path $temporary 'download.zip'
            Write-Host 'Downloading the latest Rush and Revenue Online build...'
            Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile $zip -TimeoutSec 1800
            if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $digest) { throw 'Downloaded update failed its SHA-256 check.' }
            Write-Host 'Installing update...'
            & tar.exe -xf $zip -C $temporary
            if ($LASTEXITCODE) { throw 'Could not extract the update.' }
            Remove-Item -LiteralPath $zip
        }
        [IO.File]::Delete($pending)
        $entries = [string[]](Get-InstallEntries $temporary)
        [IO.File]::WriteAllLines((Join-Path $temporary 'installed.ok'),$entries)
        if (!(Test-Install $temporary)) { throw 'The update is missing required game files.' }
        [IO.Directory]::Move($temporary,$path)
    } finally {
        if ($temporary -ne $script:pendingPatch -and [IO.Directory]::Exists($temporary)) {
            $stage = Get-Item -LiteralPath $temporary
            if ($stage.FullName -eq $temporary -and $stage.Parent.FullName -eq $root.TrimEnd('\') -and
                !($stage.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                Remove-Item -LiteralPath $stage.FullName -Recurse -Force
            }
        }
    }
}

function Install-Latest {
    if (!$script:pendingPatch) { Restore-InterruptedPatch }
    $cached = Get-CachedInstall
    $script:previousBuild = $cached
    $script:booted = $false
    try {
        Write-Host 'Checking GitHub for updates...'
        $asset = Get-LatestAsset
        if ([string]$asset.id -notmatch '^\d+$') { throw 'Invalid release asset.' }
        $digest = $asset.digest.Substring(7)
        $name = "build-$($asset.id)-$($digest.Substring(0,16))"
        $path = Join-Path $root $name
        if (!$fullScan -and $digest -eq $env:RRO_INITIAL_DIGEST -and (Test-Install (Join-Path $root $env:RRO_INITIAL_TAG))) {
            $name = $env:RRO_INITIAL_TAG
            $path = Join-Path $root $name
        }
        # A damaged launch executable can make Test-Install fail. A marked
        # installation can still be repaired against the official index.
        if ($fullScan -and !$asset.RroIndex) { throw 'This release has no file index for repair.' }
        if ($fullScan -and !$cached -and [IO.File]::Exists($pointer)) {
            $current = [IO.File]::ReadAllText($pointer).Trim()
            if ($current -match '^build-\d+-[a-f0-9]{16}$') {
                $marked = Join-Path $root $current
                if ((Get-PatchFile $marked 'installed.ok').Exists) { $cached = $marked }
            }
        }
        if ($fullScan -and !$cached) { throw 'Select an installed game to scan.' }
        if ($fullScan -or !(Test-Install $path)) {
            $prior = $null
            if ($cached -and $asset.RroIndex -and $name -like 'build-*') {
                if ($cached -eq $path) {
                    $prior = $asset
                } elseif ($PinnedRelease.RroPrevious) {
                    $candidate = Get-LatestAsset $PinnedRelease.RroPrevious
                    if ($candidate.RroIndex -and [string]$candidate.id -match '^\d+$' -and
                        [IO.Path]::GetFileName($cached) -eq "build-$($candidate.id)-$($candidate.digest.Substring(7,16))") {
                        $prior = $candidate
                    }
                }
            }
            Install-Package $asset $digest $path $cached $prior
        } else { Write-Host 'Already up to date.' }
        if ($cached -ne $path) { Set-Content -LiteralPath $pointer -Value $name -Encoding ASCII }
        return $path
    } catch {
        if ($script:pendingPatch) { Undo-Patch $script:pendingPatch }
        if ($fullScan -or !$cached -or !(Test-Install $cached)) { throw }
        Write-Warning "Update unavailable: $($_.Exception.Message) Starting the installed version."
        return $cached
    }
}

function Read-PublicWorld($directory) {
    # The operator can move the world by changing the GitHub directory.
    # The wiki is only an optional mirror when GitHub is unavailable.
    $manifests = @(
        'https://raw.githubusercontent.com/Maergoth/rro/master/config/public-world.json',
        'https://eqlwiki.com/rro-world.json'
    )
    $cache = Join-Path $directory 'public-world.json'
    $world = $null
    foreach ($manifest in $manifests) {
        try {
            $candidate = Invoke-RestMethod -Uri $manifest -TimeoutSec 10 -Headers @{ 'Cache-Control' = 'no-cache' }
            if ($candidate.protocol -ne 'rro.v1' -or !($candidate.PSObject.Properties.Name -contains 'url')) { continue }
            Get-WorldOrigin $candidate | Out-Null
            $world = $candidate
            break
        } catch { continue }
    }
    if ($null -ne $world) {
        Set-Content -LiteralPath $cache -Value ($world | ConvertTo-Json -Compress) -Encoding ASCII
    } elseif (Test-Path -LiteralPath $cache) {
        $world = Get-Content -LiteralPath $cache -Raw | ConvertFrom-Json
    } else {
        throw 'The public world directory is unavailable. Please try again shortly.'
    }
    $origin = Get-WorldOrigin $world
    if (!$origin) { throw 'The public R&R world is not online yet. Please try again later.' }
    return $origin
}

function Get-WorldOrigin($world) {
    if ($world.protocol -ne 'rro.v1') { throw 'The public world directory has an unsupported protocol.' }
    if (!$world.url) { return $null }
    $uri = $null
    if (![Uri]::TryCreate([string]$world.url, [UriKind]::Absolute, [ref]$uri) -or
        $uri.Scheme -ne 'https' -or $uri.UserInfo -or $uri.AbsolutePath -ne '/' -or $uri.Query -or $uri.Fragment) {
        throw 'The public world directory must contain a valid HTTPS server origin.'
    }
    return $uri.GetLeftPart([UriPartial]::Authority)
}

function Test-RTXRuntime($build) {
    $engine = Join-Path $build 'rtx-engine'
    foreach ($name in @('godot.windows.editor.x86_64.exe','sl.interposer.dll','sl.common.dll','sl.dlss.dll','nvngx_dlss.dll','sl.dlss_g.dll','nvngx_dlssg.dll','sl.reflex.dll','sl.pcl.dll','NvLowLatencyVk.dll')) {
        if (!(Test-Path -LiteralPath (Join-Path $engine $name))) { return $false }
    }
    return (Test-Path -LiteralPath (Join-Path $build 'rtx-game\project.godot'))
}

function Initialize-RTXProject($build) {
    $project = Join-Path $build 'rtx-game'
    $ready = Join-Path $project 'shared-assets.ready'
    if (Test-Path -LiteralPath $ready) { return $project }
    foreach ($name in @('assets','scripts','runtime3d')) {
        $source = Join-Path (Join-Path $build 'game') $name
        $target = Join-Path $project $name
        if (!(Test-Path -LiteralPath $source)) { throw 'The client is missing shared game assets.' }
        # Keep the fork's import sidecars and UID files. Robocopy adds only
        # missing assets, and an interrupted first run can safely resume.
        & robocopy.exe $source $target /E /XC /XN /XO /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
        if ($LASTEXITCODE -ge 8) { throw 'Could not prepare the NVIDIA game assets.' }
    }
    New-Item -ItemType File -Force -Path $ready | Out-Null
    return $project
}

function Get-ClientRenderer($rtxAvailable) {
    if ($rtxAvailable) {
        try {
            if (Get-CimInstance Win32_VideoController -ErrorAction Stop | Where-Object { $_.Name -match 'NVIDIA' }) { return 'RTX' }
        } catch { Write-Verbose 'Cannot identify the graphics adapter. Using standard Vulkan.' }
    }
    return 'Vulkan'
}

function New-ClientStartInfo($exe,$game,$method,$driver,$log) {
    # CREATE_NO_WINDOW suppresses the fork's console subsystem without
    # hiding Godot's own interactive rendering window.
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $exe
    $info.WorkingDirectory = Split-Path $exe -Parent
    $info.Arguments = '--path "' + $game + '" --rendering-method ' + $method + ' --rendering-driver ' + $driver + ' --log-file "' + $log + '"'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    return $info
}

function Test-VulkanFailure($log, $stderr) {
    # A driver can fail before Godot opens --log-file. Check both streams,
    # without attributing project errors or later crashes to graphics.
    $buffer = New-Object byte[] 65536
    $stderr.Position = 0
    $text = [Text.Encoding]::UTF8.GetString($buffer, 0, $stderr.Read($buffer, 0, $buffer.Length))
    if (Test-Path -LiteralPath $log) {
        $text += [Environment]::NewLine + ((Get-Content -LiteralPath $log -TotalCount 256) -join [Environment]::NewLine)
    }
    if ($text -match 'Client v.+ started|Title menu ready|Vulkan [\d.]+ - Forward\+ - (?:Streamline - )?Using Device') { return $false }
    if ($text -match 'SCRIPT ERROR:|project\.godot|\.pck\b|project data|failed to load (?:script|resource)|main scene') { return $false }
    $driver = 'vulkan|vkCreateInstance|display driver|rendering device|graphics driver|video (?:card )?driver'
    $failure = 'error|fail|unable|cannot|could not|no suitable|does not support|not supported|not available|not found|not to support'
    # The legacy loader and optional features do not prevent Vulkan startup.
    $optional = 'vkEnumerateInstanceVersion not available, assuming Vulkan|Vulkan (?:Variable Rate Shading|multiview) not supported'
    return $text -match "(?m)\bVK_ERROR_\w+|^(?!.*($optional))(?=.*($driver)).*($failure)"
}

function Start-Client($build) {
    # Explicit local testing remains available without exposing a server
    # address field in the ordinary player launcher.
    if ($env:RRO_RUN_LOCAL -eq '1') { $env:RRO_REMOTE_WORLD = 'http://127.0.0.1:8788' }
    else { $env:RRO_REMOTE_WORLD = Read-PublicWorld $root }
    $env:RRO_RENDERERS = $null
    Write-Host 'Preparing game files and graphics...'
    $renderer = Get-ClientRenderer (Test-RTXRuntime $build)
    $game = Join-Path $build 'game'
    $exe = Join-Path $build 'godot.exe'
    if ($renderer -eq 'RTX') {
        $game = Initialize-RTXProject $build
        $exe = Join-Path $build 'rtx-engine\godot.windows.editor.x86_64.exe'
    }
    $waitForPlay = $env:RRO_GUI_LAUNCHER -eq '1' -and $env:RRO_WAIT_FOR_PLAY -eq '1'
    $env:RRO_WAIT_FOR_PLAY = $null
    if ($waitForPlay) {
        # Keep the verified build locked during the native countdown.
        # A closed pipe or any answer except PLAY must never start a game.
        [Console]::WriteLine('RRO_CLIENT_READY')
        [Console]::Out.Flush()
        if ([Console]::ReadLine() -cne 'PLAY') { return 0 }
        if (!(Test-Install $build)) { throw 'Game files changed. Run a full file scan and try again.' }
    }
    Write-Host 'Launching Rush & Revenue Online...'
    $log = Join-Path $build 'client-launch.log'
    if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log -Force }
    Write-Host "Launching graphics renderer: $renderer"
    $info = New-ClientStartInfo $exe $game 'forward_plus' 'vulkan' $log
    # The native launcher displays the first stderr line as the failure
    # reason. Spool raw errors separately to avoid flooding launcher memory.
    $info.RedirectStandardError = $true
    $temp = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
    $stderr = [IO.FileStream]::new($temp, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None, 4096, [IO.FileOptions]::DeleteOnClose)
    try {
        $process = [Diagnostics.Process]::Start($info)
        $drain = $process.StandardError.BaseStream.CopyToAsync($stderr)
        while (!$process.WaitForExit(600)) {
            if ((Test-Path -LiteralPath $log) -and (Select-String -LiteralPath $log -Pattern 'Title menu ready' -Quiet -ErrorAction SilentlyContinue)) {
                if (!$script:booted) { Confirm-Install $build }
                $process.WaitForExit()
                break
            }
        }
        [void]$drain.GetAwaiter().GetResult()
        $titleReady = (Test-Path -LiteralPath $log) -and (Select-String -LiteralPath $log -Pattern 'Title menu ready' -Quiet)
        if ($titleReady -and !$script:booted) { Confirm-Install $build }
        if ($process.ExitCode -ne 0) {
            # Start on a fresh line even when PowerShell leaves CLIXML open.
            [Console]::Error.WriteLine()
            if (!$titleReady -and $process.ExitCode -ne 75 -and (Test-VulkanFailure $log $stderr)) {
                [Console]::Error.WriteLine('Vulkan required. Update your graphics driver.')
            } else {
                [Console]::Error.WriteLine('See client-launch.log for details.')
            }
        }
        return $process.ExitCode
    } finally {
        $stderr.Dispose()
    }
}

function Find-Tailscale {
    $command = Get-Command tailscale.exe -CommandType Application -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    # A newly installed Tailscale may not yet appear in the launcher's PATH.
    $installed = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
    if (Test-Path -LiteralPath $installed) { return $installed }
    return $null
}

function Install-Tailscale {
    Write-Host 'Installing Tailscale for public hosting. Approve Windows permission prompts if shown.'
    $winget = Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue
    if ($winget) {
        & $winget.Source install --id Tailscale.Tailscale --exact --source winget --accept-source-agreements --accept-package-agreements | Out-Host
        if ($LASTEXITCODE -and !(Find-Tailscale)) { throw 'Tailscale installation did not complete. Reopen the launcher to try again.' }
    } else {
        # Use the official full installer when Windows Package Manager is unavailable.
        $installer = Join-Path $root 'tailscale-setup.exe'
        try {
            Invoke-WebRequest -UseBasicParsing 'https://pkgs.tailscale.com/stable/tailscale-setup-full-1.106.6.exe' -OutFile $installer
            $signature = Get-AuthenticodeSignature -LiteralPath $installer
            if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'Tailscale') { throw 'Tailscale installer signature verification failed.' }
            $install = Start-Process -FilePath $installer -Wait -PassThru
            if ($install.ExitCode -ne 0 -and !(Find-Tailscale)) { throw 'Tailscale installation did not complete.' }
        } finally { if (Test-Path -LiteralPath $installer) { Remove-Item -LiteralPath $installer } }
    }
    $exe = Find-Tailscale
    if (!$exe) { throw 'Tailscale installation completed without a usable CLI. Reopen the launcher after installation.' }
    return $exe
}

function Invoke-TailscaleSetup($exe, [string[]]$arguments) {
    $opened = @{}
    # First-time login and Funnel approval are interactive on the official site.
    # Open the printed approval URL while forwarding the CLI output.
    $ErrorActionPreference = 'Continue'
    & $exe @arguments 2>&1 | ForEach-Object {
        $line = [string]$_
        Write-Host $line
        foreach ($match in [regex]::Matches($line, 'https://login\.tailscale\.com/[^\s<>"'']+')) {
            $url = $match.Value.TrimEnd('.', ',', ')')
            if (!$opened.ContainsKey($url)) {
                $opened[$url] = $true
                try { Start-Process $url -ErrorAction Stop } catch { Write-Host "Open this Tailscale approval link in your browser: $url" }
            }
        }
    }
    return $LASTEXITCODE
}

function Read-TailscaleStatus($exe) {
    $json = & $exe status --json
    if (!$json) { throw 'Tailscale did not return its status. Open Tailscale to finish setup.' }
    return ($json | Out-String | ConvertFrom-Json)
}

function Start-PublicFunnel($port) {
    $exe = Find-Tailscale
    if (!$exe) { $exe = Install-Tailscale }
    Write-Host 'Preparing the public HTTPS tunnel...'
    $status = $null
    for ($attempt = 0; $attempt -lt 10; $attempt++) {
        try { $status = Read-TailscaleStatus $exe; break } catch { Start-Sleep -Seconds 1 }
    }
    if (!$status) { throw 'Tailscale is not responding. Check the Tailscale service and reopen the launcher.' }
    if ($status.BackendState -ne 'Running') {
        Write-Host 'Complete the one-time Tailscale sign-in if requested.'
        if ((Invoke-TailscaleSetup $exe @('up')) -ne 0) { throw 'Tailscale could not connect. Complete its sign-in and try again.' }
        $status = Read-TailscaleStatus $exe
    }
    if ($status.BackendState -ne 'Running' -or !$status.Self.DNSName) {
        throw 'Sign in to Tailscale on this laptop once, then reopen the R&R server launcher.'
    }
    $dnsName = ([string]$status.Self.DNSName).TrimEnd('.')
    if ($dnsName -notmatch '^[a-zA-Z0-9.-]+\.ts\.net$') { throw 'Tailscale has not assigned a Funnel hostname yet.' }
    # The background route survives a restart. Reapplying the same route
    # each time ensures that the configured R&R port remains the target.
    $target = "http://127.0.0.1:$port"
    $attempt = 0
    while ((Invoke-TailscaleSetup $exe @('funnel','--bg','--https=443',$target)) -ne 0) {
        if ($env:RRO_GUI_LAUNCHER -eq '1') {
            if (++$attempt -ge 36) { throw 'Funnel approval timed out. Finish approval in the browser, then select Start.' }
            Write-Host 'Waiting for Funnel approval in the browser...'
            Start-Sleep -Seconds 5
            continue
        }
        $retry = Read-Host 'Complete Funnel approval in the browser, then press Enter to retry (or Q to quit)'
        if ($retry -eq 'q') { throw 'Public tunnel setup was cancelled.' }
    }
    $origin = "https://$dnsName"
    Write-Host "Public world address: $origin"
    return $origin
}

function Stop-GameProcess($process, $build, $port) {
    $pidFile = Join-Path $build 'run\rro-server.pid'
    $tokenFile = Join-Path $build 'run\rro-control.token'
    if ((Test-Path -LiteralPath $pidFile) -and (Test-Path -LiteralPath $tokenFile) -and
        (Get-Content -LiteralPath $pidFile -Raw).Trim() -eq [string]$process.Id) {
        $token = (Get-Content -LiteralPath $tokenFile -Raw).Trim()
        try {
            Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$port/v1/local-admin/shutdown" -Headers @{ 'x-rro-control-token' = $token } -TimeoutSec 5 | Out-Null
            return $true
        } catch { Write-Warning 'The world has not accepted shutdown yet. Try Ctrl+X again in a moment.' }
    } else { Write-Host 'The world is still starting. Try Ctrl+X again when it is ready.' }
    return $false
}

function Run-GameServer($build, $port) {
    # The child shares the console so closing its window also ends its session.
    # Ctrl+C is ordinary input, leaving copy behavior to Windows Terminal.
    $interactive = $env:RRO_GUI_LAUNCHER -ne '1' -and ![Console]::IsInputRedirected
    # Keep the child handle even on early startup failure. Windows PowerShell
    # can otherwise report a successful launch for a server that already died.
    $process = Start-Process -NoNewWindow -FilePath (Join-Path $build 'node.exe') -WorkingDirectory $build -ArgumentList '--no-warnings','app/index.js' -PassThru
    $null = $process.Handle
    if ($interactive) { [Console]::TreatControlCAsInput = $true }
    $stopping = $false
    $ready = $false
    while (!$process.HasExited) {
        if (!$ready) {
            $pidFile = Join-Path $build 'run\rro-server.pid'
            if ((Test-Path -LiteralPath $pidFile) -and (Get-Content -LiteralPath $pidFile -Raw).Trim() -eq [string]$process.Id) {
                $ready = $true
                Confirm-Install $build
                if (!$interactive) { break }
                Write-Host 'World is running. Ctrl+C is available for copying. Press Ctrl+X to stop or close this window.'
            }
        }
        if ($interactive -and [Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true)
            if (!$stopping -and $key.Key -eq [ConsoleKey]::X -and ($key.Modifiers -band [ConsoleModifiers]::Control)) {
                $stopping = Stop-GameProcess $process $build $port
                if ($stopping) { Write-Host 'Saving the world and stopping the server...' }
            }
        }
        Start-Sleep -Milliseconds 200
    }
    $process.WaitForExit()
    $code = $process.ExitCode
    $process.Dispose()
    if (!$ready -and !$code) { return 1 }
    return $code
}

# One-time migration for the first two dashboard builds. Their bootstrap
# accepts a verified startup update, but the GUI only updates on a reopen.
# Newer launchers use their own native update check for every restart.
function Start-DashboardUpgrade($release) {
    if ($kind -ne 'Server' -or $env:RRO_GUI_LAUNCHER -ne '1' -or $fullScan -or
        $env:RRO_INITIAL_TAG -notin @('playtest-51923459668-1','playtest-51979270683-1') -or
        !$release -or $release.tag_name -cnotmatch '^playtest-([0-9]+)-[0-9]+$' -or
        [long]$Matches[1] -le 51979270683 -or
        ![IO.File]::Exists((Join-Path $root 'remote-admin\owner.json'))) { return $false }

    $candidate = $release.assets | Where-Object { $_.name -ceq 'RRO-Server.exe' -and $_.state -eq 'uploaded' } | Select-Object -First 1
    if (!$candidate) { return $false }
    $archive = Get-LatestAsset $release
    $url = "https://github.com/Maergoth/rro/releases/download/$($release.tag_name)/RRO-Server.exe"
    if ($candidate.browser_download_url -cne $url -or $candidate.digest -cnotmatch '^sha256:[0-9a-f]{64}$' -or
        $archive.browser_download_url -cne ($url -creplace '\.exe$','-Windows.zip') -or
        [long]$candidate.size -le 0 -or [long]$candidate.size -gt 20MB) { throw 'Invalid server launcher release.' }
    $panelId = (Get-CimInstance -ClassName Win32_Process -Filter "ProcessId=$PID" -ErrorAction Stop).ParentProcessId
    if (!$panelId) { throw 'Could not identify the current server panel.' }
    $digest = $candidate.digest.Substring(7)
    $folder = Join-Path $env:LOCALAPPDATA 'RushRevenue\ServerLauncher\shell-cache'
    [void][IO.Directory]::CreateDirectory($folder)
    if ([IO.File]::GetAttributes($folder) -band [IO.FileAttributes]::ReparsePoint) { throw 'Invalid launcher cache.' }
    $app = Join-Path $folder "$digest.exe"
    if (![IO.File]::Exists($app)) {
        $download = Invoke-WebRequest -UseBasicParsing -Uri $url -TimeoutSec 30
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $hash = [BitConverter]::ToString($sha.ComputeHash([byte[]]$download.Content)).Replace('-','') }
        finally { $sha.Dispose() }
        if ($hash -ne $digest -or $download.Content.Length -ne $candidate.size) { throw 'Server launcher download failed verification.' }
        $file = [IO.File]::Open($app,'CreateNew','Write','None')
        try { $file.Write($download.Content,0,$download.Content.Length) } finally { $file.Dispose() }
    }
    if (([IO.File]::GetAttributes($app) -band [IO.FileAttributes]::ReparsePoint) -or
        (Get-FileHash -LiteralPath $app -Algorithm SHA256).Hash -ne $digest) { throw 'Invalid cached server launcher.' }

    $key = [Guid]::NewGuid().ToString('N')
    $name = "Local\RRO.Server.Update.$key"
    $ready = [Threading.EventWaitHandle]::new($false,'ManualReset',"$name.ready")
    $activate = [Threading.EventWaitHandle]::new($false,'ManualReset',"$name.activate")
    $next = $null
    try {
        $info = [Diagnostics.ProcessStartInfo]::new($app,"--server-update $key $panelId $PID")
        $info.WorkingDirectory = $folder
        $info.UseShellExecute = $false
        $next = [Diagnostics.Process]::Start($info)
        $elapsed = [Diagnostics.Stopwatch]::StartNew()
        while (!$ready.WaitOne(100)) {
            if ($next.HasExited -or $elapsed.Elapsed.TotalSeconds -gt 20) { throw 'Updated panel did not start.' }
        }
        if ($next.HasExited) { throw 'Updated panel exited before handoff.' }
        Write-Host 'The updated server launcher is ready. Reconnecting the dashboard...'
        [void]$activate.Set()
        return $true
    } finally {
        if ($next) { $next.Dispose() }
        $activate.Dispose()
        $ready.Dispose()
    }
}

function Start-Server($build) {
    $world = Join-Path $root 'world'
    New-Item -ItemType Directory -Force -Path $world | Out-Null
    $configPath = Join-Path $world 'config.json'
    if (!(Test-Path -LiteralPath $configPath)) {
        Copy-Item -LiteralPath (Join-Path $build 'config.json') -Destination $configPath
    }
    $env:RRO_V1_CONFIG = $configPath
    $config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
    $port = [int]$config.port
    if ($port -lt 1 -or $port -gt 65535) { throw 'The server configuration must contain a valid port.' }
    if ($env:RRO_RUN_LOCAL -ne '1') {
        $origin = Start-PublicFunnel $port
        # Public connections use TLS at the tunnel. Keep the original
        # configuration and world save intact, and listen on loopback only.
        $config.host = '127.0.0.1'
        $env:RRO_V1_CONFIG = Join-Path $world 'public-runtime.json'
        [IO.File]::WriteAllText($env:RRO_V1_CONFIG, ($config | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
        $addressFile = Join-Path $world 'public-address.txt'
        Set-Content -LiteralPath $addressFile -Value $origin -Encoding ASCII
        $registered = $false
        try {
            $published = Read-PublicWorld $root
            $registered = $published -eq $origin
        } catch {
            # The world remains usable via its public origin while directory setup is pending.
        }
        if (!$registered) {
            Write-Warning 'The player directory needs its one-time public address registration.'
            try { Set-Clipboard -Value $origin -ErrorAction Stop; Write-Host 'Public address copied to your clipboard.' } catch { }
            Write-Host "Address saved in $addressFile"
        } else {
            Write-Host 'Player directory matches this laptop. Players can connect automatically when the world is ready.'
        }
    }
    Set-Location -LiteralPath $build
    Write-Host 'Starting the R&R world.'
    if ($env:RRO_GUI_LAUNCHER -ne '1') { Write-Host 'Press Ctrl+X to stop or close this window.' }
    return (Run-GameServer $build $port)
}

if ($env:RRO_UPDATE_LIBRARY -ne '1') {
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    # A second launcher must not install over a live build or open a second
    # server against the same persistent world database.
    $lock = [IO.File]::Open((Join-Path $root 'launcher.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    $restoreControlC = $null
    try {
        if ($kind -eq 'Server' -and $env:RRO_GUI_LAUNCHER -ne '1' -and ![Console]::IsInputRedirected) {
            $restoreControlC = [Console]::TreatControlCAsInput
            [Console]::TreatControlCAsInput = $true
        }
        try {
            if (Start-DashboardUpgrade $PinnedRelease) { exit 0 }
        } catch {
            Write-Warning "Keeping the installed server launcher. $($_.Exception.Message)"
        }
        $build = Install-Latest
        $stamp = Join-Path $build 'rro-release.json'
        if (Test-Path -LiteralPath $stamp -PathType Leaf) {
            try {
                $version = (Get-Content -LiteralPath $stamp -Raw | ConvertFrom-Json).version
                if ($version) { Write-Host "Starting $kind v$version" }
            } catch { Write-Warning "Unable to read the installed $kind version." }
        }
        if ($fullScan) {
            Confirm-Install $build
            Write-Host 'Full file scan complete. All package files verified.'
            exit 0
        }
        if ($kind -eq 'Client') { exit (Start-Client $build) }
        exit (Start-Server $build)
    } finally {
        if ($null -ne $restoreControlC) { [Console]::TreatControlCAsInput = $restoreControlC }
        if (!$script:booted -and $script:pendingPatch) {
            if ($kind -eq 'Server') { Set-Location -LiteralPath $root }
            Undo-Patch $script:pendingPatch
        }
        if (!$script:booted -and $script:previousBuild -and (Test-Install $script:previousBuild)) {
            Set-Content -LiteralPath $pointer -Value (Split-Path $script:previousBuild -Leaf) -Encoding ASCII
        }
        $lock.Dispose()
    }
}
