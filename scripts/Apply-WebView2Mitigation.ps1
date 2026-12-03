<#
.SYNOPSIS
    Applies global (HKLM) Edge & WebView2 policies to stop silent OneAuth/WAM OS SSO probes
    that trigger AMD Ryzen 5000 fTPM stutters (PA-410), while preserving your Microsoft Account
    and Edge profile sync.

.DESCRIPTION
    Layer 1 (HKLM:\SOFTWARE\Policies\Microsoft\Edge):
      Disables automatic OS-account website/implicit SSO probes (keeps Edge bookmarks/passwords sync).
    Layer 2 (HKLM:\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments):
      Sets a carefully trimmed 235-char 9-feature --disable-features flag under '*' so WebView2 apps
      (including apps loading external web pages) stop loading oneauth.dll and aadWamExtension.dll,
      while staying safely below WebView2's ~255-char silent-drop limit.
    Optional (-IncludeSystemPolicies):
      Disables Windows CloudContent consumer features/soft-landing, Store auto-download, and Search
      cloud account highlights to further cut background WAM/wlidsvc/TPM traffic.

.PARAMETER IncludeSystemPolicies
    Also apply optional HKLM CloudContent, WindowsStore, and Windows Search cloud-account policies.

.EXAMPLE
    .\Apply-WebView2Mitigation.ps1
.EXAMPLE
    .\Apply-WebView2Mitigation.ps1 -IncludeSystemPolicies
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$IncludeSystemPolicies
)

$ErrorActionPreference = 'Stop'

# Verify Administrator privileges
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error "Administrator privileges are required to write HKLM policy keys. Please run in an elevated PowerShell."
    exit 1
}

# Layer 1: Edge OS-SSO Policies (Preserves Edge browser sync & Microsoft Account sign-in)
$edgeKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
$edgePolicies = @{
    'ImplicitSignInEnabled'                = 0
    'MSAWebSiteSSOUsingThisProfileAllowed' = 0
    'AADWebSiteSSOUsingThisProfileEnabled' = 0
    'WebToBrowserSignInEnabled'            = 0
    'SeamlessWebToBrowserSignInEnabled'    = 0
}

if ($PSCmdlet.ShouldProcess($edgeKey, "Apply Layer 1 Edge OS-SSO policies")) {
    New-Item -Path $edgeKey -Force | Out-Null
    foreach ($kv in $edgePolicies.GetEnumerator()) {
        Set-ItemProperty -Path $edgeKey -Name $kv.Key -Value $kv.Value -Type DWord
    }
    Write-Host "[OK] Layer 1 applied: $edgeKey" -ForegroundColor Green
}

# Layer 2: WebView2 Global Loader Policy
# IMPORTANT: Keep value strictly under ~255 chars (WebView2 silently ignores overly long strings!).
$wv2Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments'
$wv2Args = '--disable-features=msLoadOneAuthInBackground,msOneAuthWAM,msForceOneAuthWAM,msCacheWebAccounts,msEnableProfileAADAccountSSO,msEnableProfileMSAAccountSSO,msPinWAMDLLsOnWin10,msEnableAADWebToBrowserSignIn,msAllowMSAPrtSSOForNonMSAProfile'

if ($wv2Args.Length -ge 255) {
    throw "Safety check failed: AdditionalBrowserArguments length ($($wv2Args.Length)) hits WebView2's ~255-char limit."
}

if ($PSCmdlet.ShouldProcess($wv2Key, "Apply Layer 2 WebView2 AdditionalBrowserArguments (len=$($wv2Args.Length))")) {
    New-Item -Path $wv2Key -Force | Out-Null
    Set-ItemProperty -Path $wv2Key -Name '*' -Value $wv2Args -Type String
    Write-Host "[OK] Layer 2 applied: $wv2Key (Length=$($wv2Args.Length))" -ForegroundColor Green
}

# Optional Layer 3: System Background Cloud/Search Policies
if ($IncludeSystemPolicies) {
    $cloudKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'
    $storeKey = 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore'
    $searchKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'

    if ($PSCmdlet.ShouldProcess("HKLM CloudContent / Store / Windows Search", "Apply optional system policies")) {
        New-Item -Path $cloudKey -Force | Out-Null
        Set-ItemProperty -Path $cloudKey -Name 'DisableWindowsConsumerFeatures' -Value 1 -Type DWord
        Set-ItemProperty -Path $cloudKey -Name 'DisableSoftLanding' -Value 1 -Type DWord

        New-Item -Path $storeKey -Force | Out-Null
        Set-ItemProperty -Path $storeKey -Name 'AutoDownload' -Value 2 -Type DWord

        New-Item -Path $searchKey -Force | Out-Null
        Set-ItemProperty -Path $searchKey -Name 'EnableDynamicContentInWSB' -Value 0 -Type DWord
        Set-ItemProperty -Path $searchKey -Name 'AllowCloudSearch' -Value 0 -Type DWord
        Set-ItemProperty -Path $searchKey -Name 'ConnectedSearchUseWeb' -Value 0 -Type DWord

        Write-Host "[OK] Optional Layer 3 applied (CloudContent, WindowsStore AutoDownload=2, Search Cloud Off)" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "Done! Restart running WebView2 apps (or reboot) and run .\Verify-Mitigation.ps1 to confirm." -ForegroundColor Cyan
