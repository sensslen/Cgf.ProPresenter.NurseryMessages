$ErrorActionPreference = 'Stop'
$updater = Join-Path $PSScriptRoot 'Update-NurseryMessages.ps1'
$temp = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
$site = Join-Path $temp 'test site'
$index = Join-Path $site 'index.html'
$config = Join-Path $site 'config.json'
$archive = Join-Path $temp 'test.zip'

function Invoke-RestMethod {
    @{ tag_name = $tag; assets = @(@{
        name = "cgf-propresenter-nurserymessages-$($tag.Substring(1)).zip"
        digest = $digest
        browser_download_url = 'https://example.org/test.zip'
    }) }
}

function Invoke-WebRequest([string]$OutFile) {
    Copy-Item -LiteralPath $archive -Destination $OutFile
}

New-Item -ItemType Directory -Path $site | Out-Null
try {
    [IO.File]::WriteAllText($index, 'original')
    $tag = 'v1.10.0'
    try {
        & $updater -SiteRoot $site
        throw 'Updated without initialization'
    } catch {
        if ($_.Exception.Message -ne 'Run once with -Initialize first.') { throw }
    }
    $build = Join-Path $temp 'build'
    New-Item -ItemType Directory -Path "$build/assets" | Out-Null
    $html = '<script type="module" src="./assets/app.js"></script>'
    [IO.File]::WriteAllText("$build/index.html", $html)
    [IO.File]::WriteAllText("$build/config.json", 'default')
    [IO.File]::WriteAllText("$build/assets/app.js", 'app')
    Compress-Archive -Path "$build/*" -DestinationPath $archive
    $digest = 'sha256:' + ('0' * 64)
    try {
        & $updater -SiteRoot $site -Initialize
        throw 'Accepted corrupt download'
    } catch {
        if ($_.Exception.Message -ne 'Release ZIP checksum mismatch.') { throw }
    }
    if ([IO.File]::ReadAllText($index) -ne 'original') { throw 'Changed site before validation' }
    $digest = "sha256:$((Get-FileHash -LiteralPath $archive).Hash)"
    $versionFile = "$site.updater/version.txt"
    & $updater -SiteRoot $site -Initialize
    if ([IO.File]::ReadAllText($index) -ne $html -or
        [IO.File]::ReadAllText("$site/assets/app.js") -ne 'app' -or
        [IO.File]::ReadAllText($config) -ne 'default' -or
        [IO.File]::ReadAllText($versionFile) -ne '1.10.0' -or
        [IO.File]::ReadAllText("$site.updater/previous.html") -ne 'original') {
        throw 'Initialization did not update the outdated site'
    }
    [IO.File]::WriteAllText($config, 'local')
    $output = & $updater -SiteRoot $site -Initialize
    if ($output -notcontains '1.10.0 is already installed.' -or
        [IO.File]::ReadAllText("$site.updater/previous.html") -ne 'original') {
        throw 'Initialization reinstalled a current site'
    }
    # Earlier updaters recorded the latest release without installing it.
    [IO.File]::WriteAllText($index, 'original')
    & $updater -SiteRoot $site
    if ([IO.File]::ReadAllText($index) -ne 'original') { throw 'Reinstalled the recorded version' }
    & $updater -SiteRoot $site -Initialize
    if ([IO.File]::ReadAllText($index) -ne $html -or
        [IO.File]::ReadAllText($config) -ne 'local') {
        throw 'Initialization did not repair a wrong version record'
    }

    $tag = 'v1.11.0'
    $nextHtml = "$html<!-- updated -->"
    [IO.File]::WriteAllText("$build/index.html", $nextHtml)
    Compress-Archive -Path "$build/*" -DestinationPath $archive -Force
    $digest = "sha256:$((Get-FileHash -LiteralPath $archive).Hash)"
    $installLock = [IO.File]::Open("$site.updater/install.lock", 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        & $updater -SiteRoot $site
        if ([IO.File]::ReadAllText($index) -ne $html -or
            [IO.File]::ReadAllText($versionFile) -ne '1.10.0' -or
            [IO.File]::ReadAllText("$site.updater/previous.html") -ne 'original') {
            throw 'Overlapping update changed the deployment'
        }
    } finally {
        $installLock.Dispose()
    }
    $lock = [IO.File]::Open($versionFile, 'Open', 'Read', 'ReadWrite')
    try {
        & $updater -SiteRoot $site
        throw 'Expected version replacement to fail while locked'
    } catch [IO.IOException] {
        if ([IO.File]::ReadAllText($index) -ne $nextHtml -or
            [IO.File]::ReadAllText($versionFile) -ne '1.10.0') {
            throw 'Expected the new page and intact old version'
        }
    } finally {
        $lock.Dispose()
    }
    & $updater -SiteRoot $site
    if ([IO.File]::ReadAllText($versionFile) -ne '1.11.0' -or
        [IO.File]::ReadAllText("$site.updater/previous.html") -ne $html) {
        throw 'Retry failed to record the version or preserve rollback'
    }
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force
}
