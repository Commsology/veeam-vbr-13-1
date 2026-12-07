# Minimal syslog receiver for a lab test: UDP 514 on all addresses, appends each datagram to E:\Automation\syslog-inbox.txt
$out='E:\Automation\syslog-inbox.txt'
$u=[System.Net.Sockets.UdpClient]::new(514); $u.Client.ReceiveTimeout=1000
$ep=[System.Net.IPEndPoint]::new([System.Net.IPAddress]::Any,0); $end=(Get-Date).AddHours(3)
while ((Get-Date) -lt $end) { try { $b=$u.Receive([ref]$ep); Add-Content $out ("$(Get-Date -Format o) from $($ep.Address): " + [Text.Encoding]::UTF8.GetString($b)) } catch {} }
$u.Close()
