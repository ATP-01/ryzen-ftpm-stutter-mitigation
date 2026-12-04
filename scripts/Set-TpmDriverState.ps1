<#
.SYNOPSIS
    Safely inspects, disables (Start=4), or restores (Start=3) the Windows TPM kernel driver
    service (tpm.sys) as a 100% reversible Tier-2 cure for pre-AGESA 1.2.0.7 AMD Ryzen 5000 fTPM
    stutters — without touching BIOS or renaming system files.

.DESCRIPTION
    Includes built-in hard safety guards before disabling:
      1. Refuses to proceed if BitLocker / Device Encryption is active on any drive.
      2. Checks Credential Guard / HVCI status.
      3. Reminds you to disable "Only allow Windows Hello sign-in" and verify password login
         via Win+L BEFORE rebooting.

    On Windows 11 Home/Pro (non-domain), disabling TPM breaks existing TPM-sealed PIN/passkeys
    until re-enabled, but lets you log in with your Microsoft Account password and re-enroll
    software-protected PIN + fingerprint.

.PARAMETER Action
    Status  : (Default, no admin required) Inspect TPM driver state, device status, and BitLocker safety.
    Disable : (Admin required) Run safety guards and set Services\TPM Start=4 (Disabled). Reboot to apply.
    Enable  : (Admin required) Restore default Services\TPM Start=3 (Manual). Reboot to apply.

.EXAMPLE
    .\Set-TpmDriverState.ps1 -Action Status
.EXAMPLE
    .\Set-TpmDriverState.ps1 -Action Disable
.EXAMPLE
    .\Set-TpmDriverState.ps1 -Action Enable
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateSet('Status', 'Disable', 'Enable')]
    [string]$Action = 'Status'
)

$ErrorActionPreference = 'Stop'
$tpmKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\TPM'

function Test-IsAdmin {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-BitLockerProtectedDrives {
    $protected = @()
    try {
        $vols = Get-CimInstance -Namespace 'root\CIMV2\Security\MicrosoftVolumeEncryption' -ClassName 'Win32_EncryptableVolume' -ErrorAction Stop
        foreach ($v in $vols) {
            # ProtectionStatus: 0 = Off, 1 = On, 2 = Unknown; ConversionStatus: 0 = FullyDecrypted
            if ($v.ProtectionStatus -eq 1 -or ($v.ConversionStatus -ne 0 -and $null -ne $v.ConversionStatus)) {
                $protected += "$($v.DriveLetter) (Protection=$($v.ProtectionStatus), Conversion=$($v.ConversionStatus))"
            }
        }
        return ,$protected
    } catch {
        # Fallback for non-elevated Status check via Shell.Application
        try {
            $shell = New-Object -ComObject Shell.Application
            foreach ($drv in (Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -match '^[A-Z]:\\$' })) {
                $val = $shell.NameSpace($drv.Root).Self.ExtendedProperty('System.Volume.BitLockerProtection')
                # 1 = Protected/On, 2 = Off/Unprotected
                if ($val -eq 1 -or $val -eq 3 -or $val -eq 5 -or $val -eq 6) {
                    $protected += "$($drv.Root) (ShellBitLockerStatus=$val)"
                }
            }
        } catch {}
        return ,$protected
    }
}

function Show-TpmStatus {
    Write-Host "=== TPM Driver & Safety Audit ===" -ForegroundColor Cyan
    $svcReg = Get-ItemProperty -Path $tpmKey -ErrorAction SilentlyContinue
    $startMap = @{ 0='Boot'; 1='System'; 2='Automatic'; 3='Manual (Default)'; 4='Disabled' }
    $startDesc = if ($null -ne $svcReg.Start) { "$($svcReg.Start) ($($startMap[[int]$svcReg.Start]))" } else { 'Unknown' }
    Write-Host "  Registry Start : $startDesc"
    Write-Host "  ImagePath      : $($svcReg.ImagePath)"

    $pnp = Get-PnpDevice -Class 'SecurityDevices' -ErrorAction SilentlyContinue
    if ($pnp) {
        foreach ($d in $pnp) {
            $col = if ($d.Problem -eq 'CM_PROB_DISABLED_SERVICE') { 'Yellow' } else { 'Green' }
            Write-Host ("  Device         : {0} | Status={1} | Problem={2}" -f $d.FriendlyName, $d.Status, $d.Problem) -ForegroundColor $col
        }
    }

    $bl = Get-BitLockerProtectedDrives
    if ($bl.Count -gt 0) {
        Write-Host ("  BitLocker      : ACTIVE on " + ($bl -join ', ') + " [DO NOT DISABLE TPM!]") -ForegroundColor Red
    } else {
        Write-Host "  BitLocker      : Off / Not encrypted (Safe)" -ForegroundColor Green
    }

    $dg = Get-CimInstance -ClassName Win32_DeviceGuard -Namespace 'root\Microsoft\Windows\DeviceGuard' -ErrorAction SilentlyContinue
    if ($dg) {
        $running = @($dg.SecurityServicesRunning | Where-Object { $_ -ne 0 })
        if ($running.Count -gt 0) {
            Write-Host ("  DeviceGuard    : Active security services = " + ($running -join ', ') + " (Caution!)") -ForegroundColor Yellow
        } else {
            Write-Host "  DeviceGuard    : Credential Guard / HVCI not running (Safe)" -ForegroundColor Green
        }
    }

    $pl = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\PasswordLess\Device' -ErrorAction SilentlyContinue
    if ($pl -and $pl.DevicePasswordLessBuildVersion -eq 2) {
        Write-Host "  Passwordless   : ON (Turn OFF in Settings -> Accounts -> Sign-in options BEFORE disabling TPM!)" -ForegroundColor Red
    } else {
        Write-Host "  Passwordless   : Not forced in HKLM (Still verify password login with Win+L before reboot!)" -ForegroundColor Green
    }
}

if ($Action -eq 'Status') {
    Show-TpmStatus
    exit 0
}

if (-not (Test-IsAdmin)) {
    Write-Error "Administrator privileges are required to modify HKLM:\SYSTEM\CurrentControlSet\Services\TPM. Please run in an elevated PowerShell."
    exit 1
}

if ($Action -eq 'Disable') {
    Show-TpmStatus
    Write-Host ""

    # Hard safety check: NEVER disable TPM if BitLocker is active on any drive!
    $bl = Get-BitLockerProtectedDrives
    if ($bl.Count -gt 0) {
        Write-Error ("ABORTED: BitLocker / Device Encryption appears active on: " + ($bl -join ', ') + ". Decrypt your drive(s) completely before disabling TPM, otherwise reboot will trigger BitLocker Recovery!")
        exit 2
    }

    Write-Host "IMPORTANT PRE-REBOOT CHECKLIST:" -ForegroundColor Yellow
    Write-Host "  1. Turn OFF 'Only allow Windows Hello sign-in for Microsoft accounts' in Settings -> Accounts -> Sign-in options."
    Write-Host "  2. Press Win+L and verify you can sign in with your ACCOUNT PASSWORD before rebooting."
    Write-Host "  3. Anti-cheat games requiring TPM 2.0 (e.g. Valorant Vanguard) will not run while TPM is disabled."
    Write-Host "  4. Existing TPM-sealed Windows Hello passkeys will be unavailable until you re-enable TPM."
    Write-Host "  5. After reboot, sign in with password -> you can re-enroll PIN & Fingerprint in software mode!"
    Write-Host ""

    if ($PSCmdlet.ShouldProcess($tpmKey, "Set TPM driver Start=4 (Disabled)")) {
        Set-ItemProperty -Path $tpmKey -Name 'Start' -Value 4 -Type DWord
        Write-Host "[OK] HKLM:\SYSTEM\CurrentControlSet\Services\TPM -> Start = 4 (Disabled)." -ForegroundColor Green
        Write-Host "Reboot your PC to detach the fTPM device. Run with '-Action Enable' anytime to restore." -ForegroundColor Cyan
    }
} elseif ($Action -eq 'Enable') {
    if ($PSCmdlet.ShouldProcess($tpmKey, "Restore TPM driver Start=3 (Manual / Default)")) {
        Set-ItemProperty -Path $tpmKey -Name 'Start' -Value 3 -Type DWord
        Write-Host "[OK] HKLM:\SYSTEM\CurrentControlSet\Services\TPM -> Start = 3 (Default)." -ForegroundColor Green
        Write-Host "Reboot your PC to re-attach Trusted Platform Module 2.0." -ForegroundColor Cyan
    }
}
