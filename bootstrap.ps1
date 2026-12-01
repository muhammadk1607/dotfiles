# Starts a fresh Windows 11 machine off. Run it from any PowerShell window:
#
#   irm https://raw.githubusercontent.com/muhammadk1607/dotfiles/main/bootstrap.ps1 | iex
#
# It lets your user run local scripts, installs Git and PowerShell 7 with
# winget, clones this repo to ~/dotfiles, and hands over to install.ps1 (which
# asks for admin rights once).
#
# It runs under the Windows PowerShell 5.1 that Windows ships, so it sticks to
# what 5.1 understands and is kept ASCII-only. Set DOTFILES_BRANCH to clone a
# branch other than main.

& {
    $ErrorActionPreference = 'Stop'
    $repo = 'https://github.com/muhammadk1607/dotfiles.git'
    $branch = if ($env:DOTFILES_BRANCH) { $env:DOTFILES_BRANCH } else { 'main' }
    $target = Join-Path $HOME 'dotfiles'

    function Write-Step([string]$Message) { Write-Host "`n==> $Message" -ForegroundColor Green }

    function Update-SessionPath {
        $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
        $user = [Environment]::GetEnvironmentVariable('Path', 'User')
        $env:Path = "$machine;$user"
    }

    Write-Step 'Allowing local scripts to run (for your user only)'
    # RemoteSigned: scripts you have on disk run; downloaded ones must be signed.
    $policy = Get-ExecutionPolicy -Scope CurrentUser
    if ($policy -ne 'RemoteSigned' -and $policy -ne 'Unrestricted' -and $policy -ne 'Bypass') {
        Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force
    }

    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw 'winget is missing. Update "App Installer" from the Microsoft Store, then run this again.'
    }

    foreach ($package in @(
            @{ Id = 'Git.Git'; Command = 'git' },
            @{ Id = 'Microsoft.PowerShell'; Command = 'pwsh' }
        )) {
        if (Get-Command $package.Command -ErrorAction SilentlyContinue) { continue }
        Write-Step "Installing $($package.Id)"
        winget install --exact --id $package.Id --silent --accept-package-agreements --accept-source-agreements
        Update-SessionPath
        if (-not (Get-Command $package.Command -ErrorAction SilentlyContinue)) {
            throw "Installing $($package.Id) failed"
        }
    }

    if (Test-Path (Join-Path $target '.git')) {
        Write-Step "Updating $target"
        git -C $target pull --ff-only
    } else {
        Write-Step "Cloning the dotfiles into $target ($branch)"
        git clone --branch $branch $repo $target
        if ($LASTEXITCODE -ne 0) { throw 'git clone failed' }
    }

    Write-Step 'Starting install.ps1 in PowerShell 7'
    Set-Location $target
    pwsh -NoProfile -ExecutionPolicy Bypass -File (Join-Path $target 'install.ps1')
}
