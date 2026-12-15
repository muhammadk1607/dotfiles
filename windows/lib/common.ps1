# Shared helpers for every Windows script in this repository.
# Dot-source it, don't run it:
#   . "$PSScriptRoot/../lib/common.ps1"
#
# The Windows counterpart of lib/common.sh. Kept ASCII-only so Windows
# PowerShell 5.1 can read it too.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The repository root, wherever the scripts are run from.
$script:DotfilesRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path

# The Linux that runs inside WSL. Same release as Pop!_OS 24.04, so the apt
# lists and scripts work there unchanged.
$script:WslDistro = 'Ubuntu-24.04'

# Exit code a step returns when Windows must restart before it can finish.
# install.ps1 then arranges to resume after the restart. 3010 is the code
# Windows installers use for "restart required".
$script:RestartExitCode = 3010

# wsl.exe writes UTF-16 unless told otherwise, which breaks string matching.
$env:WSL_UTF8 = '1'

function Write-Step([string]$Message) { Write-Host "`n==> $Message" -ForegroundColor Green }
function Write-Info([string]$Message) { Write-Host "    . $Message" -ForegroundColor Cyan }
function Write-Warn([string]$Message) { Write-Host "    ! $Message" -ForegroundColor Yellow }
function Write-Err([string]$Message) { Write-Host "    x $Message" -ForegroundColor Red }
function Write-Skip([string]$Message) { Write-Host "    . $Message - already present, skipping" -ForegroundColor Cyan }

# Is this command on PATH?
function Test-Command([string]$Name) {
    [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Re-read PATH from the registry, so a tool installed a moment ago (by winget,
# say) can be run without opening a new shell.
function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

# Add a folder to the user's PATH for good, and to this session.
function Add-UserPath([string]$Folder) {
    $current = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @($current -split ';' | Where-Object { $_ })
    if ($parts -notcontains $Folder) {
        [Environment]::SetEnvironmentVariable('Path', (($parts + $Folder) -join ';'), 'User')
    }
    if (($env:Path -split ';') -notcontains $Folder) { $env:Path = "$env:Path;$Folder" }
}

# Set a user environment variable for good, and in this session.
function Set-UserEnv([string]$Name, [string]$Value) {
    [Environment]::SetEnvironmentVariable($Name, $Value, 'User')
    Set-Item -Path "Env:$Name" -Value $Value
}

# Entries from a list file, without blank lines and # comments. Same format
# as lib/common.sh's read_list, so the shared lists work for both.
function Read-List([string]$Path) {
    foreach ($line in Get-Content -LiteralPath $Path) {
        $entry = ($line -replace '#.*', '').Trim()
        if ($entry) { $entry }
    }
}

# Is this winget package installed?
function Test-WingetPackage([string]$Id) {
    $null = winget list --exact --id $Id --accept-source-agreements --disable-interactivity 2>$null
    $LASTEXITCODE -eq 0
}

# Install a winget package only if it is missing. Returns $true on success.
function Install-WingetPackage([string]$Id) {
    if (Test-WingetPackage $Id) {
        Write-Skip $Id
        return $true
    }
    Write-Info "Installing $Id"
    winget install --exact --id $Id --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
    # 0x8A15002B: already installed (winget list can miss apps that were
    # installed outside winget but match its manifest).
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne -1978335189) {
        Write-Warn "Could not install $Id (winget exit code $LASTEXITCODE)"
        return $false
    }
    Update-SessionPath
    $true
}

# The newest release of a GitHub repo: its tag and assets.
function Get-LatestGitHubRelease([string]$Repo) {
    $headers = @{ 'User-Agent' = 'dotfiles' }
    if ($env:GITHUB_TOKEN) { $headers.Authorization = "Bearer $env:GITHUB_TOKEN" }
    Invoke-RestMethod -Headers $headers -Uri "https://api.github.com/repos/$Repo/releases/latest"
}

# Download a URL to a file in a fresh temp folder, and return the file's path.
function Get-Download([string]$Url, [string]$FileName) {
    $dir = Join-Path ([IO.Path]::GetTempPath()) ("dotfiles-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $dir | Out-Null
    $file = Join-Path $dir $FileName
    # The progress bar slows Invoke-WebRequest down by an order of magnitude.
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -Uri $Url -OutFile $file -UseBasicParsing
    $file
}

# The installed version of an app, from the uninstall entries Windows keeps,
# matched on its display name. Nothing if it is not installed.
function Get-InstalledVersion([string]$DisplayName) {
    $keys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $entry = Get-ItemProperty -Path $keys -ErrorAction SilentlyContinue |
        Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName -like "$DisplayName*" } |
        Select-Object -First 1
    if ($entry -and $entry.PSObject.Properties['DisplayVersion']) { $entry.DisplayVersion }
}

# Install or update an app published as an .msi on GitHub releases. Such apps
# aren't on winget, so `winget upgrade` never sees a newer version.
#   -Asset    a wildcard for the release asset, e.g. 'rustdesk-*-x86_64.msi'
#   -Update   only update an app that is already installed
# When the release has a checksums.txt, the download is verified against it.
function Install-GitHubMsi {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Repo,
        [Parameter(Mandatory)][string]$Asset,
        [switch]$Update
    )
    $installed = Get-InstalledVersion $Name
    if (-not $installed -and $Update) { return $true }

    $release = Get-LatestGitHubRelease $Repo
    $version = $release.tag_name -replace '^v', ''
    if ($installed -and ($installed -eq $version -or $installed.StartsWith("$version."))) {
        Write-Info "$Name $installed is up to date"
        return $true
    }

    $msi = $release.assets | Where-Object { $_.name -like $Asset } | Select-Object -First 1
    if (-not $msi) {
        Write-Warn "No asset matching $Asset in $Repo $($release.tag_name)"
        return $false
    }

    $suffix = if ($installed) { " (replacing $installed)" } else { '' }
    Write-Info "Installing $Name $version$suffix"
    $file = Get-Download $msi.browser_download_url $msi.name

    $sums = $release.assets | Where-Object { $_.name -eq 'checksums.txt' } | Select-Object -First 1
    if ($sums) {
        $list = (Invoke-WebRequest -Uri $sums.browser_download_url -UseBasicParsing).Content
        if ($list -is [byte[]]) { $list = [Text.Encoding]::UTF8.GetString($list) }
        $line = ($list -split "`n") | Where-Object { $_ -match "\s\*?$([regex]::Escape($msi.name))\s*$" } | Select-Object -First 1
        $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $file).Hash
        if (-not $line -or -not $line.Trim().StartsWith($actual, [StringComparison]::OrdinalIgnoreCase)) {
            Remove-Item -Recurse -Force (Split-Path $file)
            Write-Err "Checksum failed: $($msi.name)"
            return $false
        }
    }

    $msiArgs = @('/i', "`"$file`"", '/qn', '/norestart')
    $process = if (Test-Admin) {
        Start-Process msiexec.exe -ArgumentList $msiArgs -Wait -PassThru
    } else {
        Start-Process msiexec.exe -ArgumentList $msiArgs -Wait -PassThru -Verb RunAs
    }
    Remove-Item -Recurse -Force (Split-Path $file)
    if ($process.ExitCode -notin 0, 3010) {
        Write-Warn "$Name installer failed (exit code $($process.ExitCode))"
        return $false
    }
    $true
}

# Is the WSL distro registered?
function Test-WslDistro {
    if (-not (Test-Command wsl.exe)) { return $false }
    $names = wsl.exe --list --quiet 2>$null
    if ($LASTEXITCODE -ne 0) { return $false }
    [bool]($names | Where-Object { $_.Trim() -eq $script:WslDistro })
}

# Write a registry value, creating the key if needed.
# One registry value, or nothing when the key or the value is missing. Reading
# .Name off a missing value is an error under strict mode, so go through this.
function Get-RegistryValue([string]$Path, [string]$Name) {
    $item = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
    if ($item) { $item.$Name }
}

# Windows optional features (WSL, the hypervisor). The DISM cmdlets fail with
# "Class not registered" under PowerShell 7 on some Windows builds, so read the
# state through CIM and turn features on with dism.exe, which work everywhere.
function Test-WindowsFeature([string]$Name) {
    $feature = Get-CimInstance -ClassName Win32_OptionalFeature -Filter "Name='$Name'"
    [bool]($feature -and $feature.InstallState -eq 1)
}

# Turns a feature on, with the features it depends on. Returns $true when
# Windows must restart to finish.
function Enable-WindowsFeature([string]$Name) {
    dism.exe /Online /Enable-Feature "/FeatureName:$Name" /All /NoRestart /Quiet
    switch ($LASTEXITCODE) {
        0 { return $false }
        3010 { return $true }
        default { throw "dism.exe could not turn on $Name (exit code $LASTEXITCODE)" }
    }
}

function Set-RegistryValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)]$Value,
        [ValidateSet('DWord', 'String', 'Binary', 'ExpandString')][string]$Type = 'DWord'
    )
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type $Type
}
