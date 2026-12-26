# The stable launcher loads verified startup logic from GitHub before every launch.
param([string]$FallbackSource, [string]$ReleaseJson)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
# Prefer the matching built-ins (Get-FileHash, Expand-Archive) even if the
# launching process inherited an incompatible PowerShell 7 module path.
if (($env:PSModulePath -split ';')[0] -ne "$PSHOME\Modules") {
    $env:PSModulePath = "$PSHOME\Modules;" + $env:PSModulePath
}
$root = Join-Path $env:LOCALAPPDATA "RushRevenue\$($env:RRO_KIND)"
if ($env:RRO_KIND -eq 'Client' -and $env:RRO_CLIENT_ROOT) { $root = [IO.Path]::GetFullPath($env:RRO_CLIENT_ROOT) }
$cache = Join-Path $root 'launcher-cache'
$pointer = Join-Path $cache 'current.txt'
New-Item -ItemType Directory -Force -Path $cache | Out-Null

function Get-VerifiedStartup($digest) {
    if ($digest -notmatch '^[0-9a-f]{64}$') { return $null }
    $path = Join-Path $cache "$digest.ps1"
    if ((Test-Path -LiteralPath $path) -and (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -eq $digest) {
        return $path
    }
    return $null
}

function Get-PreviousRelease($history) {
    # This is only a hint for the updater. A missing or changing pointer must
    # never prevent a first install or a full package download.
    $current = [IO.FileInfo]::new((Join-Path $root 'current.txt'))
    if (!$current.Exists -or $current.Length -gt 128 -or ($current.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return }
    $build = [IO.File]::ReadAllText($current.FullName).Trim()
    if ($build -notmatch '^build-[0-9]+-[0-9a-f]{16}$') { return }
    $package = "RRO-$($env:RRO_KIND)-Windows"
    for ($i = 1; $i -lt $history.Count; $i++) {
        $release = $history[$i]
        $zip = $null
        $index = $null
        foreach ($item in $release.assets) {
            if ($item.state -ne 'uploaded' -or $item.digest -notmatch '^sha256:[0-9a-f]{64}$') { continue }
            if ($item.name -ceq "$package.zip") { $zip = $item }
            if ($item.name -ceq "$package.index.gz") { $index = $item }
        }
        if (!$zip -or !$index -or $build -ne "build-$($zip.id)-$($zip.digest.Substring(7,16))") { continue }
        $url = [Uri]$zip.browser_download_url
        if ($url.Scheme -ne 'https' -or $url.Host -ne 'github.com' -or !$url.AbsolutePath.StartsWith('/Maergoth/rro/releases/download/') -or
            !$url.AbsolutePath.EndsWith("/$package.zip") -or $index.browser_download_url -cne ($zip.browser_download_url -creplace '\.zip$','.index.gz')) { continue }
        return $release
    }
}

$selectedRelease = $null
$source = $null
$lock = [IO.File]::Open((Join-Path $cache 'update.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
try {
    try {
        # The native GUI may supply the result it just fetched. Legacy shells,
        # command files and subsequent starts still perform the normal lookup.
        $releases = $null
        if ($ReleaseJson -and $env:RRO_GUI_LAUNCHER -eq '1') {
            try { $releases = ConvertFrom-Json -InputObject $ReleaseJson }
            catch { Write-Verbose 'Refreshing release information.' }
        }
        if (!$releases) {
            $releases = Invoke-RestMethod -Uri 'https://api.github.com/repos/Maergoth/rro/releases?per_page=100' -TimeoutSec 15 -Headers @{
                Accept = 'application/vnd.github+json'
                'User-Agent' = 'RRO-Windows-Launcher'
            }
        }
        $complete = @($releases | Where-Object { !$_.draft -and $_.published_at } | Sort-Object published_at -Descending | Where-Object {
            $ready = @($_.assets | Where-Object { $_.state -eq 'uploaded' -and $_.digest -match '^sha256:[0-9a-f]{64}$' })
            ($ready.name -contains 'RRO-Client-Windows.zip') -and ($ready.name -contains 'RRO-Server-Windows.zip')
        })
        if ($complete.Count) {
            $selectedRelease = $complete[0]
            try {
                $prior = Get-PreviousRelease $complete
                if ($prior) { Add-Member -InputObject $selectedRelease -NotePropertyName RroPrevious -NotePropertyValue $prior -Force }
            } catch { Write-Verbose 'Previous package metadata unavailable.' }
        }
        $asset = $null
        foreach ($release in $complete) {
            $asset = $release.assets | Where-Object { $_.name -eq 'RRO-Launcher.ps1' -and $_.state -eq 'uploaded' -and $_.digest -match '^sha256:[0-9a-f]{64}$' } | Select-Object -First 1
            if ($asset) { break }
        }
        if (!$asset) { throw 'No published startup update is available.' }
        $uri = [Uri]$asset.browser_download_url
        if ($uri.Scheme -ne 'https' -or $uri.Host -ne 'github.com' -or !$uri.AbsolutePath.StartsWith('/Maergoth/rro/releases/download/')) { throw 'Invalid startup download URL.' }
        $digest = $asset.digest.Substring(7)
        $path = Get-VerifiedStartup $digest
        if (!$path) {
            Write-Host 'Updating R&R launcher...'
            $temporary = Join-Path $cache ("download-$([Guid]::NewGuid()).ps1")
            try {
                Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $temporary -TimeoutSec 45
                if ((Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash -ne $digest) { throw 'Launcher update failed its SHA-256 check.' }
                # Reject a syntactically invalid update before replacing the last working version.
                [void][scriptblock]::Create((Get-Content -LiteralPath $temporary -Raw))
                $path = Join-Path $cache "$digest.ps1"
                Move-Item -LiteralPath $temporary -Destination $path -Force
            } finally {
                if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary }
            }
        }
        $source = Get-Content -LiteralPath $path -Raw
        Set-Content -LiteralPath $pointer -Value $digest -Encoding ASCII
        # Only prune content-addressed startup scripts after committing the
        # new pointer. Leave anything unrecognized or still locked alone.
        try {
            $folder = [IO.DirectoryInfo]::new($cache)
            if (!($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                foreach ($old in $folder.GetFiles('*.ps1')) {
                    $key = [IO.Path]::GetFileNameWithoutExtension($old.Name)
                    if ($key -ne $digest -and !($old.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
                        (Get-VerifiedStartup $key) -eq $old.FullName) { $old.Delete() }
                }
            }
        } catch { Write-Verbose 'Launcher cache cleanup deferred.' }
    } catch {
        Write-Warning "Launcher update unavailable: $($_.Exception.Message) Using installed startup logic."
        if (Test-Path -LiteralPath $pointer) {
            $digest = (Get-Content -LiteralPath $pointer -Raw).Trim()
            $path = Get-VerifiedStartup $digest
            if ($path) { $source = Get-Content -LiteralPath $path -Raw }
        }
    }
} finally { $lock.Dispose() }

if (!$source) { $source = $FallbackSource }
if ($env:RRO_FULL_SCAN -eq '1' -and (!$source -or !$source.Contains('RRO_FULL_SCAN'))) {
    if (!$FallbackSource -or !$FallbackSource.Contains('RRO_FULL_SCAN')) {
        throw 'This launcher does not support a full file scan. Install the latest Windows launcher and try again.'
    }
    $source = $FallbackSource
}
# An older cached updater would start the client immediately, bypassing
# the native launcher's countdown and Cancel button.
if ($env:RRO_WAIT_FOR_PLAY -eq '1' -and (!$source -or !$source.Contains('RRO_WAIT_FOR_PLAY'))) {
    if (!$FallbackSource -or !$FallbackSource.Contains('RRO_WAIT_FOR_PLAY')) {
        throw 'This updater does not support the launch countdown. Install the latest Windows launcher and try again.'
    }
    $source = $FallbackSource
}
& ([scriptblock]::Create($source)) $selectedRelease
