<#
.SYNOPSIS
    Live-verifies Layer 1 & Layer 2 policies and inspects all running WebView2 processes
    to confirm oneauth.dll and aadWamExtension.dll are NOT loaded.
.DESCRIPTION
    Does NOT require Administrator privileges for normal user-session WebView2 processes.
#>
[CmdletBinding()]
param()

Write-Host "=== 1. Layer 1: HKLM Edge OS-SSO Policies ===" -ForegroundColor Cyan
$edgeKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
$expectedEdge = @(
    'ImplicitSignInEnabled',
    'MSAWebSiteSSOUsingThisProfileAllowed',
    'AADWebSiteSSOUsingThisProfileEnabled',
    'WebToBrowserSignInEnabled',
    'SeamlessWebToBrowserSignInEnabled'
)
if (Test-Path $edgeKey) {
    $props = Get-ItemProperty $edgeKey
    foreach ($n in $expectedEdge) {
        $v = $props.$n
        $ok = ($v -eq 0)
        $tag = if ($ok) { '[OK]  ' } else { '[MISS]' }
        $col = if ($ok) { 'Green' } else { 'Yellow' }
        Write-Host ("  $tag {0,-38} = {1}" -f $n, $v) -ForegroundColor $col
    }
} else {
    Write-Host "  [MISS] Registry key not found: $edgeKey" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "=== 2. Layer 2: HKLM WebView2 AdditionalBrowserArguments ===" -ForegroundColor Cyan
$wv2Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments'
if (Test-Path $wv2Key) {
    $val = (Get-ItemProperty $wv2Key -Name '*' -ErrorAction SilentlyContinue).'*'
    if ($val) {
        $len = $val.Length
        $lenCol = if ($len -lt 255) { 'Green' } else { 'Red' }
        Write-Host "  Length : $len chars (MUST be < 255 to avoid silent WebView2 drop)" -ForegroundColor $lenCol
        Write-Host "  Value  : $val"
    } else {
        Write-Host "  [MISS] '*' value not set." -ForegroundColor Yellow
    }
} else {
    Write-Host "  [MISS] Registry key not found: $wv2Key" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "=== 3. Live Inspection of Running msedgewebview2.exe Processes ===" -ForegroundColor Cyan
$wv2Procs = Get-CimInstance Win32_Process -Filter "Name='msedgewebview2.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -notmatch '--type=' }

if (-not $wv2Procs) {
    Write-Host "  No top-level msedgewebview2.exe browser host processes currently running." -ForegroundColor Gray
} else {
    foreach ($wp in $wv2Procs) {
        $parent = Get-CimInstance Win32_Process -Filter "ProcessId=$($wp.ParentProcessId)" -ErrorAction SilentlyContinue
        $parentName = if ($parent) { $parent.Name } else { "PID $($wp.ParentProcessId)" }
        $hasFlag = ($wp.CommandLine -match 'msLoadOneAuthInBackground') -and ($wp.CommandLine -match 'msEnableProfileAADAccountSSO') -and ($wp.CommandLine -match 'msPinWAMDLLsOnWin10')

        $badDlls = @()
        $inspectNote = ''
        try {
            $p = Get-Process -Id $wp.ProcessId -ErrorAction Stop
            $mods = $p.Modules | Where-Object { $_.ModuleName -match 'oneauth|aadWamExtension' }
            if ($mods) { $badDlls = @($mods.ModuleName) }
        } catch {
            $inspectNote = ' (AppContainer/protected - run elevated or expected sandbox isolation)'
        }

        $status = if ($badDlls.Count -gt 0 -and $parentName -ieq 'SearchHost.exe') {
            "EXPECTED (AppContainer sandbox ignores Win32 flags; mitigated via Search Cloud policies)"
        } elseif ($badDlls.Count -gt 0) {
            "LOADED: $($badDlls -join ', ')"
        } elseif ($inspectNote) {
            "INACCESSIBLE$inspectNote"
        } else {
            "CLEAN (0 oneauth/aadWamExtension DLLs)"
        }

        $col = if ($badDlls.Count -gt 0 -and $parentName -ieq 'SearchHost.exe') { 'Cyan' } elseif ($badDlls.Count -gt 0) { 'Red' } elseif ($hasFlag) { 'Green' } else { 'Yellow' }
        Write-Host ("  PID={0,-6} Host={1,-24} FlagsApplied={2,-5} | {3}" -f $wp.ProcessId, $parentName, $hasFlag, $status) -ForegroundColor $col
    }
}
