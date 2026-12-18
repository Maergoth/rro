# Embedded in each Windows .cmd launcher. The only release convention is
# a published GitHub release containing both Windows ZIPs with SHA-256 digests.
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
    $releases = Invoke-RestMethod -Uri $api -TimeoutSec 15 -Headers @{
        Accept = 'application/vnd.github+json'
        'User-Agent' = 'RRO-Windows-Launcher'
    }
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

function Start-Client($build) {
    $addressFile = Join-Path $root 'server.txt'
    $address = 'http://127.0.0.1:8788'
    if (Test-Path -LiteralPath $addressFile) { $address = (Get-Content -LiteralPath $addressFile -Raw).Trim() }
    $answer = Read-Host "Server URL [$address]"
    if ($answer.Trim()) { $address = $answer.Trim() }
    $uri = $null
    if (![Uri]::TryCreate($address, [UriKind]::Absolute, [ref]$uri) -or $uri.Scheme -notin @('http','https')) { throw 'Enter an HTTP or HTTPS server URL, including the port if needed.' }
    Set-Content -LiteralPath $addressFile -Value $address -Encoding ASCII
    $env:RRO_REMOTE_WORLD = $address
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

function Start-Server($build) {
    $world = Join-Path $root 'world'
    New-Item -ItemType Directory -Force -Path $world | Out-Null
    $env:RRO_V1_CONFIG = Join-Path $world 'config.json'
    if (!(Test-Path -LiteralPath $env:RRO_V1_CONFIG)) {
        Copy-Item -LiteralPath (Join-Path $build 'config.json') -Destination $env:RRO_V1_CONFIG
    }
    Set-Location -LiteralPath $build
    Write-Host 'Server address (port 8788):'
    Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | ForEach-Object { Write-Host $_.IPAddress }
    Write-Host 'Share your reachable IP address with players. Press Ctrl+C to stop.'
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
