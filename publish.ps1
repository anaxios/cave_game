#requires -Version 7.0
$ErrorActionPreference = 'Stop'
$PackName = 'cave_game'
$Folder = 'cave_game'
$Packwiz = Join-Path $PSScriptRoot 'packwiz.exe'

if (-not (Get-Command Share -CommandType Function -ErrorAction SilentlyContinue)) {
    $ShareScript = Join-Path $PSScriptRoot 'Share.ps1'
    if (Test-Path -LiteralPath $ShareScript -PathType Leaf) {
        . $ShareScript
    }
}
$ShareCommand = Get-Command Share -CommandType Function -ErrorAction SilentlyContinue
if (!$ShareCommand -or !$ShareCommand.Parameters.ContainsKey('Folder')) {
    throw 'Load the Share function in your profile or place Share.ps1 beside publish.ps1.'
}
if ([string]::IsNullOrWhiteSpace($env:COPYPARTY_PASSWORD)) {
    throw 'Set COPYPARTY_PASSWORD before publishing. Share uses it for all four uploads.'
}

function Publish-PackFile {
    param([string]$Source, [string]$RemoteName)
    Write-Host "Uploading $RemoteName..." -ForegroundColor Cyan
    $link = & $ShareCommand -Path $Source -Folder $Folder -Name $RemoteName -Replace -ErrorAction Stop
    $expected = "/$Folder/$RemoteName"
    if (!$link -or [uri]::UnescapeDataString(([uri]$link).AbsolutePath) -cne $expected) {
        throw "Expected $expected but received '$link'. Check the server's URL reuse exclusions."
    }
    Write-Host $link -ForegroundColor Green
    return $link
}

Push-Location -LiteralPath $PSScriptRoot
try {
    foreach ($file in @($Packwiz, 'pack.toml')) {
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing $file" }
    }
    $toml = Get-Content -LiteralPath 'pack.toml' -Raw
    if ($toml -notmatch '(?m)^\s*version\s*=\s*"([^"]+)"') {
        throw 'Could not determine the version from pack.toml.'
    }
    $Version = $Matches[1]
    if ($Version -eq 'latest' -or $Version -match '[/\\:*?"<>|\x00-\x1f]') {
        throw "Invalid or reserved release version: $Version"
    }
    $Pack = "$PackName-$Version.mrpack"
    $List = "$PackName-modlist-$Version.txt"

    Write-Host "Publishing $PackName $Version" -ForegroundColor Cyan
    & $Packwiz refresh
    if ($LASTEXITCODE -ne 0) { throw 'Packwiz refresh failed.' }

    & $Packwiz mr export -o $Pack
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $Pack -PathType Leaf)) {
        throw 'Packwiz export failed.'
    }

    & $Packwiz list -v | Out-File -LiteralPath $List -Encoding utf8
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $List -PathType Leaf)) {
        throw 'Packwiz modlist generation failed.'
    }

    # Preserve the previous publisher's overwrite behavior for all four names.
    $releasePack = Publish-PackFile $Pack $Pack
    $releaseList = Publish-PackFile $List $List
    $latestList = Publish-PackFile $List "$PackName-modlist-latest.txt"
    $latestPack = Publish-PackFile $Pack "$PackName-latest.mrpack"

    Write-Host "Published $PackName $Version" -ForegroundColor Green
    Write-Host "Versioned release`n  $releasePack`n  $releaseList"
    Write-Host "Latest release`n  $latestPack`n  $latestList"
}
finally {
    Pop-Location
}
