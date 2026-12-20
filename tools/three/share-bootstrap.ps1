# The stable launcher loads verified startup logic from GitHub before every launch.
param([string]$FallbackSource)
$ErrorActionPreference = 'Stop'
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

$selectedRelease = $null
$source = $null
$lock = [IO.File]::Open((Join-Path $cache 'update.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
try {
    try {
        $releases = Invoke-RestMethod -Uri 'https://api.github.com/repos/Maergoth/rro/releases?per_page=100' -TimeoutSec 15 -Headers @{
            Accept = 'application/vnd.github+json'
            'User-Agent' = 'RRO-Windows-Launcher'
        }
        $complete = @($releases | Where-Object { !$_.draft -and $_.published_at } | Sort-Object published_at -Descending | Where-Object {
            $ready = @($_.assets | Where-Object { $_.state -eq 'uploaded' -and $_.digest -match '^sha256:[0-9a-f]{64}$' })
            ($ready.name -contains 'RRO-Client-Windows.zip') -and ($ready.name -contains 'RRO-Server-Windows.zip')
        })
        if ($complete.Count) { $selectedRelease = $complete[0] }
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
& ([scriptblock]::Create($source)) $selectedRelease
