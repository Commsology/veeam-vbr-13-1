rule FindVbrMarker : SuppressMalwareDetectionNotification
{
    meta:
        description = "Finds the vbr-marker text written into the test VMs."
    strings:
        $marker = "vbr-marker vbr-linux02"
    condition:
        any of them
}
