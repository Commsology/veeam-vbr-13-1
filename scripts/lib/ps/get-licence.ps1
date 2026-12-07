# Prints "<Status> <Type> <ExpirationDate yyyy-MM-dd>" for the installed Veeam licence. Run under PowerShell 7.
Import-Module Veeam.Backup.PowerShell -DisableNameChecking -ErrorAction Stop
$l = Get-VBRInstalledLicense
'{0} {1} {2}' -f $l.Status, $l.Type, $l.ExpirationDate.ToString('yyyy-MM-dd')
