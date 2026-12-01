# Installs Claude Desktop. Claude Code, its plugins and both accounts live in
# WSL, where ./install.sh sets them up (install-claude.sh).

. "$PSScriptRoot/../lib/common.ps1"

Write-Step 'Setting up Claude Desktop'

if (-not (Install-WingetPackage 'Anthropic.Claude')) { exit 1 }
exit 0
