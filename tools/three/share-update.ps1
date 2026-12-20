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
    $script:booted = $true
    # A just-exited process or file scanner can briefly hold an executable
    # or log open. Revalidate the pointer, process list and entire inventory
    # each time. A running game or unrecognized file never qualifies.
    foreach ($delay in @(0,150,350,750)) {
        if ($delay) { Start-Sleep -Milliseconds $delay }
        if (!(Remove-RetiredBuilds $active ($delay -eq 750))) { break }
    }
}

function Get-LatestAsset {
    $releases = if ($PinnedRelease) { @($PinnedRelease) } else { Invoke-RestMethod -Uri $api -TimeoutSec 15 -Headers @{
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
    Invoke-WebRequest -UseBasicParsing -Uri $asset.RroIndex.browser_download_url -OutFile $file -TimeoutSec 60
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $asset.RroIndex.digest.Substring(7)) {
        throw 'The file index failed its SHA-256 check.'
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
    return $index.files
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

function Install-ChangedFiles($asset,$digest,$cached,$stage) {
    Write-Host 'Checking installed files...'
    $indexFile = Join-Path $stage 'update.index.gz'
    $entries = Read-UpdateIndex $asset $digest $indexFile
    [IO.File]::Delete($indexFile)
    $hash = [Security.Cryptography.SHA256]::Create()
    $ranges = [Collections.Generic.List[object]]::new()
    $range = $null
    $last = -1L
    $changed = 0
    $paths = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $directories = @{}
    $checked = 0
    try {
        foreach ($entry in $entries) {
            if (++$checked % 1000 -eq 0) { Write-Host "Checking installed files... $checked of $($entries.Count)" }
            $name = [string]$entry.path
            if (!$name -or $name -match '[:\\\x00]|(^|/)(\.{1,2}|)(/|$)|[. ](/|$)' -or
                !$paths.Add($name) -or $name -in @('update.part','installed.ok','update.index.gz','pending.rro') -or
                $entry.sha -notmatch '^[a-f0-9]{64}$' -or $entry.method -notin @(0,8) -or
                $entry.offset -le $last -or $entry.compressed -lt 0 -or $entry.size -lt 0 -or
                $entry.offset + $entry.compressed -gt $asset.size) { throw 'Invalid package index entry.' }
            $last = [long]$entry.offset + $entry.compressed - 1
            $target = [IO.Path]::GetFullPath([IO.Path]::Combine($stage,$name))
            if (!$target.StartsWith($stage+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Invalid staging path.' }
            $parent = [IO.Path]::GetDirectoryName($target)
            $source = [IO.FileInfo]::new([IO.Path]::Combine($cached,$name))
            if (!$directories.ContainsKey($parent)) {
                [void][IO.Directory]::CreateDirectory($parent)
                $directories[$parent] = $true
                for ($dir = $source.Directory; $dir -and $dir.FullName -ne $cached; $dir = $dir.Parent) {
                    if (!$dir.Exists -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                        $directories[$parent] = $false
                        break
                    }
                }
            }
            if ($directories[$parent] -and $source.Exists -and $source.Length -eq $entry.size -and !($source.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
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

function Install-Package($asset,$digest,$path,$cached) {
    # Extract into a private staging folder. Never adopt an unmarked or
    # interrupted installation's files as part of a verified package.
    if (Test-Path -LiteralPath $path) { throw "Unrecognized install folder: $path" }
    $temporary = Join-Path $root ('.install-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temporary | Out-Null
    try {
        $pending = Join-Path $temporary 'pending.rro'
        [IO.File]::WriteAllText($pending,"$kind/$([IO.Path]::GetFileName($temporary))")
        if ($cached -and $asset.RroIndex) {
            Install-ChangedFiles $asset $digest $cached $temporary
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
        if ([IO.Directory]::Exists($temporary)) {
            $stage = Get-Item -LiteralPath $temporary
            if ($stage.FullName -eq $temporary -and $stage.Parent.FullName -eq $root.TrimEnd('\') -and
                !($stage.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                Remove-Item -LiteralPath $stage.FullName -Recurse -Force
            }
        }
    }
}

function Install-Latest {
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
        if ($digest -eq $env:RRO_INITIAL_DIGEST -and (Test-Install (Join-Path $root $env:RRO_INITIAL_TAG))) {
            $name = $env:RRO_INITIAL_TAG
            $path = Join-Path $root $name
        }
        if (!(Test-Install $path)) {
            Install-Package $asset $digest $path $cached
        } else { Write-Host 'Already up to date.' }
        Set-Content -LiteralPath $pointer -Value $name -Encoding ASCII
        return $path
    } catch {
        if (!$cached) { throw }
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

function Get-ClientRenderer($cfg,$rtxAvailable,$nvidia) {
    if (Test-Path -LiteralPath $cfg) {
        $preference = Select-String -LiteralPath $cfg -Pattern '^renderer\s*=\s*"(OpenGL|Vulkan|RTX)"' | Select-Object -First 1
        if ($preference) {
            $renderer = $preference.Matches[0].Groups[1].Value
            if ($renderer -eq 'RTX' -and !$rtxAvailable) { return 'Vulkan' }
            return $renderer
        }
    }
    if ($rtxAvailable -and $nvidia) { return 'RTX' }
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

function Start-Client($build) {
    # Explicit local testing remains available without exposing a server
    # address field in the ordinary player launcher.
    if ($env:RRO_RUN_LOCAL -eq '1') { $env:RRO_REMOTE_WORLD = 'http://127.0.0.1:8788' }
    else { $env:RRO_REMOTE_WORLD = Read-PublicWorld $root }
    $rtxAvailable = Test-RTXRuntime $build
    $nvidia = $false
    if ($rtxAvailable) {
        try { $nvidia = [bool](Get-CimInstance Win32_VideoController -ErrorAction Stop | Where-Object { $_.Name -match 'NVIDIA' }) } catch { }
    }
    $env:RRO_RENDERERS = if ($rtxAvailable) { 'OpenGL,Vulkan,RTX' } else { 'OpenGL,Vulkan' }
    $cfg = Join-Path $env:APPDATA 'Godot\app_userdata\Rush & Revenue Online\display.cfg'
    Write-Host 'Launching Rush & Revenue Online...'
    $renderer = Get-ClientRenderer $cfg $rtxAvailable $nvidia
    while ($true) {
        $method = if ($renderer -eq 'OpenGL') { 'gl_compatibility' } else { 'forward_plus' }
        $driver = if ($renderer -eq 'OpenGL') { 'opengl3' } else { 'vulkan' }
        $game = Join-Path $build 'game'
        $exe = Join-Path $build 'godot.exe'
        if ($renderer -eq 'RTX') {
            $game = Initialize-RTXProject $build
            $exe = Join-Path $build 'rtx-engine\godot.windows.editor.x86_64.exe'
        }
        $log = Join-Path $build 'client-launch.log'
        if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log -Force }
        Write-Host "Launching graphics renderer: $renderer"
        $info = New-ClientStartInfo $exe $game $method $driver $log
        $process = [Diagnostics.Process]::Start($info)
        while (!$process.WaitForExit(600)) {
            if ((Test-Path -LiteralPath $log) -and (Select-String -LiteralPath $log -Pattern 'Title menu ready' -Quiet -ErrorAction SilentlyContinue)) {
                if (!$script:booted) { Confirm-Install $build }
                $process.WaitForExit()
                break
            }
        }
        if ($process.ExitCode -eq 75) {
            $next = Get-ClientRenderer $cfg $rtxAvailable $nvidia
            if ($next -eq $renderer) { return 1 }
            $renderer = $next; continue
        }
        $titleReady = (Test-Path -LiteralPath $log) -and (Select-String -LiteralPath $log -Pattern 'Title menu ready' -Quiet)
        if ($titleReady -and !$script:booted) { Confirm-Install $build }
        if ($process.ExitCode -ne 0 -and !$titleReady -and $renderer -ne 'OpenGL') {
            $renderer = if ($renderer -eq 'RTX') { 'Vulkan' } else { 'OpenGL' }
            Write-Host "Graphics startup failed; retrying with $renderer."
            continue
        }
        return $process.ExitCode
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
        $build = Install-Latest
        $stamp = Join-Path $build 'rro-release.json'
        if (Test-Path -LiteralPath $stamp -PathType Leaf) {
            try {
                $version = (Get-Content -LiteralPath $stamp -Raw | ConvertFrom-Json).version
                if ($version) { Write-Host "Starting $kind v$version" }
            } catch { Write-Warning "Unable to read the installed $kind version." }
        }
        if ($kind -eq 'Client') { exit (Start-Client $build) }
        exit (Start-Server $build)
    } finally {
        if ($null -ne $restoreControlC) { [Console]::TreatControlCAsInput = $restoreControlC }
        if (!$script:booted -and $script:previousBuild -and (Test-Install $script:previousBuild)) {
            Set-Content -LiteralPath $pointer -Value (Split-Path $script:previousBuild -Leaf) -Encoding ASCII
        }
        $lock.Dispose()
    }
}
