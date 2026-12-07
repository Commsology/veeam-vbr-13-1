rule FindWinHosts : SuppressMalwareDetectionNotification
{
    meta:
        description = "Finds a comment line that Windows writes into its hosts file."
    strings:
        $hosts = "localhost name resolution is handled within DNS itself" ascii wide
    condition:
        any of them
}
