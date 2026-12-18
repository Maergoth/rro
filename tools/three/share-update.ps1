# Downloaded by the stable Windows launcher. The release convention is
# a published GitHub release containing both Windows ZIPs with SHA-256 digests.
param($PinnedRelease = $null)
$ErrorActionPreference = 'Stop'
$kind = $env:RRO_KIND
$root = Join-Path $env:LOCALAPPDATA "RushRevenue\$kind"
$assetName = "RRO-$kind-Windows.zip"
$pointer = Join-Path $root 'current.txt'
$api = 'https://api.github.com/repos/Maergoth/rro/releases?per_page=100'

function Test-Install($path) {
    if (!$path -or !(Test-Path -LiteralPath (Join-Path $path 'installed.ok'))) { return $false }
    if ($kind -eq 'Client') {
        return (Test-Path -LiteralPath (Join-Path $path 'godot.exe')) -and (Test-Path -LiteralPath (Join-Path $path 'game\project.godot'))
    }
    return (Test-Path -LiteralPath (Join-Path $path 'node.exe')) -and (Test-Path -LiteralPath (Join-Path $path 'app\index.js'))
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
        return $asset
    }
    throw 'GitHub has no complete Windows playtest release.'
}

function Install-Latest {
    $cached = Get-CachedInstall
    try {
        Write-Host 'Checking GitHub for updates...'
        $asset = Get-LatestAsset
        $digest = $asset.digest.Substring(7)
        $name = "build-$($asset.id)-$($digest.Substring(0,16))"
        $path = Join-Path $root $name
        if ($digest -eq $env:RRO_INITIAL_DIGEST -and (Test-Install (Join-Path $root $env:RRO_INITIAL_TAG))) {
            $name = $env:RRO_INITIAL_TAG
            $path = Join-Path $root $name
        }
        if (!(Test-Install $path)) {
            New-Item -ItemType Directory -Force -Path $path | Out-Null
            $zip = Join-Path $path 'download.zip'
            Write-Host 'Downloading the latest Rush and Revenue Online build...'
            Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile $zip -TimeoutSec 1800
            if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $digest) { throw 'Downloaded update failed its SHA-256 check.' }
            Write-Host 'Installing update...'
            & tar.exe -xf $zip -C $path
            if ($LASTEXITCODE) { throw 'Could not extract the update.' }
            Remove-Item -LiteralPath $zip
            New-Item -ItemType File -Force -Path (Join-Path $path 'installed.ok') | Out-Null
            if (!(Test-Install $path)) { throw 'The update is missing required game files.' }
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
        'https://raw.githubusercontent.com/Maergoth/rro/agent/sprite-catalog/config/public-world.json',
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

function Start-Client($build) {
    # Explicit local testing remains available without exposing a server
    # address field in the ordinary player launcher.
    if ($env:RRO_RUN_LOCAL -eq '1') { $env:RRO_REMOTE_WORLD = 'http://127.0.0.1:8788' }
    else { $env:RRO_REMOTE_WORLD = Read-PublicWorld $root }
    $env:RRO_RENDERERS = 'OpenGL,Vulkan'
    $cfg = Join-Path $env:APPDATA 'Godot\app_userdata\Rush & Revenue Online\display.cfg'
    do {
        $method = 'forward_plus'
        if ((Test-Path -LiteralPath $cfg) -and (Select-String -LiteralPath $cfg -Pattern '^renderer\s*=\s*"OpenGL"' -Quiet)) { $method = 'gl_compatibility' }
        $game = Join-Path $build 'game'
        $process = Start-Process -FilePath (Join-Path $build 'godot.exe') -ArgumentList ('--path ' + [char]34 + $game + [char]34 + ' --rendering-method ' + $method) -Wait -PassThru
    } while ($process.ExitCode -eq 75)
    return $process.ExitCode
}

function Find-Tailscale {
    $command = Get-Command tailscale.exe -CommandType Application -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    # A newly installed Tailscale may not yet appear in the launcher's PATH.
    $installed = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
    if (Test-Path -LiteralPath $installed) { return $installed }
    throw 'Install Tailscale on this laptop and sign in once: https://tailscale.com/download/windows'
}

function Read-TailscaleStatus($exe) {
    $json = & $exe status --json
    if (!$json) { throw 'Tailscale did not return its status. Open Tailscale to finish setup.' }
    return ($json | Out-String | ConvertFrom-Json)
}

function Start-PublicFunnel($port) {
    $exe = Find-Tailscale
    Write-Host 'Preparing the public HTTPS tunnel...'
    $status = Read-TailscaleStatus $exe
    if ($status.BackendState -eq 'Stopped') {
        & $exe up | Out-Host
        if ($LASTEXITCODE) { throw 'Tailscale could not reconnect. Open Tailscale to finish setup.' }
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
    & $exe funnel --bg --https=443 $target | Out-Host
    if ($LASTEXITCODE) { throw 'Tailscale Funnel could not start. Complete the one-time Funnel approval and reopen the launcher.' }
    $origin = "https://$dnsName"
    Write-Host "Public world address: $origin"
    return $origin
}

function Start-Server($build) {
    $world = Join-Path $root 'world'
    New-Item -ItemType Directory -Force -Path $world | Out-Null
    $configPath = Join-Path $world 'config.json'
    if (!(Test-Path -LiteralPath $configPath)) {
        Copy-Item -LiteralPath (Join-Path $build 'config.json') -Destination $configPath
    }
    $env:RRO_V1_CONFIG = $configPath
    if ($env:RRO_RUN_LOCAL -ne '1') {
        $config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
        $port = [int]$config.port
        if ($port -lt 1 -or $port -gt 65535) { throw 'The server configuration must contain a valid port.' }
        $origin = Start-PublicFunnel $port
        # Public connections use TLS at the tunnel. Keep the original
        # configuration and world save intact, and listen on loopback only.
        $config.host = '127.0.0.1'
        $env:RRO_V1_CONFIG = Join-Path $world 'public-runtime.json'
        [IO.File]::WriteAllText($env:RRO_V1_CONFIG, ($config | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
        try {
            $published = Read-PublicWorld $root
            if ($published -ne $origin) { Write-Warning "The player directory currently points to $published. Set it to $origin once." }
        } catch {
            Write-Warning 'The player directory has not been activated. Send the public world address above to the R&R developer once.'
        }
    }
    Set-Location -LiteralPath $build
    Write-Host 'Starting the R&R world.'
    Write-Host 'Press Ctrl+C to stop.'
    & (Join-Path $build 'node.exe') --no-warnings (Join-Path $build 'app\index.js') | Out-Host
    return $LASTEXITCODE
}

if ($env:RRO_UPDATE_LIBRARY -ne '1') {
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    # A second launcher must not install over a live build or open a second
    # server against the same persistent world database.
    $lock = [IO.File]::Open((Join-Path $root 'launcher.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $build = Install-Latest
        if ($kind -eq 'Client') { exit (Start-Client $build) }
        exit (Start-Server $build)
    } finally { $lock.Dispose() }
}
