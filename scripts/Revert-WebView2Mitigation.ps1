<#
.SYNOPSIS
    Cleanly reverts all HKLM policies written by Apply-WebView2Mitigation.ps1.
.PARAMETER IncludeSystemPolicies
    Also revert optional CloudContent, WindowsStore, and Windows Search policies.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$IncludeSystemPolicies
)

$ErrorActionPreference = 'Stop'

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error "Administrator privileges are required to remove HKLM policy keys. Please run in an elevated PowerShell."
    exit 1
}

function Remove-RegValueSafe {
    param([string]$Path, [string]$Name)
    if (Test-Path $Path) {
        $prop = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
        if ($null -ne $prop) {
            Remove-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
            Write-Host "[REVERTED] $Path -> $Name" -ForegroundColor Yellow
        }
    }
}

$edgeKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
$edgeNames = @(
    'ImplicitSignInEnabled',
    'MSAWebSiteSSOUsingThisProfileAllowed',
    'AADWebSiteSSOUsingThisProfileEnabled',
    'WebToBrowserSignInEnabled',
    'SeamlessWebToBrowserSignInEnabled'
)
if ($PSCmdlet.ShouldProcess($edgeKey, "Remove Layer 1 Edge OS-SSO policies")) {
    foreach ($n in $edgeNames) { Remove-RegValueSafe -Path $edgeKey -Name $n }
}

$wv2Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments'
if ($PSCmdlet.ShouldProcess($wv2Key, "Remove Layer 2 WebView2 AdditionalBrowserArguments")) {
    Remove-RegValueSafe -Path $wv2Key -Name '*'
}

if ($IncludeSystemPolicies) {
    if ($PSCmdlet.ShouldProcess("HKLM CloudContent / Store / Windows Search", "Remove optional system policies")) {
        Remove-RegValueSafe -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' -Name 'DisableWindowsConsumerFeatures'
        Remove-RegValueSafe -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' -Name 'DisableSoftLanding'
        Remove-RegValueSafe -Path 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' -Name 'AutoDownload'
        Remove-RegValueSafe -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search' -Name 'EnableDynamicContentInWSB'
        Remove-RegValueSafe -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search' -Name 'AllowCloudSearch'
        Remove-RegValueSafe -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search' -Name 'ConnectedSearchUseWeb'
    }
}

Write-Host ""
Write-Host "Rollback complete. Restart affected apps (or reboot) to restore default Windows/WebView2 behavior." -ForegroundColor Cyan
