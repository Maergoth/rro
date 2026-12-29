# Exercise the actual Windows delta installer with file-backed transport.
# Never open a launcher or a network connection.
param([Parameter(Mandatory=$true)][string]$InstallRoot)
$ErrorActionPreference = 'Stop'
Import-Module "$PSHOME\Modules\Microsoft.PowerShell.Utility"
$install = Get-Item -LiteralPath $InstallRoot
$work = (Resolve-Path -LiteralPath "$PSScriptRoot\..\..\run\world-pass").Path
if ($install.Parent.Parent.FullName -ne $work -or $install.Parent.Name -notmatch '^service-update-[A-Za-z0-9]+$' -or
    $install.Name -notin '800x450','3840x2160' -or ($install.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
    ($install.Parent.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Expected an isolated host update directory.' }
$env:RRO_KIND = 'Client'
$env:RRO_UPDATE_LIBRARY = '1'
$env:RRO_CLIENT_ROOT = $install.FullName
$env:RRO_INITIAL_TAG = 'offline'
$packages = Get-Content -LiteralPath (Join-Path $install.Parent.FullName 'packages.json') -Raw | ConvertFrom-Json
. "$PSScriptRoot\share-update.ps1"

function Invoke-WebRequest([switch]$UseBasicParsing,$Uri,$OutFile,$TimeoutSec) {
    if ($Uri -notin $packages.previous.RroIndex.browser_download_url,$packages.candidate.RroIndex.browser_download_url) {
        throw 'Unknown offline index.'
    }
    [IO.File]::Copy($Uri,$OutFile)
}

function Read-PackageRange([ref]$url,[long]$first,[long]$last,[long]$length,$stream) {
    if ($url.Value -ne $packages.candidate.browser_download_url) { throw 'Unknown package.' }
    $archive = [IO.File]::OpenRead($url.Value)
    try {
        if ($archive.Length -ne $length) { throw 'Incorrect package size.' }
        $archive.Position = $first
        $buffer = [byte[]]::new(65536)
        while ($archive.Position -le $last) {
            $read = $archive.Read($buffer,0,[Math]::Min([long]$buffer.Length,$last+1-$archive.Position))
            if (!$read) { throw 'Short package range.' }
            $stream.Write($buffer,0,$read)
        }
    } finally { $archive.Dispose() }
}

$cached = Get-CachedInstall
if (!$cached -or $cached -ne (Join-Path $root ("build-1-" + $packages.previous.digest.Substring(7,16)))) {
    throw 'Previous release not installed.'
}
$next = "build-2-" + $packages.candidate.digest.Substring(7,16)
$destination = Join-Path $root $next
Install-Package $packages.candidate $packages.candidate.digest.Substring(7) $destination $cached $packages.previous
if (!$script:pendingPatch -or (Test-Path -LiteralPath $cached)) { throw 'No in-place upgrade.' }
Set-Content -LiteralPath $pointer -Value $next -Encoding ASCII
if ((Get-CachedInstall) -ne $destination) { throw 'Patched install not active.' }
Confirm-Install $destination
