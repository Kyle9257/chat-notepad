$ErrorActionPreference = "Stop"

if (!$env:LOCALAPPDATA) {
    throw "LOCALAPPDATA is not defined."
}

$manifestPath = Join-Path $PSScriptRoot "release.json"
$sourceExecutable = Join-Path $PSScriptRoot "chat-notepad.exe"
$sourceLauncher = Join-Path $PSScriptRoot "chat-notepad.cmd"
if (!(Test-Path $manifestPath) -or !(Test-Path $sourceExecutable) -or !(Test-Path $sourceLauncher)) {
    throw "Run this installer from the extracted portable package folder."
}

$release = Get-Content $manifestPath -Raw | ConvertFrom-Json
$version = [string]$release.version
if ($release.name -ne "chat-notepad" -or $release.architecture -ne "x64" -or $version -notmatch '^\d+\.\d+\.\d+$') {
    throw "The package manifest is invalid or unsupported."
}

$installRoot = Join-Path $env:LOCALAPPDATA "ChatNotepad"
$versions = Join-Path $installRoot "versions"
$versionRoot = Join-Path $versions $version
$activePath = Join-Path $installRoot "active.txt"
New-Item -ItemType Directory -Path $versions -Force | Out-Null

if (Test-Path $versionRoot) {
    if (!(Test-Path (Join-Path $versionRoot "chat-notepad.exe"))) {
        throw "The existing installation for version $version is incomplete."
    }
} else {
    $staging = Join-Path $versions (".staging-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $staging | Out-Null
    try {
        Get-ChildItem -LiteralPath $PSScriptRoot -Force | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $staging -Recurse
        }
        if (!(Test-Path (Join-Path $staging "chat-notepad.exe"))) {
            throw "The staged package is missing chat-notepad.exe."
        }
        Move-Item -LiteralPath $staging -Destination $versionRoot
    } finally {
        if (Test-Path $staging) {
            Remove-Item -LiteralPath $staging -Recurse -Force
        }
    }
}

Copy-Item -LiteralPath (Join-Path $versionRoot "chat-notepad.cmd") -Destination (Join-Path $installRoot "chat-notepad.cmd") -Force
$activeTemp = Join-Path $installRoot (".active-" + [guid]::NewGuid().ToString("N") + ".tmp")
Set-Content -Path $activeTemp -Value $version -Encoding Ascii
Move-Item -LiteralPath $activeTemp -Destination $activePath -Force

Write-Output "Installed Chat Notepad $version. Previous versions remain available in $versions."
Write-Output "Launcher: $(Join-Path $installRoot 'chat-notepad.cmd')"
