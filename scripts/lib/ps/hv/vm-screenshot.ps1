# Runs on a Hyper-V host. Prints a PNG of the console of VM $VmName as base64 (Hyper-V's thumbnail of the video head,
# at $Width x $Height), so a VM with no network can still be watched and recorded. Variables: $VmName, $Width, $Height.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$w = [int]$Width; $h = [int]$Height
$vm = Get-CimInstance -Namespace root\virtualization\v2 -ClassName Msvm_ComputerSystem -Filter "ElementName='$VmName'"
$sd = Get-CimAssociatedInstance -InputObject $vm -ResultClassName Msvm_VirtualSystemSettingData | ? VirtualSystemType -eq 'Microsoft:Hyper-V:System:Realized'
$svc = Get-CimInstance -Namespace root\virtualization\v2 -ClassName Msvm_VirtualSystemManagementService
$r = Invoke-CimMethod -InputObject $svc -MethodName GetVirtualSystemThumbnailImage -Arguments @{ TargetSystem = $sd; WidthPixels = [uint16]$w; HeightPixels = [uint16]$h }
$bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format16bppRgb565)
$rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
$bits = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::WriteOnly, $bmp.PixelFormat)
$px = [byte[]]$r.ImageData
if (-not $px -or $r.ReturnValue -ne 0) { $bmp.UnlockBits($bits); throw "no thumbnail (return value $($r.ReturnValue))" }
for ($y = 0; $y -lt $h; $y++) {
  $n = [Math]::Min($w * 2, $px.Length - $y * $w * 2); if ($n -le 0) { break }
  [Runtime.InteropServices.Marshal]::Copy($px, $y * $w * 2, [IntPtr]($bits.Scan0.ToInt64() + $y * $bits.Stride), $n)
}
$bmp.UnlockBits($bits)
$ms = New-Object IO.MemoryStream
$bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
'PNG:' + [Convert]::ToBase64String($ms.ToArray())
