# Symlinks the dotfiles that work on both platforms into your home folder, and
# links the PowerShell profile. The Windows counterpart of link-dotfiles.sh.

. "$PSScriptRoot/../lib/common.ps1"

Write-Step 'Turning on Developer Mode'

# Developer Mode lets a normal (unelevated) user create symlinks, so the links
# below keep working when tools recreate them later without admin rights.
$unlock = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
if ((Get-ItemProperty -Path $unlock -Name AllowDevelopmentWithoutDevLicense -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense -eq 1) {
    Write-Skip 'Developer Mode'
} else {
    Set-RegistryValue -Path $unlock -Name AllowDevelopmentWithoutDevLicense -Value 1
    Write-Info 'Developer Mode is on'
}

# Point $Link at $Target, moving a real file out of the way first.
function Set-Link([string]$Link, [string]$Target) {
    $item = Get-Item -LiteralPath $Link -Force -ErrorAction SilentlyContinue
    if ($item -and $item.LinkType -eq 'SymbolicLink' -and $item.Target -eq $Target) { return }

    if ($item -and -not $item.LinkType) {
        $backup = "$Link.backup.$(Get-Date -Format yyyyMMddHHmmss)"
        Move-Item -LiteralPath $Link -Destination $backup
        Write-Warn "$(Split-Path $Link -Leaf) existed - backed up to $(Split-Path $backup -Leaf)"
    } elseif ($item) {
        Remove-Item -LiteralPath $Link -Force
    }

    New-Item -ItemType Directory -Force -Path (Split-Path $Link) | Out-Null
    New-Item -ItemType SymbolicLink -Path $Link -Target $Target | Out-Null
    Write-Info (Split-Path $Link -Leaf)
}

Write-Step 'Linking dotfiles into your home folder'

# Only the files that mean the same thing on Windows. .bashrc, .irbrc and the
# rest belong to the WSL side, where ./install.sh links them.
foreach ($name in '.gitconfig', '.gitignore', '.gitmessage') {
    Set-Link (Join-Path $HOME $name) (Join-Path $DotfilesRoot "dot/$name")
}

Write-Step 'Linking the PowerShell profile'

Set-Link $PROFILE.CurrentUserCurrentHost (Join-Path $DotfilesRoot 'windows/profile.ps1')

# Machine-specific settings that should not be committed, like ~/.bash.profile.
$localProfile = Join-Path $HOME '.pwsh.profile.ps1'
if (-not (Test-Path $localProfile)) {
    Copy-Item (Join-Path $DotfilesRoot 'templates/pwsh.profile.ps1') $localProfile
    Write-Info '.pwsh.profile.ps1 (local copy, not tracked)'
}

exit 0
