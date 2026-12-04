# Forensic Case Study: Catching a Live AMD Ryzen 5000 fTPM Freeze Triggered by WebView2

[简体中文](./CASE_STUDY.zh-CN.md)

## 1. Environment Profile (Sanitized)

- **Platform**: 2021-era AMD Ryzen 7 5800H laptop (16 logical CPUs, integrated Radeon graphics)
- **BIOS / fTPM**: OEM BIOS dated late 2021, AMD fTPM firmware `3.57.0.5` (pre-AGESA 1.2.0.7, affected by AMD Advisory **PA-410**; no BIOS toggle to disable fTPM)
- **OS**: Windows 11 Pro (26H2)
- **Symptom**: Random 1–2 second freezes where both the mouse cursor and audio stutter/drop out simultaneously, with completely normal LatencyMon readings.

## 2. Why LatencyMon Missed It

In our 13-minute WPR circular trace (`88.75 MB`, `6,719,641` events, `0` dropped events):
- **Max Kernel DPC duration**: `0.44 ms`
- **Max Kernel ISR duration**: `0.13 ms`
- **Kernel driver CPU profile**: Completely healthy across all 13 minutes (no runaway audio, GPU, Wi-Fi, or security driver).

Yet during a 1.3-second window, **all 16 CPU cores stopped emitting ETW events simultaneously** in a textbook hardware/firmware sawtooth pattern:

```text
  68.72 ms | T+0.000s -> T+0.069s
  66.57 ms | T+0.079s -> T+0.146s
  64.68 ms | T+0.156s -> T+0.221s
  67.33 ms | T+0.231s -> T+0.298s
  68.69 ms | T+0.310s -> T+0.378s
  ... (16 consecutive 63-69 ms holes + 47.18 ms + 39.63 ms) ...
  Total frozen time: 1,146.4 ms over 1,314 ms wall time (~87% complete CPU halt)
```

Immediately as CPU execution resumed, `audiodg.exe` logged **21 consecutive `Microsoft-Windows-Audio` Event 118** (`Pump: missed deadline!`, late by `-506.22 ms`).

## 3. Exact Millisecond Trigger Chain

Scanning all `ProcessStart` and `ImageLoad` events across the entire 13-minute trace revealed that `oneauth.dll` and `aadWamExtension.dll` loaded **exactly once** — literally **222 ms before the freeze began**:

| Offset from Freeze | Process | Event / DLL Loaded | Role |
|---:|---|---|---|
| `-3,659 ms` | Third-party desktop app | Process started | Launches embedded WebView2 UI |
| `-222 ms` | `msedgewebview2.exe` | **`oneauth.dll`** | Microsoft OneAuth background SSO probe |
| `-215 ms` | `msedgewebview2.exe` | `Windows.Security.Authentication.Web.Core.dll` | Invokes Windows Web Account Manager (WAM) |
| `-211 ms` | `svchost.exe (TokenBroker)` | WAM broker activated | Coordinates OS token request |
| `-195 ms` | `msedgewebview2.exe` | **`aadWamExtension.dll`** | Entra/AAD WAM SSO extension |
| `-132 ms` | `BackgroundTaskHost.exe` | `AAD.Core.dll` | `WebAccountProvider` background task |
| `-79 ms` | `svchost.exe (wlidsvc)` | `wlidsvc.dll` | Microsoft Account Sign-in Assistant |
| **`-35 ms`** | `svchost.exe (wlidsvc)` | **`tbs.dll`** | **TPM Base Services — calls into AMD fTPM** |
| **`0 ms`** | **All 16 CPU cores** | **18× global hardware freeze holes (`1,146.4 ms`)** | **AMD fTPM SPI-flash stall (PA-410)** |
| `+1,216 ms` | `audiodg.exe` | 21× `Audio Event 118` | Audible glitch / dropout |

Throughout the preceding 12+ active minutes of trace data, there were **zero** global gaps ≥ 30 ms.

## 4. Designing & Live-Verifying the Mitigation

### First Attempt & Discovery of the ~255-char WebView2 Limit
When we initially set `HKLM:\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments` (`*`) to a 10-feature, **296-character** `--disable-features=...` string:
- Upon restarting the WebView2 app, inspecting its `Win32_Process.CommandLine` revealed that WebView2 **dropped our entire `AdditionalBrowserArguments` string** and silently fell back to its default flags — reloading `oneauth.dll` and `aadWamExtension.dll`!
- Trimming the policy to a **152-character, 6-feature** list immediately cleared local WebView2 apps. However, follow-up live testing on a third-party WebView2 app that loads external web pages revealed it still loaded `aadWamExtension.dll` (even with `oneauth.dll` blocked).
- Expanding to a **235-character, 9-feature** string (adding `msPinWAMDLLsOnWin10`, `msEnableAADWebToBrowserSignIn`, and `msAllowMSAPrtSSOForNonMSAProfile` — still safely below the ~255-char limit):
  ```text
  --disable-features=msLoadOneAuthInBackground,msOneAuthWAM,msForceOneAuthWAM,msCacheWebAccounts,msEnableProfileAADAccountSSO,msEnableProfileMSAAccountSSO,msPinWAMDLLsOnWin10,msEnableAADWebToBrowserSignIn,msAllowMSAPrtSSOForNonMSAProfile
  ```
  immediately succeeded: WebView2 merged all 9 flags cleanly into its runtime command line, and live DLL inspection confirmed **zero** loads of `oneauth.dll`, `aadWamExtension.dll`, and `MicrosoftAccountWAMExtension.dll` even on external-web WebView2 apps.

### Survival Across Edge / WebView2 Updates
- Storing Layer 1 and Layer 2 under `HKLM:\SOFTWARE\Policies\Microsoft\Edge\...` survives Edge & WebView2 auto-updates cleanly and applies to all users on the machine.
- Use `scripts/Verify-Mitigation.ps1` after major WebView2 runtime updates to verify that the feature names remain effective.

## 5. Follow-Up 51-Minute Trace: Catching the Kernel's Own `cng.sys -> tpm.sys` ~9-Minute RNG Polling

After applying the 9-flag WebView2 mitigation, user-space stutters dropped dramatically. To verify whether any other trigger remained, we ran a 51-minute capture (`288 MB`, `7,281,628` events, `0` dropped) and caught one remaining `1,156 ms` freeze (`18` consecutive 65–70 ms gaps + `24× Audio Event 118`):

- **`oneauth.dll` loads across all 51 minutes**: **`0`**
- **`wlidsvc` service status**: **`Stopped`** (never launched!)
- **New `PROC` / `IMG` / `THRD` events in the 5 seconds before freeze**: **`0`**

Mapping every `SampledProfile` instruction pointer back to kernel drivers and thread IDs revealed the true second culprit — **the Windows kernel itself (`PID=4 System, TID=488`) calling `tpm.sys` every ~8–9 minutes**:

```text
[11:03:12.150] PID=4 (System) TID=488 | tpm.sys
[11:12:11.172] PID=4 (System) TID=488 | tpm.sys  (+8m 59s)
[11:21:10.477] PID=4 (System) TID=488 | tpm.sys  (+8m 59s)
[11:29:11.393] PID=4 (System) TID=488 | tpm.sys  (+8m 01s)
[11:37:59.554] PID=4 (System) TID=488 | tpm.sys  (+8m 48s -> -1.2 ms before 18x66 ms freeze!)
[11:38:00.893] PID=4 (System) TID=488 | tpm.sys  (returns immediately after freeze ends!)
```

### Root Mechanism & Tier-2 Resolution
- Windows `cng.sys` (`Microsoft-Windows-Crypto-RNG`) periodically polls `tpm.sys` (`TPM2_GetRandom`) every ~8–9 minutes to reseed the kernel entropy pool. While most polls finish harmlessly in a few milliseconds (`11:03`–`11:29`), whenever the legacy `3.57.0.5` AMD fTPM firmware hits an internal SPI-flash erase/write cycle during one of these polls (`11:37:59.554`), it halts all 16 CPU cores for `1.15 s`.
- Notably, **Linux kernel 6.4+** fixed this exact symptom by blocklisting `hwrng` (`TPM2_GetRandom`) on affected AMD fTPM versions, whereas Windows exposes no separate toggle to disable `cng.sys` TPM entropy harvesting while keeping `tpm.sys` attached.
- **Tier-2 Cure (Verified Live)**: Because Device Manager grays out "Disable device" on `ACPI\MSFT0101`, setting `HKLM:\SYSTEM\CurrentControlSet\Services\TPM\Start = 4` (via `scripts/Set-TpmDriverState.ps1 -Action Disable`, after verifying BitLocker is OFF and password sign-in works via `Win+L`) cleanly prevents Windows PnP from attaching the fTPM device (`CM_PROB_DISABLED_SERVICE`, `Win32_Tpm` empty, `AMD PSP 10.0 Device` stays `OK`, zero BIOS modding and zero renaming `tpm.sys`). Upon rebooting on Windows 11 Personal, signing in once with the Microsoft Account password allowed re-enrolling both **PIN and Fingerprint in software protection mode** while keeping the Microsoft Account intact.

