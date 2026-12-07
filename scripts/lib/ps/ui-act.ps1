# Drives the Veeam console with Windows UI Automation. Run it inside the RDP session via run-in-session.ps1.
# Steps file, one per line (blank lines and lines starting # ignored):
#   click <name>          click the first control whose Name equals, else contains, <name>
#   dbl <name>            double-click it
#   rclick <name>         right-click it
#   type <name> :: <text> set the text of the first Edit (or ComboBox) matching <name> (Name or AutomationId)
#   key <sendkeys>        send keys to the focused control (System.Windows.Forms.SendKeys syntax)
#   shot <file.png>       save a screenshot of the desktop to E:\Automation\shots\<file.png>
#   With -Prefix <name>, a screenshot <name>-NN.png is saved after every click, type and key step.
#   clickat <x> <y>       click screen coordinates (when two controls share a name)
#   wait <seconds>
#   dump [<window>]       write the control tree of the newest Veeam window, or of the window whose title contains <window>
# Output goes to E:\Automation\ui-dump.txt.
param([Parameter(Mandatory)][string]$Steps, [string]$Out = 'E:\Automation\ui-dump.txt', [string]$Prefix = '')
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms
Add-Type @'
using System; using System.Runtime.InteropServices;
public class Mouse {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(int f, int dx, int dy, int d, int e);
  public static void Click(int x, int y, bool right, bool dbl) {
    SetCursorPos(x, y); System.Threading.Thread.Sleep(80);
    int dn = right ? 8 : 2, up = right ? 16 : 4;
    mouse_event(dn, 0, 0, 0, 0); mouse_event(up, 0, 0, 0, 0);
    if (dbl) { System.Threading.Thread.Sleep(80); mouse_event(dn, 0, 0, 0, 0); mouse_event(up, 0, 0, 0, 0); }
  }
}
'@
function Shot-Desktop($file) {
  Add-Type -AssemblyName System.Drawing
  New-Item -ItemType Directory -Force E:\Automation\shots | Out-Null
  $b = [System.Windows.Forms.SystemInformation]::VirtualScreen
  $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  [System.Drawing.Graphics]::FromImage($bmp).CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size)
  $bmp.Save("E:\Automation\shots\$file"); $bmp.Dispose()
}
$script:shotNo = 0
$UIA = [System.Windows.Automation.AutomationElement]
$log = New-Object System.Text.StringBuilder
function Log($m) { [void]$log.AppendLine($m) }
function VeeamWindows {
  $ids = (Get-Process | ? { $_.ProcessName -like 'Veeam.Backup.Shell*' }).Id
  $UIA::RootElement.FindAll('Children', [System.Windows.Automation.Condition]::TrueCondition) | ? { $ids -contains $_.Current.ProcessId }
}
function Find-Control($name) {
  foreach ($w in @(VeeamWindows)[-1..-99] | ? { $_ }) {
    $all = $w.FindAll('Descendants', [System.Windows.Automation.Condition]::TrueCondition)
    $hit = $all | ? { $_.Current.AutomationId -eq $name -and -not $_.Current.IsOffscreen } | select -First 1
    if (-not $hit) { $hit = $all | ? { $_.Current.Name -eq $name -and -not $_.Current.IsOffscreen } | select -First 1 }
    if (-not $hit) { $hit = $all | ? { $_.Current.Name -like "*$name*" -and -not $_.Current.IsOffscreen } | select -First 1 }
    if ($hit) { return $hit }
  }
}
function Walk($el, $d, $max) {
  if ($d -gt $max) { return }
  foreach ($k in $el.FindAll('Children', [System.Windows.Automation.Condition]::TrueCondition)) {
    $c = $k.Current
    if (-not $c.IsOffscreen) { Log(('{0}{1} | {2} | id={3}' -f ('  ' * $d), $c.ControlType.ProgrammaticName.Replace('ControlType.',''), $c.Name, $c.AutomationId)) }
    Walk $k ($d + 1) $max
  }
}
try {
foreach ($line in Get-Content $Steps) {
  $line = $line.Trim(); if (-not $line -or $line.StartsWith('#')) { continue }
  $verb, $arg = $line -split ' ', 2
  Log "> $line"
  switch ($verb) {
    { $_ -in 'click','dbl','rclick' } {
      $el = Find-Control $arg
      if (-not $el) { Log "  NOT FOUND: $arg"; break }
      $r = $el.Current.BoundingRectangle
      [Mouse]::Click([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2), ($verb -eq 'rclick'), ($verb -eq 'dbl'))
      Log "  clicked $($el.Current.ControlType.ProgrammaticName) '$($el.Current.Name)'"
      Start-Sleep -Milliseconds 700
    }
    'type' {
      $n, $t = $arg -split ' :: ', 2
      $el = Find-Control $n
      if (-not $el) { Log "  NOT FOUND: $n"; break }
      $el.SetFocus(); Start-Sleep -Milliseconds 200
      $vp = $null
      if ($el.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$vp)) { $vp.SetValue($t) }
      else { [System.Windows.Forms.SendKeys]::SendWait($t) }
      Log "  typed into '$($el.Current.Name)'"
    }
    'clickat' { $xy = $arg -split ' '; [Mouse]::Click([int]$xy[0], [int]$xy[1], $false, $false); Start-Sleep -Milliseconds 700 }
    'key'  { [System.Windows.Forms.SendKeys]::SendWait($arg); Start-Sleep -Milliseconds 500 }
    'shot' { Shot-Desktop $arg }
    'wait' { Start-Sleep -Seconds ([int]$arg) }
    'dump' {
      $ws = @(VeeamWindows)
      $w = if ($arg) { $ws | ? { $_.Current.Name -like "*$arg*" } | select -First 1 } else { $ws[-1] }
      if ($w) { Log "[window: $($w.Current.Name)]"; Walk $w 0 14 } else { Log '  window not found' }
    }
  }
  if ($Prefix -and $verb -in 'click','dbl','rclick','type','key','clickat') { Start-Sleep -Milliseconds 400; $script:shotNo++; Shot-Desktop ('{0}-{1:00}.png' -f $Prefix, $script:shotNo) }
}
} catch { Log "ERROR: $_" }
Log 'done'
$log.ToString() | Set-Content -Encoding UTF8 $Out
