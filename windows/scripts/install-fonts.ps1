# Installs Iosevka (Fixed Slab for the UI, Term Slab for the terminal) for the
# current user, or updates it when a new release is out. The Windows
# counterpart of install-fonts.sh.
#
#   windows/scripts/install-fonts.ps1           install, or update if out of date
#   windows/scripts/install-fonts.ps1 -Update   only update fonts already installed

param([switch]$Update)

. "$PSScriptRoot/../lib/common.ps1"

# Per-user fonts: no admin rights needed, and Windows Terminal and VS Code see them.
$folder = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
$registry = 'HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts'
# The installed version, since the font file names don't include it.
$marker = Join-Path $env:LOCALAPPDATA 'dotfiles\iosevka-version'

if ($Update -and -not (Get-ChildItem $folder -Filter '*Iosevka*' -ErrorAction SilentlyContinue)) { exit 0 }

Write-Step 'Fonts'

$repo = 'be5invis/Iosevka'
$release = Get-LatestGitHubRelease $repo
$version = $release.tag_name -replace '^v', ''

if ((Test-Path $marker) -and (Get-Content $marker -Raw).Trim() -eq $version) {
    Write-Info "Iosevka $version is up to date"
    exit 0
}

New-Item -ItemType Directory -Force -Path $folder | Out-Null

$failed = $false
foreach ($variant in 'FixedSlab', 'TermSlab') {
    # Same asset naming install-fonts.sh relies on.
    $archive = "PkgTTC-SGr-Iosevka$variant-$version.zip"
    $url = "https://github.com/$repo/releases/download/$($release.tag_name)/$archive"

    Write-Info "Downloading Iosevka $variant $version"
    try {
        $zip = Get-Download $url $archive
    } catch {
        Write-Warn "Could not download $archive."
        Write-Warn "Check the asset names at https://github.com/$repo/releases/tag/$($release.tag_name)"
        $failed = $true
        continue
    }
    $unpacked = Join-Path (Split-Path $zip) 'fonts'
    Expand-Archive -LiteralPath $zip -DestinationPath $unpacked

    foreach ($font in Get-ChildItem $unpacked -Recurse -Filter '*.ttc') {
        $dest = Join-Path $folder $font.Name
        try {
            Copy-Item $font.FullName $dest -Force
        } catch {
            # A font in use can't be replaced until you sign out.
            Write-Warn "$($font.Name) is in use; sign out and run ./install.ps1 fonts again"
            $failed = $true
            continue
        }
        Set-RegistryValue -Path $registry -Name "$($font.BaseName) (TrueType)" -Value $dest -Type String
    }
    Remove-Item -Recurse -Force (Split-Path $zip)
}

# Record the version only when both variants installed, so a failure is
# retried next time.
if (-not $failed) {
    New-Item -ItemType Directory -Force -Path (Split-Path $marker) | Out-Null
    Set-Content -Path $marker -Value $version
    Write-Info 'Fonts installed; apps that are already open pick them up after a restart'
    exit 0
}
exit 1
