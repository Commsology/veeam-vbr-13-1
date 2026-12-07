#!/usr/bin/env python3
"""Run a PowerShell script on a Windows host over WinRM (NTLM, http/5985).

Named winrm_exec (not winrm) so it does not shadow the installed pywinrm
package when Python puts this script's directory first on sys.path.

Usage:
  WINRM_PASSWORD=... winrm_exec.py <host> <user> --cmd 'Get-Service'
  WINRM_PASSWORD=... winrm_exec.py <host> <user> --file script.ps1
  echo 'hostname' | WINRM_PASSWORD=... winrm_exec.py <host> <user>

The password is read from the WINRM_PASSWORD environment variable, never a
command-line argument, so it is not visible in the process table. stdout/stderr
from the remote host are streamed back; the process exits with the remote exit code.
"""
import argparse
import base64
import os
import sys

import winrm  # pywinrm


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("host")
    ap.add_argument("user")
    ap.add_argument("--file")
    ap.add_argument("--cmd")
    ap.add_argument("--pwsh", action="store_true",
                    help="run the script under PowerShell 7 (pwsh), not Windows PowerShell 5.1 "
                         "(required for the VBR 13.1 Veeam.Backup.PowerShell module)")
    args = ap.parse_args()

    password = os.environ.get("WINRM_PASSWORD")
    if not password:
        sys.stderr.write("WINRM_PASSWORD environment variable is not set\n")
        return 2

    if args.file:
        with open(args.file, "r", encoding="utf-8") as fh:
            script = fh.read()
    elif args.cmd:
        script = args.cmd
    else:
        script = sys.stdin.read()

    # Suppress the progress stream so it does not serialize as CLIXML noise
    # into stdout/stderr, which downstream scripts parse.
    script = "$ProgressPreference = 'SilentlyContinue'\n" + script

    session = winrm.Session(
        f"http://{args.host}:5985/wsman",
        auth=(args.user, password),
        transport="ntlm",
    )
    if args.pwsh:
        # Run under PowerShell 7 via an encoded command (UTF-16LE base64),
        # which avoids all quoting issues. Note the ~8KB command-line limit —
        # keep pwsh scripts modest, or upload and run with -File.
        enc = base64.b64encode(script.encode("utf-16-le")).decode("ascii")
        result = session.run_cmd(
            "pwsh", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-EncodedCommand", enc]
        )
    else:
        result = session.run_ps(script)
    sys.stdout.write(result.std_out.decode("utf-8", errors="replace"))
    sys.stderr.write(result.std_err.decode("utf-8", errors="replace"))
    return result.status_code


if __name__ == "__main__":
    sys.exit(main())
