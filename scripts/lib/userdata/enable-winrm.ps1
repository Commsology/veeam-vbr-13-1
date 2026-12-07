#ps1_sysnative
# Cloud-init (cloudbase-init) user-data: enable WinRM on first boot so the
# management host can drive this server over the VPN. Lab/eval posture:
# NTLM over HTTP/5985 on the private network only (no public IP on this VSI).
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Enable-PSRemoting -Force
Set-Service -Name WinRM -StartupType Automatic
Start-Service WinRM
# Ensure an HTTP listener exists.
if (-not (Get-ChildItem WSMan:\localhost\Listener | Where-Object { $_.Keys -match "Transport=HTTP\b" })) {
    New-Item -Path WSMan:\localhost\Listener -Transport HTTP -Address * -Force | Out-Null
}
# Firewall: allow WinRM (private/domain profiles) and RDP.
New-NetFirewallRule -DisplayName "WinRM HTTP 5985" -Direction Inbound -LocalPort 5985 -Protocol TCP -Action Allow -ErrorAction SilentlyContinue
Enable-NetFirewallRule -DisplayGroup "Remote Desktop" -ErrorAction SilentlyContinue
Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\Terminal Server" -Name "fDenyTSConnections" -Value 0 -ErrorAction SilentlyContinue
