# Copies ~/.ssh from WSL into %USERPROFILE%\.ssh, for git on Windows and VS
# Code's Remote-SSH. WSL restores ~/.ssh from Bitwarden (restore-ssh.sh), so
# the Bitwarden code stays in one place.
#
#   windows/scripts/copy-ssh.ps1          copy files that are missing here
#   windows/scripts/copy-ssh.ps1 -Force   also replace files that differ,
#                                         keeping the local copy as *.backup.<date>

param([switch]$Force)

. "$PSScriptRoot/../lib/common.ps1"

Write-Step 'Copying ~/.ssh from WSL'

if (-not (Test-WslDistro)) {
    Write-Warn "$WslDistro isn't installed; run ./install.ps1 wsl first"
    exit 0
}

$linuxHome = (wsl.exe -d $WslDistro -- bash -c 'echo $HOME' | Select-Object -First 1).Trim()
$source = "\\wsl.localhost\$WslDistro$($linuxHome -replace '/', '\')\.ssh"
if (-not (Test-Path $source)) {
    Write-Warn "WSL has no ~/.ssh yet; run ./install.sh ssh-restore inside WSL first"
    exit 0
}

$target = Join-Path $HOME '.ssh'
New-Item -ItemType Directory -Force -Path $target | Out-Null

# Only you may read the files. OpenSSH for Windows refuses a private key that
# anyone else can, the way ssh on Linux refuses one that isn't 0600.
function Protect-File([string]$Path) {
    icacls $Path /inheritance:r /grant:r "${env:USERNAME}:(F)" | Out-Null
}

# Same files restore-ssh.sh restores: no dotfiles, backups or subdirectories.
$files = Get-ChildItem -LiteralPath $source -File |
    Where-Object { $_.Name -notlike '.*' -and $_.Name -notlike '*.backup.*' -and $_.Name -ne 'known_hosts.old' }

foreach ($file in $files) {
    $dest = Join-Path $target $file.Name
    if (Test-Path $dest) {
        if ((Get-FileHash $dest).Hash -eq (Get-FileHash $file.FullName).Hash) { continue }
        if (-not $Force) {
            Write-Warn "$($file.Name) differs from WSL's; keeping this one (use -Force to replace it)"
            continue
        }
        $backup = "$dest.backup.$(Get-Date -Format yyyyMMddHHmmss)"
        Move-Item $dest $backup
        Write-Info "Kept the old $($file.Name) as $(Split-Path $backup -Leaf)"
    }
    Copy-Item -LiteralPath $file.FullName -Destination $dest
    Protect-File $dest
    Write-Info $file.Name
}

exit 0
