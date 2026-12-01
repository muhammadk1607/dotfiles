#Requires -Version 7
<#
.SYNOPSIS
    Provisions a Windows 11 machine from scratch: the Windows side, and the
    Ubuntu that runs inside WSL (by running ./install.sh there).

.DESCRIPTION
    The Windows counterpart of install.sh. Every step is idempotent, so this is
    safe to re-run to pick up changes.

      ./install.ps1                    run everything
      ./install.ps1 -List              show the available steps
      ./install.ps1 dotfiles vscode    run only the named steps
      ./install.ps1 -Skip android      run everything except the named steps

    Steps that need Windows to restart (turning on WSL, say) ask first, then
    carry on by themselves when you next sign in.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0, ValueFromRemainingArguments)]
    [string[]]$Steps = @(),
    [string[]]$Skip = @(),
    [switch]$List,
    # Set by the scheduled task that resumes a run after a restart.
    [switch]$Resumed
)

. "$PSScriptRoot/windows/lib/common.ps1"

# Ordered steps: name, script, and what it does. Names match install.sh's
# wherever a step does the same job on both platforms.
$AllSteps = @(
    @{ Name = 'dotfiles'; Script = 'link-dotfiles.ps1'; About = 'Developer Mode, shared git dotfiles and the PowerShell profile' }
    @{ Name = 'wsl'; Script = 'setup-wsl.ps1'; About = 'WSL with Ubuntu 24.04, then ./install.sh inside it' }
    @{ Name = 'ssh'; Script = 'copy-ssh.ps1'; About = 'Copies ~/.ssh from WSL (restored there from Bitwarden)' }
    @{ Name = 'apps'; Script = 'install-apps.ps1'; About = 'Apps and CLI tools from lists/winget-packages.txt, plus GitHub MSIs' }
    @{ Name = 'vscode'; Script = 'install-vscode.ps1'; About = 'VS Code and every extension in lists/vscode-extensions.txt' }
    @{ Name = 'claude'; Script = 'install-claude.ps1'; About = 'Claude Desktop (Claude Code itself lives in WSL)' }
    @{ Name = 'antigravity'; Script = 'install-antigravity.ps1'; About = 'Antigravity IDE (its CLI and skills live in WSL)' }
    @{ Name = 'android'; Script = 'setup-android.ps1'; About = 'Android SDK, emulator, NDK, scrcpy and the hypervisor' }
    @{ Name = 'fonts'; Script = 'install-fonts.ps1'; About = 'Iosevka Slab and Term Slab' }
    @{ Name = 'terminal'; Script = 'setup-terminal.ps1'; About = 'Windows Terminal: Dracula, Iosevka, Ubuntu by default' }
    @{ Name = 'assets'; Script = 'move-assets.ps1'; About = 'Wallpapers into Pictures\wallpapers' }
    @{ Name = 'settings'; Script = 'apply-settings.ps1'; About = 'Windows settings matching config/cosmic/' }
    @{ Name = 'system'; Script = 'setup-system.ps1'; About = 'Firewall rules for dev servers, on Windows and in WSL' }
)

$ResumeTask = 'dotfiles-resume'

function Show-Usage {
    Write-Host 'Usage: ./install.ps1 [-List] [-Skip STEP,...] [STEP...]'
    Write-Host ''
    Write-Host 'With no arguments, every step runs in order.'
    Write-Host 'Naming steps runs only those. -Skip excludes steps from a full run.'
    Write-Host ''
    Write-Host 'Steps:'
    foreach ($step in $AllSteps) {
        Write-Host ('  {0,-12} {1}' -f $step.Name, $step.About)
    }
}

if ($List) {
    Show-Usage
    exit 0
}

# Accept comma-separated lists too. A re-launched run (elevation, resume) gets
# its arguments through `pwsh -File`, which passes "-Skip a,b" as one string.
$Steps = @($Steps | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$Skip = @($Skip | ForEach-Object { $_ -split ',' } | Where-Object { $_ })

# Validate names up front so a typo fails immediately rather than 20 minutes in.
$known = $AllSteps | ForEach-Object { $_.Name }
foreach ($name in @($Steps) + @($Skip)) {
    if ($name -notin $known) {
        Write-Err "Unknown step: $name (try -List)"
        exit 1
    }
}

# The arguments this run was started with, to pass on when re-launching.
function Get-RunArguments {
    $runArgs = @()
    if ($Steps.Count) { $runArgs += $Steps }
    if ($Skip.Count) { $runArgs += '-Skip'; $runArgs += ($Skip -join ',') }
    $runArgs
}

# Several steps change machine-wide settings, so the whole run is elevated:
# one UAC prompt up front instead of one per step.
if (-not (Test-Admin)) {
    Write-Info 'Restarting as administrator'
    $relaunch = @('-NoExit', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"") + (Get-RunArguments)
    Start-Process pwsh.exe -Verb RunAs -ArgumentList $relaunch
    exit 0
}

# Any run, resumed or started by hand, replaces a pending resume.
if (Get-ScheduledTask -TaskName $ResumeTask -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName $ResumeTask -Confirm:$false
    if ($Resumed) { Write-Step 'Resuming after the restart' }
}

# Register a task that re-runs this install, with the same arguments, the next
# time this user signs in, in a visible window with admin rights. The run
# above deletes it, so it only ever fires once.
function Register-Resume {
    $user = "$env:USERDOMAIN\$env:USERNAME"
    $taskArgs = @('-NoExit', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Resumed') + (Get-RunArguments)
    $action = New-ScheduledTaskAction -Execute (Get-Command pwsh.exe).Source -Argument ($taskArgs -join ' ') -WorkingDirectory $DotfilesRoot
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
    Register-ScheduledTask -TaskName $ResumeTask -Action $action -Trigger $trigger -Principal $principal -Force | Out-Null
}

function Test-Wanted([string]$Name) {
    if ($Name -in $Skip) { return $false }
    if (-not $Steps.Count) { return $true }
    $Name -in $Steps
}

$failed = @()
foreach ($step in $AllSteps) {
    if (-not (Test-Wanted $step.Name)) { continue }

    $global:LASTEXITCODE = 0
    try {
        & (Join-Path $DotfilesRoot "windows/scripts/$($step.Script)")
        $code = $LASTEXITCODE
    } catch {
        Write-Err $_.Exception.Message
        $code = 1
    }

    if ($code -eq $RestartExitCode) {
        Register-Resume
        Write-Step "Windows needs to restart to finish '$($step.Name)'"
        Write-Info 'The install carries on by itself when you next sign in.'
        $answer = Read-Host '    Restart now to continue? [Y/n]'
        if ($answer -match '^(|y|yes)$') {
            Restart-Computer -Force
        } else {
            Write-Info 'Restart whenever you are ready; the install resumes after it.'
        }
        exit 0
    }
    if ($code -ne 0) {
        Write-Err "Step '$($step.Name)' failed"
        $failed += $step.Name
    }
}

Write-Host ''
if ($failed.Count) {
    Write-Err "Finished with failures in: $($failed -join ' ')"
    Write-Err "Re-run just those with: ./install.ps1 $($failed -join ' ')"
    exit 1
}

Write-Step 'Done'
Write-Info 'Open a new terminal to pick up the new environment.'
