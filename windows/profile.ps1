# PowerShell profile for Windows: the Windows counterpart of dot/.bashrc.
# Linked to $PROFILE by install.ps1's dotfiles step.
#
# Sections:
#   01. General ..... history and the prompt
#   02. Aliases ..... the .bashrc aliases that make sense on Windows
#   03. Functions ... helper functions, including `update`
#   04. Environment . PATH and shell integrations
#
# Development tools live in WSL. The commands below that use them (pnpm,
# docker, agy, claude-work) run there, in the folder you are in.

# Commands keep their .bashrc names (ssh-backup, git-open), not Verb-Noun ones.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
param()

# The repo this file lives in. $PROFILE is a symlink into it; fall back to
# ~/dotfiles if something replaced the link with a copy.
$Dotfiles = Split-Path (Split-Path ((Get-Item $PSCommandPath).Target ?? $PSCommandPath))
if (-not (Test-Path (Join-Path $Dotfiles 'install.ps1'))) { $Dotfiles = Join-Path $HOME 'dotfiles' }

$WslDistro = 'Ubuntu-24.04'

##############################################################################
# 01. General                                                                #
##############################################################################

if (Get-Module -ListAvailable PSReadLine) {
    Set-PSReadLineOption -MaximumHistoryCount 100000 -HistoryNoDuplicates
}

$env:EDITOR = 'code -w'
$env:VISUAL = $env:EDITOR

# The same prompt as .bashrc:
#   +-[user @ host]-[path]-[branch]
#   +-[$]->
# drawn with box characters, and coloured the same way.
function prompt {
    $e = [char]27
    $frame = "$e[0;36m"
    $yellow = "$e[1;33m"
    $purple = "$e[1;34m"
    $white = "$e[1;37m"
    $reset = "$e[0m"
    $h = [char]0x2500   # horizontal line
    $top = [char]0x250C # top corner
    $bottom = [char]0x2514
    $arrow = [char]0x203A

    $path = $ExecutionContext.SessionState.Path.CurrentLocation.Path
    if ($path.StartsWith($HOME, [StringComparison]::OrdinalIgnoreCase)) { $path = '~' + $path.Substring($HOME.Length) }

    $git = ''
    $branch = git symbolic-ref --short -q HEAD 2>$null
    if ($branch) {
        $status = git status --porcelain 2>$null
        if (-not $status) {
            $git = "-[$e[0;32m$branch$reset$frame]"
        } elseif ($status | Where-Object { $_ -match '^[MADRC]' }) {
            $git = "-[$e[0;33m$branch$reset$frame]"
        } else {
            $git = "-[$e[0;31m$branch*$reset$frame]"
        }
    }

    $user = [Environment]::UserName
    $machine = [Environment]::MachineName.ToLower()
    "`n$frame$top$h[$reset$yellow$user$reset$frame @ $reset$yellow$machine$reset$frame]$h[$reset$purple$path$reset$frame]$git$reset`n" +
        "$frame$bottom$h[$reset$white`$$reset$frame]$h$arrow $reset"
}

##############################################################################
# 02. Aliases                                                                #
##############################################################################

# PowerShell's built-in ls, cat and copy aliases would win over the functions.
foreach ($name in 'ls', 'cat', 'copy') {
    if (Test-Path "Alias:$name") { Remove-Item "Alias:$name" -Force }
}

function ll { eza -al --group-directories-first --icons @args }
function la { eza -a --group-directories-first --icons @args }
function l { eza --group-directories-first --icons @args }
function lt { eza --tree --level=2 --icons @args }
function ls { eza @args }

function bat { bat.exe --paging=never --theme=Dracula @args }
function cat { bat.exe --plain --paging=never @args }

Set-Alias pbcopy Set-Clipboard
Set-Alias pbpaste Get-Clipboard
function copy([string]$Path) { Get-Content -Raw $Path | Set-Clipboard }
function open { Invoke-Item @args }

function ssh-hosts {
    Select-String -Path (Join-Path $HOME '.ssh/config') -Pattern '^Host ([^*]+)$' |
        ForEach-Object { $_.Matches[0].Groups[1].Value }
}
function git-open { gh repo view --web @args }

# Run a command in WSL, in the folder you are in, through an interactive bash
# so .bashrc (mise, aliases) is loaded. Arguments arrive as "$@" unchanged.
# (The parameter has an unlikely name so that flags meant for the command,
# like -C, aren't taken as this function's.)
function Invoke-Wsl([string]$WslCommandLine) {
    wsl.exe -d $WslDistro -- bash -ic "$WslCommandLine `"`$@`"" bash @args
}

function pn { Invoke-Wsl pnpm @args }
function pnx { Invoke-Wsl 'pnpm dlx' @args }
function dc { Invoke-Wsl 'docker compose' @args }
function ag { Invoke-Wsl 'agy --dangerously-skip-permissions' @args }
function claude-work { Invoke-Wsl claude-work @args }

##############################################################################
# 03. Functions                                                              #
##############################################################################

# Update everything this machine installs: Windows apps, then WSL (through its
# own `update`). The install scripts called with -Update only touch what is
# already installed, so this is safe on a machine that skipped some steps.
function update {
    Write-Host '> dotfiles'
    git -C $Dotfiles pull --ff-only

    Write-Host '> winget'
    winget upgrade --all --silent --accept-package-agreements --accept-source-agreements --disable-interactivity

    # Not on winget, so winget never updates these.
    Write-Host '> apps outside winget'
    & (Join-Path $Dotfiles 'windows/scripts/install-apps.ps1') -Update # RustDesk, Spotifast, ZapFast
    & (Join-Path $Dotfiles 'windows/scripts/install-fonts.ps1') -Update
    & (Join-Path $Dotfiles 'windows/scripts/setup-android.ps1') -Update

    Write-Host '> wsl'
    wsl.exe --update
    wsl.exe -d $WslDistro -- bash -ic 'git -C ~/dotfiles pull --ff-only && update'
}

# Mirror ~/.ssh into Bitwarden. ~/.ssh lives in WSL; the ssh step copies it here.
function ssh-backup { Invoke-Wsl ssh-backup @args }

# Make a directory and move into it.
function mkcdir([string]$Path) {
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    Set-Location $Path
}

# Kill whatever is listening on a TCP port.
function killport([int]$Port) {
    if (-not $Port) { Write-Host 'Usage: killport <port>'; return }
    $owners = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty OwningProcess -Unique
    if (-not $owners) { Write-Host "Nothing is listening on port $Port"; return }
    $owners | ForEach-Object { Stop-Process -Id $_ -Force }
}

# Local IPv4 addresses.
function local_ip {
    Get-NetIPAddress -AddressFamily IPv4 -PrefixOrigin Dhcp, Manual -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike '127.*' } |
        ForEach-Object { "$($_.InterfaceAlias): $($_.IPAddress)" }
}

function public_ip { (Invoke-RestMethod https://ipinfo.io/ip).Trim() }

##############################################################################
# 04. Environment                                                            #
##############################################################################

if (Get-Command zoxide -ErrorAction SilentlyContinue) {
    Invoke-Expression (& { (zoxide init powershell | Out-String) })
}

# Machine-specific settings that should not be committed.
$localProfile = Join-Path $HOME '.pwsh.profile.ps1'
if (Test-Path $localProfile) { . $localProfile }
