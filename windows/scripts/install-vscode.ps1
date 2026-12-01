# Installs VS Code and every extension in lists/vscode-extensions.txt, the
# list Linux uses too. WSL's ./install.sh puts the same list into VS Code's
# WSL server, for the extensions that run there.

. "$PSScriptRoot/../lib/common.ps1"

Write-Step 'Setting up VS Code'

if (-not (Install-WingetPackage 'Microsoft.VisualStudioCode')) { exit 1 }

Write-Step 'Installing VS Code extensions'

if (-not (Test-Command code)) {
    Write-Warn 'code is not on PATH; open a new terminal and run ./install.ps1 vscode'
    exit 0
}

# Compare case-insensitively: the marketplace treats publisher.name that way,
# and `code --list-extensions` casing does not always match the list file.
$installed = @(code --list-extensions 2>$null | ForEach-Object { $_.ToLowerInvariant() })
$status = 0
foreach ($extension in Read-List (Join-Path $DotfilesRoot 'lists/vscode-extensions.txt')) {
    if ($installed -contains $extension.ToLowerInvariant()) { continue }
    Write-Info "Installing $extension"
    code --install-extension $extension --force | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Warn "Could not install $extension"
        $status = 1
    }
}

exit $status
