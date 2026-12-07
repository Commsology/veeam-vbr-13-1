# Minimal SNMP trap receiver for a lab test: UDP 162 on all addresses, appends each datagram to E:\Automation\snmp-inbox.txt
$out='E:\Automation\snmp-inbox.txt'
$u=[System.Net.Sockets.UdpClient]::new(162); $u.Client.ReceiveTimeout=1000
$ep=[System.Net.IPEndPoint]::new([System.Net.IPAddress]::Any,0); $end=(Get-Date).AddHours(3)
while ((Get-Date) -lt $end) { try { $b=$u.Receive([ref]$ep); Add-Content $out ("$(Get-Date -Format o) from $($ep.Address): " + (($b | % { $_.ToString("x2") }) -join "") + " | " + (-join ($b | % { if ($_ -ge 32 -and $_ -lt 127) { [char]$_ } else { "." } }))) } catch {} }
$u.Close()
