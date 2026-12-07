# Dumps the top-level windows (and optionally one window's controls) of the interactive desktop. Run it inside the RDP session via run-in-session.ps1.
param([string]$Window = '', [int]$Depth = 4, [string]$Out = 'E:\Automation\ui-dump.txt')
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$root = [System.Windows.Automation.AutomationElement]::RootElement
$sb = New-Object System.Text.StringBuilder
function Walk($el, $d, $max) {
  if ($d -gt $max) { return }
  $kids = $el.FindAll('Children', [System.Windows.Automation.Condition]::TrueCondition)
  foreach ($k in $kids) {
    $c = $k.Current
    [void]$sb.AppendLine(('{0}{1} | {2} | id={3}' -f ('  ' * $d), $c.ControlType.ProgrammaticName.Replace('ControlType.',''), $c.Name, $c.AutomationId))
    Walk $k ($d + 1) $max
  }
}
if ($Window -eq '') { Walk $root 0 0 }
else {
  $w = $root.FindAll('Children', [System.Windows.Automation.Condition]::TrueCondition) | ? { $_.Current.Name -like "*$Window*" } | select -First 1
  if ($w) { Walk $w 0 $Depth } else { [void]$sb.AppendLine("window not found: $Window") }
}
New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
$sb.ToString() | Set-Content -Encoding UTF8 $Out
