# Minimal SMTP receiver for a lab test: accepts mail on 127.0.0.1:2525 and appends each message to E:\Automation\smtp-inbox.txt
$out='E:\Automation\smtp-inbox.txt'
$l=[System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback,2525); $l.Start()
$end=(Get-Date).AddHours(3)
while ((Get-Date) -lt $end) {
  if (-not $l.Pending()) { Start-Sleep -Milliseconds 300; continue }
  $c=$l.AcceptTcpClient(); $s=$c.GetStream(); $r=[IO.StreamReader]::new($s); $w=[IO.StreamWriter]::new($s); $w.NewLine="`r`n"; $w.AutoFlush=$true
  $msg=[Text.StringBuilder]::new(); [void]$msg.AppendLine("=== $(Get-Date -Format o)")
  $w.WriteLine('220 lab-smtp ready')
  try { while ($true) {
    $line=$r.ReadLine(); if ($null -eq $line) { break }
    [void]$msg.AppendLine("C: $line")
    if ($line -match '^(EHLO|HELO)') { $w.WriteLine('250-lab-smtp'); $w.WriteLine('250 OK') }
    elseif ($line -match '^DATA') { $w.WriteLine('354 end with .'); while (($d=$r.ReadLine()) -ne '.') { [void]$msg.AppendLine($d) }; $w.WriteLine('250 queued') }
    elseif ($line -match '^QUIT') { $w.WriteLine('221 bye'); break }
    elseif ($line -match '^STARTTLS') { $w.WriteLine('454 TLS not available') }
    else { $w.WriteLine('250 OK') }
  } } catch { [void]$msg.AppendLine("ERR $_") }
  Add-Content $out $msg.ToString(); $c.Close()
}
$l.Stop()
