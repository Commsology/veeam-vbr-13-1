rule FindEicar
{
    meta:
        description = "Finds the EICAR antivirus test string."
    strings:
        $eicar = "EICAR-STANDARD-ANTIVIRUS-TEST-FILE" ascii
    condition:
        any of them
}
