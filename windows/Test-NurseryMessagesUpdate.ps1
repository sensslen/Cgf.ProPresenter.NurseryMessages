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
    [IO.File]::WriteAllText($config, 'local')
    $tag = 'v1.9.0'
    & $updater -SiteRoot $site -Initialize
    & $updater -SiteRoot $site
    $tag = 'v1.10.0'
    $build = Join-Path $temp 'build'
    New-Item -ItemType Directory -Path "$build/assets" | Out-Null
    $html = '<script type="module" src="./assets/app.js"></script>'
    [IO.File]::WriteAllText("$build/index.html", $html)
    [IO.File]::WriteAllText("$build/config.json", 'default')
    [IO.File]::WriteAllText("$build/assets/app.js", 'app')
    Compress-Archive -Path "$build/*" -DestinationPath $archive
    $digest = 'sha256:' + ('0' * 64)
    try {
        & $updater -SiteRoot $site
        throw 'Accepted corrupt download'
    } catch {
        if ($_.Exception.Message -ne 'Release ZIP checksum mismatch.') { throw }
    }
    if ([IO.File]::ReadAllText($index) -ne 'original') { throw 'Changed site before validation' }
    $digest = "sha256:$((Get-FileHash -LiteralPath $archive).Hash)"
    & $updater -SiteRoot $site
    if ([IO.File]::ReadAllText($index) -ne $html -or
        [IO.File]::ReadAllText("$site/assets/app.js") -ne 'app' -or
        [IO.File]::ReadAllText($config) -ne 'local' -or
        [IO.File]::ReadAllText("$site.updater/previous.html") -ne 'original') {
        throw 'Unexpected deployment contents'
    }
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force
}
