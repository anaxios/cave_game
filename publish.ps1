
$ErrorActionPreference = "Stop"

# ==========================================
# Configuration
# ==========================================

$Packwiz = Join-Path $PSScriptRoot "packwiz.exe"
$PackName = "cave_game"
$UploadUrl = "https://share.daedalist.net/cave_game"
$Password = $env:COPYPARTY_PASSWORD

# ==========================================
# Preflight checks
# ==========================================

Set-Location $PSScriptRoot

if ([string]::IsNullOrWhiteSpace($Password)) {
    throw "COPYPARTY_PASSWORD environment variable is not set."
}

if (!(Test-Path -LiteralPath $Packwiz)) {
    throw "Could not find packwiz.exe."
}

if (!(Test-Path -LiteralPath "pack.toml")) {
    throw "Could not find pack.toml."
}

if (!(Get-Command curl.exe -ErrorAction SilentlyContinue)) {
    throw "Could not find curl.exe."
}

# ==========================================
# Read modpack version
# ==========================================

$PackToml = Get-Content "pack.toml" -Raw

if ($PackToml -match '(?m)^version\s*=\s*"([^"]+)"') {
    $Version = $Matches[1]
} else {
    throw "Could not determine modpack version."
}

# ==========================================
# Generate filenames
# ==========================================

$VersionedFile = "$PackName-$Version.mrpack"
$LatestFile = "$PackName-latest.mrpack"

$VersionedModlist = "$PackName-modlist-$Version.txt"
$LatestModlist = "$PackName-modlist-latest.txt"

Write-Host ""
Write-Host "Publishing $PackName version $Version" -ForegroundColor Cyan
Write-Host ""

# ==========================================
# Refresh Packwiz index
# ==========================================

Write-Host "Refreshing Packwiz index..." -ForegroundColor Cyan

& $Packwiz refresh

if ($LASTEXITCODE -ne 0) {
    throw "Packwiz refresh failed."
}

# ==========================================
# Export modpack
# ==========================================

Write-Host ""
Write-Host "Exporting $VersionedFile..." -ForegroundColor Cyan

& $Packwiz mr export -o $VersionedFile

if ($LASTEXITCODE -ne 0) {
    throw "Packwiz export failed."
}

if (!(Test-Path -LiteralPath $VersionedFile)) {
    throw "Exported modpack file not found."
}

# ==========================================
# Generate modlist
# ==========================================

Write-Host ""
Write-Host "Generating $VersionedModlist..." -ForegroundColor Cyan

& $Packwiz list -v |
    Out-File -FilePath $VersionedModlist -Encoding utf8

if ($LASTEXITCODE -ne 0) {
    throw "Packwiz modlist generation failed."
}

if (!(Test-Path -LiteralPath $VersionedModlist)) {
    throw "Generated modlist file not found."
}

# ==========================================
# Copyparty upload function
# ==========================================

function Send-Modpack {
    param (
        [string]$LocalFile,
        [string]$RemoteName
    )

    $EncodedName = [uri]::EscapeDataString($RemoteName)
    $Destination = "$UploadUrl/$EncodedName"

    $CurlArgs = @(
        "--fail"
        "--show-error"
        "--progress-bar"
        "--header", "replace: 1"
        "--header", "PW: $Password"
        "--upload-file", $LocalFile
        $Destination
    )

    Write-Host ""
    Write-Host "Uploading $RemoteName..." -ForegroundColor Cyan

    & curl.exe @CurlArgs

    if ($LASTEXITCODE -ne 0) {
        throw "Upload failed: $RemoteName"
    }

    Write-Host "Uploaded successfully." -ForegroundColor Green
}

# ==========================================
# Upload versioned releases
# ==========================================

Send-Modpack $VersionedFile $VersionedFile
Send-Modpack $VersionedModlist $VersionedModlist

# ==========================================
# Upload latest releases
# ==========================================

Send-Modpack $VersionedFile $LatestFile
Send-Modpack $VersionedModlist $LatestModlist

# ==========================================
# Publication summary
# ==========================================

Write-Host ""
Write-Host "==========================================" -ForegroundColor Green
Write-Host " Publication complete!" -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Green
Write-Host ""
Write-Host "Modpack: $PackName"
Write-Host "Version: $Version"
Write-Host ""
Write-Host "Versioned release:"
Write-Host "  $UploadUrl/$VersionedFile"
Write-Host "  $UploadUrl/$VersionedModlist"
Write-Host ""
Write-Host "Latest release:"
Write-Host "  $UploadUrl/$LatestFile"
Write-Host "  $UploadUrl/$LatestModlist"
Write-Host ""
