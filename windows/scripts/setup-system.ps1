# Opens the same inbound ports setup-system.sh opens with ufw on Linux: ssh
# and the dev server ranges, so a phone or another machine on the LAN can
# reach them.
#
# Two firewalls are involved. Windows Defender Firewall covers servers running
# on Windows itself. With mirrored networking, WSL sits behind the Hyper-V
# firewall instead, which has rules of its own.

. "$PSScriptRoot/../lib/common.ps1"

Write-Step 'Configuring the firewall'

$ports = @('22', '3000-3050', '4000-4999', '5000-5050', '8000-8999')
# WSL's ID with the Hyper-V firewall. https://learn.microsoft.com/windows/security/operating-system-security/network-security/windows-firewall/hyper-v-firewall
$wslCreatorId = '{40E0AC32-46A5-438A-A0B2-2B479E8F2E90}'

foreach ($protocol in 'TCP', 'UDP') {
    $name = "dotfiles-dev-$($protocol.ToLower())"

    if (Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue) {
        Set-NetFirewallRule -Name $name -LocalPort $ports -Protocol $protocol
    } else {
        New-NetFirewallRule -Name $name -DisplayName "Dev servers ($protocol)" -Direction Inbound `
            -Action Allow -Protocol $protocol -LocalPort $ports -Profile Private, Domain | Out-Null
    }
    Write-Info "Windows: $protocol $($ports -join ', ')"

    if (Get-Command New-NetFirewallHyperVRule -ErrorAction SilentlyContinue) {
        $wslName = "dotfiles-wsl-dev-$($protocol.ToLower())"
        Remove-NetFirewallHyperVRule -Name $wslName -ErrorAction SilentlyContinue
        New-NetFirewallHyperVRule -Name $wslName -DisplayName "WSL dev servers ($protocol)" -Direction Inbound `
            -VMCreatorId $wslCreatorId -Protocol $protocol -LocalPorts $ports -Action Allow | Out-Null
        Write-Info "WSL: $protocol $($ports -join ', ')"
    } else {
        Write-Warn 'This Windows has no Hyper-V firewall (needs 22H2 or later); skipping the WSL rules'
    }
}

# The Windows rules apply on private and domain networks only, so dev servers
# on Windows stay closed on public Wi-Fi. The WSL rules apply everywhere, as
# ufw's do on Linux.

exit 0
