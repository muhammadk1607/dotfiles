# Copies the wallpapers into Pictures\wallpapers. The settings step sets the
# one COSMIC uses as the desktop background.

. "$PSScriptRoot/../lib/common.ps1"

Write-Step 'Installing wallpapers'

$target = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'wallpapers'
New-Item -ItemType Directory -Force -Path $target | Out-Null
Copy-Item -Path (Join-Path $DotfilesRoot 'wallpapers/*') -Destination $target -Force
Write-Info "Copied to $target"

exit 0
