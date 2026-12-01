# Installs everything in lists/winget-packages.txt, then the apps that are
# only published as .msi files on GitHub releases.
#
#   windows/scripts/install-apps.ps1           install missing apps, update the GitHub ones
#   windows/scripts/install-apps.ps1 -Update   only update GitHub apps already installed
#                                              (winget upgrade --all covers the rest)

param([switch]$Update)

. "$PSScriptRoot/../lib/common.ps1"

$status = 0

if (-not $Update) {
    Write-Step 'Installing apps with winget'
    foreach ($id in Read-List (Join-Path $DotfilesRoot 'lists/winget-packages.txt')) {
        if (-not (Install-WingetPackage $id)) { $status = 1 }
    }
}

Write-Step 'GitHub release MSIs'

# Not on winget, so `winget upgrade` never updates them; `update` runs this
# with -Update instead. Each Name is matched against the installed apps list.
$githubApps = @(
    @{ Name = 'RustDesk'; Repo = 'rustdesk/rustdesk'; Asset = 'rustdesk-*-x86_64.msi' }
    @{ Name = 'Spotifast'; Repo = 'crmne/spotifast'; Asset = 'spotifast-*-x86_64-pc-windows-msvc.msi' }
    @{ Name = 'ZapFast'; Repo = 'crmne/zapfast'; Asset = 'zapfast-*-x86_64-pc-windows-msvc.msi' }
)
foreach ($app in $githubApps) {
    try {
        if (-not (Install-GitHubMsi @app -Update:$Update)) { $status = 1 }
    } catch {
        Write-Warn "Could not install or update $($app.Name): $($_.Exception.Message)"
        $status = 1
    }
}

# Add the Dracula palette from config/, and select it only when the app has no
# settings yet, so a later choice in the app sticks. Same as install-apps.sh;
# on Windows the apps keep their config in %APPDATA%\paolino\<name>\config.
function Install-DraculaTheme([string]$Name) {
    $dir = Join-Path $env:APPDATA "paolino\$Name\config"
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'themes') | Out-Null
    Copy-Item (Join-Path $DotfilesRoot "config/$Name/themes/Dracula.json") (Join-Path $dir 'themes/Dracula.json') -Force
    $settings = Join-Path $dir 'settings.json'
    if (-not (Test-Path $settings)) {
        Set-Content -Path $settings -Value '{ "custom_theme": "Dracula.json" }' -Encoding utf8NoBOM
        Write-Info "Selected the Dracula theme for $Name"
    }
}

if (-not $Update) {
    Install-DraculaTheme 'spotifast'
    Install-DraculaTheme 'zapfast'
}

exit $status
