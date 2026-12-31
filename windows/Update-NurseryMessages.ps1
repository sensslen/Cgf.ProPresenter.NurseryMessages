param(
    [Parameter(Mandatory)][string]$SiteRoot,
    [switch]$Initialize
)

$ErrorActionPreference = 'Stop'
$root = (Get-Item -LiteralPath $SiteRoot).FullName
$index = Join-Path $root 'index.html'
if (!(Test-Path -LiteralPath $index -PathType Leaf)) { throw "Missing $index" }

$state = "$root.updater"
$versionFile = Join-Path $state 'version.txt'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$release = Invoke-RestMethod -UseBasicParsing -TimeoutSec 30 -Uri 'https://api.github.com/repos/sensslen/Cgf.ProPresenter.NurseryMessages/releases/latest'
if ($release.draft -or $release.prerelease -or $release.tag_name -cnotmatch '^v(\d+\.\d+\.\d+)$') {
    throw 'Expected a stable GitHub release.'
}
$version = [version]$Matches[1]
if ($Initialize -and !(Test-Path -LiteralPath $versionFile)) {
    # The installed version is unknown. Until an install succeeds, every release counts as newer.
    [IO.Directory]::CreateDirectory($state) | Out-Null
    [IO.File]::WriteAllText($versionFile, '0.0.0')
}
if (!(Test-Path -LiteralPath $versionFile)) { throw 'Run once with -Initialize first.' }
try {
    $installLock = [IO.File]::Open((Join-Path $state 'install.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
} catch [IO.IOException] {
    $sharingViolation = 0x80070020
    if ($_.Exception.HResult -ne $sharingViolation) { throw }
    Write-Output 'Another update is running. Skipping this check.'
    return
}

$stage = $null
try {
    # Initializing always compares the site itself, because the recorded version may be wrong.
    if (!$Initialize -and $version -le [version][IO.File]::ReadAllText($versionFile)) { return }

    $asset = @($release.assets | Where-Object name -eq "cgf-propresenter-nurserymessages-$version.zip")
    if ($asset.Count -ne 1 -or $asset[0].digest -notmatch '^sha256:[a-f0-9]{64}$') {
        throw "Missing release ZIP or SHA-256 digest for $version."
    }

    $stagePath = Join-Path $state ([guid]::NewGuid().ToString())
    $stage = (New-Item -Path $stagePath -ItemType Directory).FullName
    $zip = Join-Path $stage 'release.zip'
    Invoke-WebRequest -UseBasicParsing -TimeoutSec 120 -Uri $asset[0].browser_download_url -OutFile $zip
    if ("sha256:$((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash)" -ne $asset[0].digest) {
        throw 'Release ZIP checksum mismatch.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $stage)
    $next = Join-Path $stage 'index.html'
    $html = [IO.File]::ReadAllText($next)
    $references = [regex]::Matches($html, '(?:src|href)="\./(assets/[^"]+)"')
    if ($html -notmatch '<script [^>]*src="\./assets/[^"]+\.js"') { throw 'Missing app script.' }
    foreach ($reference in $references) {
        $path = Join-Path $stage $reference.Groups[1].Value
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing $path" }
    }

    $assets = Join-Path $root 'assets'
    [IO.Directory]::CreateDirectory($assets) | Out-Null
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $stage 'assets') -File) {
        $target = Join-Path $assets $file.Name
        if (Test-Path -LiteralPath $target) {
            if ((Get-FileHash -LiteralPath $target).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
                throw "Refusing to overwrite an existing asset: $target"
            }
        } else {
            [IO.File]::Move($file.FullName, $target)
        }
    }
    # Sites older than config.json do not have the file yet. Never replace an existing one.
    $config = Join-Path $root 'config.json'
    $nextConfig = Join-Path $stage 'config.json'
    if (!(Test-Path -LiteralPath $config) -and (Test-Path -LiteralPath $nextConfig)) {
        [IO.File]::Move($nextConfig, $config)
    }
    $nextVersion = Join-Path $stage 'version.txt'
    [IO.File]::WriteAllText($nextVersion, $version.ToString())
    $outdated = (Get-FileHash -LiteralPath $next).Hash -ne (Get-FileHash -LiteralPath $index).Hash
    if ($outdated) {
        [IO.File]::Replace($next, $index, (Join-Path $state 'previous.html'))
    }
    [IO.File]::Replace($nextVersion, $versionFile, (Join-Path $stage 'old-version.txt'))
    if ($outdated) { Write-Output "Installed $version." }
    else { Write-Output "$version is already installed." }
    if ($Initialize) { Write-Output 'Setup complete. Scheduled runs install newer releases.' }
} finally {
    $installLock.Dispose()
    if ($stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
