# Runs on a Hyper-V host. Types $Text into the console of VM $VmName and presses Enter, through Hyper-V's virtual
# keyboard, for a VM with no network (for example to answer an installer prompt). Variables: $VmName, $Text.
# Each character is sent as its own key press (letters, digits and space only): TypeText reached a Linux console as nothing.
$ErrorActionPreference = 'Stop'
$vm = Get-CimInstance -Namespace root\virtualization\v2 -ClassName Msvm_ComputerSystem -Filter "ElementName='$VmName'"
$kb = Get-CimAssociatedInstance -InputObject $vm -ResultClassName Msvm_Keyboard
foreach ($c in $Text.ToUpper().ToCharArray()) {
  if ($c -notmatch '[A-Z0-9 ]') { throw "cannot type '$c'" }
  $r = Invoke-CimMethod -InputObject $kb -MethodName TypeKey -Arguments @{ keyCode = [uint32][char]$c }
  if ($r.ReturnValue -ne 0) { throw "TypeKey '$c' returned $($r.ReturnValue)" }
  Start-Sleep -Milliseconds 100
}
Invoke-CimMethod -InputObject $kb -MethodName TypeKey -Arguments @{ keyCode = [uint32]13 } | Out-Null
"TYPED into $VmName"
