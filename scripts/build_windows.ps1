param(
    [switch]$ArchiveOnly
)

$ErrorActionPreference = "Stop"

$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$python = Join-Path $root ".venv\Scripts\python.exe"
$project = Get-Content (Join-Path $root "pyproject.toml") -Raw
if ($project -notmatch '(?m)^version\s*=\s*"([^"]+)"') {
    throw "Could not read the project version from pyproject.toml."
}
$version = $Matches[1]
if ($version -notmatch '^\d+\.\d+\.\d+$') {
    throw "The project version must use MAJOR.MINOR.PATCH for portable packages."
}

$outputRoot = Join-Path $root "dist\build-$version"
$bundle = Join-Path $outputRoot "chat-notepad"
$archive = Join-Path $root "dist\chat-notepad-windows-x64-$version.zip"

if (!(Test-Path $python)) {
    throw "Create the project environment first: python -m venv .venv"
}
if (Test-Path $archive) {
    throw "Output already exists: $archive"
}

$architecture = & $python -c "import struct; print(struct.calcsize('P') * 8)"
if ($LASTEXITCODE -ne 0) {
    throw "Could not detect the Python architecture."
}
if ($architecture.Trim() -ne "64") {
    throw "Build with a 64-bit Python environment."
}

$dist = $outputRoot
$work = Join-Path $root "build\pyinstaller-$version"
$spec = Join-Path $root "build\pyinstaller-spec-$version"
$entry = Join-Path $root "tools\chat_notepad_entry.py"

if ($ArchiveOnly) {
    if (!(Test-Path (Join-Path $bundle "chat-notepad.exe"))) {
        throw "The existing package build is missing: $bundle"
    }
} else {
    if (Test-Path $bundle) {
        throw "Output already exists: $bundle. Use -ArchiveOnly to package the existing build."
    }
    & $python -m PyInstaller --version
    if ($LASTEXITCODE -ne 0) {
        throw 'Install the build extra first: .venv\Scripts\python.exe -m pip install -e .[build]'
    }

    & $python -m PyInstaller `
        --noconfirm `
        --onedir `
        --name chat-notepad `
        --distpath $dist `
        --workpath $work `
        --specpath $spec `
        --paths (Join-Path $root "src") `
        --collect-all PySide6 `
        --collect-data chat_notepad `
        $entry
    if ($LASTEXITCODE -ne 0) {
        throw "PyInstaller failed with exit code $LASTEXITCODE."
    }

    if (!(Test-Path (Join-Path $bundle "chat-notepad.exe"))) {
        throw "The packaged CLI executable was not produced."
    }

    Copy-Item (Join-Path $root "LICENSE") (Join-Path $bundle "LICENSE")
    Copy-Item (Join-Path $PSScriptRoot "install_portable.ps1") (Join-Path $bundle "install_portable.ps1")
    Copy-Item (Join-Path $PSScriptRoot "chat-notepad.cmd") (Join-Path $bundle "chat-notepad.cmd")
    $release = [ordered]@{
        name = "chat-notepad"
        version = $version
        architecture = "x64"
    }
    $release | ConvertTo-Json -Compress | Set-Content -Path (Join-Path $bundle "release.json") -Encoding Ascii
}

$archiveTool = Join-Path $root "tools\archive_portable.py"
& $python $archiveTool $bundle $archive
if ($LASTEXITCODE -ne 0) {
    throw "Creating the portable ZIP failed with exit code $LASTEXITCODE."
}
Write-Output "Created portable package: $archive"
