# Installs the Antigravity IDE. The `agy` CLI and the mattpocock skills mirrored
# into it live in WSL, where ./install.sh sets them up (install-antigravity.sh).

. "$PSScriptRoot/../lib/common.ps1"

Write-Step 'Setting up Antigravity'

if (-not (Install-WingetPackage 'Google.Antigravity')) { exit 1 }
exit 0
