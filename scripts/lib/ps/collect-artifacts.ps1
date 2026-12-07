# Find the Veeam artefacts staged on the VSI (placed in a Downloads folder via
# RDP) and report each. Does NOT copy the (very large) ISO — it is mounted in
# place by the install step, and disk headroom is limited. Output lines:
#   ISO=<path>|<sha_or_skipped>|<bytes>
#   LICENSE=<path>|<sha256>|<bytes>
#   PLUGIN=<path>|<sha_or_skipped>|<bytes>   (optional; later phase)
#   MISSING=ISO | MISSING=LICENSE
$ErrorActionPreference = "Stop"
# Search every user's Downloads (the RDP login profile may be suffixed, e.g.
# Administrator.VBR131-SRV-01) plus common staging spots.
$src = @()
$src += (Get-ChildItem "C:\Users" -Directory -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName "Downloads" })
$src += @("C:\Install", "C:\Users\Public\Downloads")
$src = $src | Where-Object { Test-Path $_ } | Select-Object -Unique

function Find-One([string[]]$patterns) {
    foreach ($pat in $patterns) {
        foreach ($p in $src) {
            $f = Get-ChildItem -Path $p -Recurse -File -Filter $pat -ErrorAction SilentlyContinue |
                 Sort-Object Length -Descending | Select-Object -First 1
            if ($f) { return $f }
        }
    }
    return $null
}

function Report([string]$label, $f, [bool]$required, [bool]$hash) {
    if ($f) {
        $h = if ($hash) { (Get-FileHash $f.FullName -Algorithm SHA256).Hash } else { "skipped-large" }
        Write-Output ("{0}={1}|{2}|{3}" -f $label, $f.FullName, $h, $f.Length)
    } elseif ($required) {
        Write-Output ("MISSING=" + $label)
    }
}

# Prefer the VBR Windows installer ISO specifically (not JEOS / SoftwareAppliance).
Report "ISO"     (Find-One @("VeeamBackupAndReplication_*.iso", "*BackupAndReplication*.iso")) $true  $false
Report "LICENSE" (Find-One @("*.lic"))                                                        $true  $true
Report "PLUGIN"  (Find-One @("*Plug-ins*.zip", "*KBV*.exe", "*KubeVirt*.exe"))                 $false $false
