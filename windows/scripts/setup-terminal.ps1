# Windows Terminal: the Dracula colour scheme, Iosevka Term Slab (the font
# COSMIC's terminal uses), and Ubuntu in WSL as the tab that opens by default.
#
# Windows Terminal rewrites its settings.json itself, so this merges these few
# keys into it rather than replacing the file.

. "$PSScriptRoot/../lib/common.ps1"

Write-Step 'Setting up Windows Terminal'

$settingsFile = Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'

if (Test-Path $settingsFile) {
    # PowerShell 7 reads the comments Windows Terminal allows in this file.
    $settings = Get-Content -Raw $settingsFile | ConvertFrom-Json -AsHashtable
} else {
    # Windows Terminal hasn't run yet. It fills in everything else on first start.
    New-Item -ItemType Directory -Force -Path (Split-Path $settingsFile) | Out-Null
    $settings = [ordered]@{}
}

$scheme = Get-Content -Raw (Join-Path $DotfilesRoot 'config/windows/terminal-dracula.json') | ConvertFrom-Json -AsHashtable

if (-not $settings.Contains('schemes')) { $settings['schemes'] = @() }
$settings['schemes'] = @($settings['schemes'] | Where-Object { $_['name'] -ne $scheme['name'] }) + $scheme

if (-not $settings.Contains('profiles')) { $settings['profiles'] = [ordered]@{} }
if (-not $settings['profiles'].Contains('defaults')) { $settings['profiles']['defaults'] = [ordered]@{} }
$defaults = $settings['profiles']['defaults']
$defaults['colorScheme'] = $scheme['name']
$defaults['font'] = [ordered]@{ face = 'Iosevka Term Slab'; size = 12 }

# Windows Terminal adds a profile for each WSL distro on start. If it hasn't
# seen Ubuntu yet, the default is left alone until the next run.
$ubuntu = $null
if ($settings['profiles'].Contains('list')) {
    $ubuntu = $settings['profiles']['list'] |
        Where-Object { $_.Contains('source') -and $_['source'] -match 'Wsl' -and $_['name'] -match '^Ubuntu.*24\.04' } |
        Select-Object -First 1
}
if ($ubuntu) {
    $settings['defaultProfile'] = $ubuntu['guid']
    Write-Info "Default tab: $($ubuntu['name'])"
} else {
    Write-Warn 'Windows Terminal has no Ubuntu profile yet. Open a new Windows Terminal window, then: ./install.ps1 terminal'
}

$settings | ConvertTo-Json -Depth 32 | Set-Content -Path $settingsFile -Encoding utf8NoBOM
Write-Info 'Dracula and Iosevka Term Slab applied'

exit 0
