<#
.SYNOPSIS
    Builds and packages a lab release of Zed, and optionally publishes it on GitHub.

.DESCRIPTION
    Builds zed.exe and the zed CLI in release mode as the "preview" channel with
    auto-update disabled, so the build can run next to official Zed and never replaces
    itself with an official release. Packages them into
    target\lab-release\zed-<tag>-windows-x64.zip.

    With -Publish, creates the GitHub release <tag> on the fork and uploads the zip.
    Run from the repo root in a normal PowerShell window; the script sets up the Visual
    Studio build environment itself.

.EXAMPLE
    .\script\lab-release.ps1 -Tag lab-v1.32.0-1
    .\script\lab-release.ps1 -Tag lab-v1.32.0-1 -SkipBuild -Publish
#>
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^lab-v\d+\.\d+\.\d+-\d+$')]
    [string]$Tag,
    [switch]$SkipBuild,
    [switch]$Publish
)

$ErrorActionPreference = 'Stop'
$repo = 'MrBones1102/zed'
$repoRoot = Resolve-Path "$PSScriptRoot\.."
Set-Location $repoRoot

$branch = git branch --show-current
if ($branch -ne 'lab/main') {
    throw "Releases are built from lab/main, but the current branch is '$branch'."
}
if (git status --porcelain --untracked-files=no) {
    throw 'There are uncommitted changes. Commit or stash them first.'
}

if (-not $SkipBuild) {
    $vs = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools'
    Import-Module "$vs\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"
    Enter-VsDevShell -VsInstallPath $vs -Arch amd64 -HostArch amd64 -SkipAutomaticLocation | Out-Null
    Set-Location $repoRoot
    $env:Path = "$env:USERPROFILE\.cargo\bin;" + $env:Path

    # Preview channel: its own app identity and history, so it coexists with official Zed.
    $env:ZED_RELEASE_CHANNEL = 'preview'
    # Compiled in: disables auto-update, which would otherwise install official Zed over this build.
    $env:ZED_UPDATE_EXPLANATION = "This is the lab build of Zed. Get new versions from https://github.com/$repo/releases"

    cargo build --release -p zed -p cli
    if ($LASTEXITCODE -ne 0) { throw 'cargo build failed.' }
}

$staging = Join-Path $repoRoot 'target\lab-release\Zed'
$zip = Join-Path $repoRoot "target\lab-release\zed-$Tag-windows-x64.zip"
Remove-Item -Recurse -Force $staging -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force "$staging\bin" | Out-Null
Copy-Item 'target\release\zed.exe' "$staging\Zed.exe"
Copy-Item 'target\release\cli.exe' "$staging\bin\zed.exe"
Copy-Item 'LAB_BASE.md' "$staging\LAB_BASE.md"
Copy-Item 'script\lab-register.ps1' "$staging\lab-register.ps1"

# Without its own conpty.dll, Zed falls back to the ConPTY built into Windows 10, which
# drops mouse-mode requests: the mouse wheel and in-app selection stop working in the terminal.
# crates/zed/build.rs is meant to provide these files but its extraction can fail with only a
# cargo warning, so fetch the same package here and fail loudly if anything is missing.
$conptyUrl = Select-String -Path 'crates\zed\build.rs' -Pattern '"(https://[^"]+ConPTY[^"]+\.nupkg)"' |
    Select-Object -First 1 | ForEach-Object { $_.Matches[0].Groups[1].Value }
if (-not $conptyUrl) { throw 'Could not find the ConPTY package URL in crates\zed\build.rs.' }
$conptyDir = Join-Path $repoRoot 'target\lab-release\conpty'
$conptyPackage = Join-Path $repoRoot 'target\lab-release\conpty.nupkg'
Remove-Item -Recurse -Force $conptyDir -ErrorAction SilentlyContinue
$ProgressPreference = 'SilentlyContinue'
Invoke-WebRequest -Uri $conptyUrl -OutFile $conptyPackage
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::ExtractToDirectory($conptyPackage, $conptyDir)
$conptyDll = Join-Path $conptyDir 'runtimes\win-x64\native\conpty.dll'
$openConsole = Join-Path $conptyDir 'build\native\runtimes\x64\OpenConsole.exe'
foreach ($file in $conptyDll, $openConsole) {
    if (-not (Test-Path $file)) { throw "The ConPTY package from $conptyUrl has no $file." }
}
# Same layout as the official installer (script/bundle-windows.ps1), plus a copy beside conpty.dll.
New-Item -ItemType Directory -Force "$staging\x64" | Out-Null
Copy-Item $conptyDll "$staging\conpty.dll"
Copy-Item $openConsole "$staging\x64\OpenConsole.exe"
Copy-Item $openConsole "$staging\OpenConsole.exe"

Compress-Archive -Path "$staging\*" -DestinationPath $zip -Force
Write-Output "Packaged $zip ($([math]::Round((Get-Item $zip).Length / 1MB)) MB)"

if ($Publish) {
    $gh = 'C:\Program Files\GitHub CLI\gh.exe'
    $commit = git rev-parse HEAD
    $notesFile = Join-Path $repoRoot "target\lab-release\notes-$Tag.md"
    if (-not (Test-Path $notesFile)) {
        throw "Write the release notes to $notesFile first."
    }
    & $gh release create $Tag $zip --repo $repo --target $commit --title "Zed lab build $Tag" --notes-file $notesFile
    if ($LASTEXITCODE -ne 0) { throw 'gh release create failed.' }
}
