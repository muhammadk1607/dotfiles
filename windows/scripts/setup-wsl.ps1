# Sets up WSL with Ubuntu 24.04 and runs ./install.sh inside it, so the
# development tools (mise, Docker, Claude Code, the WhatsApp bridge, bash
# setup) are the same as on the Linux machine.

. "$PSScriptRoot/../lib/common.ps1"

$restartNeeded = $false

Write-Step 'Windows features for WSL'

# The hypervisor platform isn't needed by WSL; it is what the Android emulator
# uses. Turning it on here means one restart covers both.
foreach ($feature in 'Microsoft-Windows-Subsystem-Linux', 'VirtualMachinePlatform', 'HypervisorPlatform') {
    $state = Get-WindowsOptionalFeature -Online -FeatureName $feature
    if ($state.State -eq 'Enabled') {
        Write-Skip $feature
        continue
    }
    Write-Info "Turning on $feature"
    $result = Enable-WindowsOptionalFeature -Online -FeatureName $feature -All -NoRestart
    if ($result.RestartNeeded) { $restartNeeded = $true }
}

Write-Step 'WSL settings (.wslconfig)'

# Mirrored networking gives WSL the same addresses as Windows: a phone on the
# LAN reaches Metro or a dev server inside WSL, and WSL reaches Windows' adb
# server on localhost. The template is copied, not linked: WSL reads it before
# any Linux filesystem exists.
$wslconfig = Join-Path $HOME '.wslconfig'
$template = Join-Path $DotfilesRoot 'config/windows/wslconfig'
if ((Test-Path $wslconfig) -and ((Get-FileHash $wslconfig).Hash -eq (Get-FileHash $template).Hash)) {
    Write-Skip '.wslconfig'
} else {
    if (Test-Path $wslconfig) {
        $backup = "$wslconfig.backup.$(Get-Date -Format yyyyMMddHHmmss)"
        Move-Item $wslconfig $backup
        Write-Warn ".wslconfig existed - backed up to $(Split-Path $backup -Leaf)"
    }
    Copy-Item $template $wslconfig
    Write-Info '.wslconfig written (takes effect when WSL next starts)'
    if (Test-WslDistro) { wsl.exe --shutdown }
}

if ($restartNeeded) { exit $RestartExitCode }

Write-Step 'WSL'

# The WSL app itself (from the Store, updated separately from Windows).
wsl.exe --status *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Info 'Installing WSL'
    wsl.exe --install --no-distribution
    if ($LASTEXITCODE -ne 0) { Write-Err 'Could not install WSL'; exit 1 }
} else {
    wsl.exe --update *> $null
}

if (Test-WslDistro) {
    Write-Skip $WslDistro
} else {
    Write-Info "Installing $WslDistro"
    wsl.exe --install --distribution $WslDistro --no-launch
    if ($LASTEXITCODE -ne 0 -or -not (Test-WslDistro)) { Write-Err "Could not install $WslDistro"; exit 1 }
}

Write-Step 'Your Linux account'

# The first normal user gets uid 1000. Ubuntu asks for one on first launch;
# if that doesn't happen (or was skipped), make one with adduser.
function Get-WslUser {
    $name = wsl.exe -d $WslDistro -u root -- getent passwd 1000 2>$null
    if ($LASTEXITCODE -eq 0 -and $name) { ($name -split ':')[0] }
}

$linuxUser = Get-WslUser
if (-not $linuxUser) {
    Write-Info 'Ubuntu starts now. If it asks, create your Linux username and password.'
    Write-Info "Once you're at a prompt, type 'exit' to carry on here."
    wsl.exe -d $WslDistro
    $linuxUser = Get-WslUser
}
if (-not $linuxUser) {
    $linuxUser = (Read-Host '    Linux username to create').Trim()
    if ($linuxUser -notmatch '^[a-z_][a-z0-9_-]*$') { Write-Err "Not a valid Linux username: $linuxUser"; exit 1 }
    wsl.exe -d $WslDistro -u root -- adduser --gecos '' $linuxUser
    wsl.exe -d $WslDistro -u root -- usermod -aG sudo $linuxUser
    $linuxUser = Get-WslUser
    if (-not $linuxUser) { Write-Err 'Could not create the Linux user'; exit 1 }
}
Write-Info "Linux user: $linuxUser"

Write-Step 'WSL distro settings (/etc/wsl.conf)'

# systemd runs Docker, Portainer and the WhatsApp bridge, as on Linux. The
# default user makes `wsl` open as you rather than root.
$wslConf = (Get-Content -Raw (Join-Path $DotfilesRoot 'config/windows/wsl.conf')) -replace '\{user\}', $linuxUser
$wslConf = $wslConf -replace "`r`n", "`n"
$current = (wsl.exe -d $WslDistro -u root -- cat /etc/wsl.conf 2>$null) -join "`n"
if ($current.Trim() -eq $wslConf.Trim()) {
    Write-Skip '/etc/wsl.conf'
} else {
    # Sent base64-encoded: piping text to wsl.exe would end lines with CRLF,
    # and WSL would read the default user as "name\r".
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($wslConf.Trim() + "`n"))
    wsl.exe -d $WslDistro -u root -- bash -c 'echo "$1" | base64 -d > /etc/wsl.conf' bash $encoded
    if ($LASTEXITCODE -ne 0) { Write-Err 'Could not write /etc/wsl.conf'; exit 1 }
    wsl.exe --terminate $WslDistro | Out-Null
    Write-Info '/etc/wsl.conf written; restarted the distro'
}

Write-Step 'The dotfiles repo inside WSL'

# A clone of its own in the Linux filesystem: working on files under /mnt/c is
# many times slower, and Linux symlinks and permissions don't survive there.
# It follows the branch this Windows copy is on.
$branch = (git -C $DotfilesRoot rev-parse --abbrev-ref HEAD 2>$null)
if (-not $branch -or $branch -eq 'HEAD') { $branch = 'main' }
$remote = 'https://github.com/muhammadk1607/dotfiles.git'

wsl.exe -d $WslDistro -- bash -c 'test -d ~/dotfiles/.git'
if ($LASTEXITCODE -eq 0) {
    Write-Info 'Updating ~/dotfiles'
    wsl.exe -d $WslDistro -- bash -c 'git -C ~/dotfiles pull --ff-only -q'
} else {
    Write-Info "Cloning into ~/dotfiles ($branch)"
    wsl.exe -d $WslDistro -- bash -c 'git clone -q --branch "$1" "$2" ~/dotfiles' bash $branch $remote
    if ($LASTEXITCODE -ne 0) { Write-Err 'Could not clone the dotfiles repo in WSL'; exit 1 }
}

Write-Step 'Running ./install.sh inside WSL'

# Interactive on purpose: it asks for your sudo password, Bitwarden login and
# GitHub sign-in, just as on Linux. Desktop steps skip themselves in WSL.
wsl.exe -d $WslDistro -- bash -c 'cd ~/dotfiles && ./install.sh'
if ($LASTEXITCODE -ne 0) {
    Write-Err 'install.sh failed inside WSL. Fix it there, then: ./install.ps1 wsl'
    exit 1
}

exit 0
