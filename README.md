# Ryzen fTPM Stutter Mitigation (No BIOS Update / Keep Microsoft Account)

English | [简体中文](./README.zh-CN.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![OS: Windows 10/11](https://img.shields.io/badge/OS-Windows%2010%2F11-0078D6.svg)](#)

**A proven, reversible mitigation for intermittent 1–2 second audio + mouse freezes on legacy AMD Ryzen 5000 laptops stuck on pre-AGESA 1.2.0.7 BIOS (AMD Advisory `PA-410`) — without switching away from your Microsoft Account or breaking Edge sync.**

> **Not sure if your freeze is caused by AMD fTPM vs. a kernel driver/DPC/NVMe issue?**
> Capture and diagnose it first with our companion tool: [**win-flight-recorder**](https://github.com/ATP-01/win-flight-recorder) (zero-ADK pure-Python ETW analyzer — catches all-core hardware freeze holes that LatencyMon misses!).

---

## Why This Exists

Many 2021-era AMD Ryzen 5000 laptops (e.g., Xiaomi Mi Notebook Pro 14 Ryzen Edition and several older OEM thin-and-lights) stopped receiving BIOS updates **before AMD AGESA 1.2.0.7** (fTPM firmware `3.57.x` instead of `3.92+`), and their locked OEM BIOS has **no toggle to disable fTPM**.

Whenever Windows performs certain TPM NVRAM/crypto operations (AMD Advisory **PA-410**), the SPI flash bus stalls and **freezes all CPU cores simultaneously for 1–2 seconds**, causing:
- Robotic/stuttering audio (`Microsoft-Windows-Audio Event 118: Pump: missed deadline`)
- Frozen mouse cursor & UI
- **LatencyMon reports completely normal latency** (`Max DPC < 0.5 ms`, `Max ISR < 0.2 ms`) because the stall happens below the OS kernel!

Most advice online tells you to abandon your Microsoft Account, wipe Windows, or disable TPM entirely. **We captured a live freeze with ETW and uncovered a hidden, preventable trigger.**

---

## The Hidden Trigger We Caught Live

Using a 288 MB RAM-only WPR circular trace (`0` dropped events), we caught the exact millisecond chain behind a random 1.15-second desktop freeze while simply opening a **non-Microsoft desktop app built on WebView2**:

```text
Third-party WebView2 app opens
  └─► msedgewebview2.exe loads oneauth.dll (+0 ms)
        └─► loads aadWamExtension.dll (+27 ms)
              └─► TokenBroker (svchost) -> BackgroundTaskHost (AAD.Core.dll) (+90 ms)
                    └─► wlidsvc (svchost) loads wlidsvc.dll (+143 ms) & tbs.dll [TPM Base Services] (+187 ms)
                          └─► 35 ms later: 18 consecutive full-CPU hardware freeze holes
                              (16 × 63–69 ms + 47 ms + 40 ms = 1,146.4 ms total silence; max DPC only 0.44 ms!)
                                └─► audiodg.exe: 21× Audio Event 118 (Pump missed deadline, -506 ms)
```

Even when you **never open Microsoft Store, Widgets, or Edge**, ordinary third-party WebView2 apps silently load `oneauth.dll` and `aadWamExtension.dll` to probe your Windows OS account (WAM / `wlidsvc` / `tbs.dll`), hammering the buggy pre-AGESA 1.2.0.7 fTPM!

Read the full millisecond-by-millisecond forensic proof in [docs/CASE_STUDY.md](docs/CASE_STUDY.md).

---

## The Undocumented WebView2 Length-Limit Gotcha (~255 chars)

During live testing we discovered a critical, undocumented trap:
- If the `HKLM\...\WebView2\AdditionalBrowserArguments` string (`*`) exceeds **~255/260 characters (`MAX_PATH`)**, the WebView2 loader **silently ignores the entire policy** and reverts to default flags (reloading `oneauth.dll`!).
- Our script uses a carefully trimmed **235-character, 9-feature** `--disable-features` list (including `msPinWAMDLLsOnWin10`, `msEnableAADWebToBrowserSignIn`, and `msAllowMSAPrtSSOForNonMSAProfile`) that merges cleanly into WebView2 and eliminates **both** `oneauth.dll` and `aadWamExtension.dll` — even in WebView2 apps that load external web pages.

---

## Quick Start (100% Reversible)

### Option A: Out-of-the-Box Download (Recommended — Just Double-Click)

1. Download the latest release zip (**`ryzen-ftpm-stutter-mitigation-v1.0.1.zip`**) from [**Releases**](https://github.com/ATP-01/ryzen-ftpm-stutter-mitigation/releases/latest) and unzip it anywhere.
2. Double-click **`1-Apply-Mitigation.cmd`** (choose `[1] Standard` or `[2] Full`, and accept the UAC prompt).
3. Restart your running WebView2 apps (or reboot), then double-click **`2-Verify-Mitigation.cmd`** to verify `oneauth.dll` and `aadWamExtension.dll` are completely eliminated.
4. Want to undo everything anytime? Double-click **`3-Revert-Mitigation.cmd`**.

### Option B: PowerShell / CLI Usage

#### 1. Apply the 2-Layer Global Policy (Administrator PowerShell)

```powershell
# Layer 1 (Edge OS-SSO policies) + Layer 2 (WebView2 235-char 9-feature global loader policy)
# Keeps your Microsoft Account and Edge bookmark/password sync working!
.\scripts\Apply-WebView2Mitigation.ps1

# Optional: also disable Windows CloudContent, Store auto-download, and Search cloud highlights
.\scripts\Apply-WebView2Mitigation.ps1 -IncludeSystemPolicies
```

> Supports `-WhatIf` if you want to preview every registry key before writing.

### 2. Restart Running WebView2 Apps & Verify Live

Close and reopen your WebView2 apps (or reboot), then run (no admin required):

```powershell
.\scripts\Verify-Mitigation.ps1
```

Expected output for Win32 WebView2 apps:
```text
Length : 235 chars (MUST be < 255 to avoid silent WebView2 drop)
PID=... Host=YourWebView2App.exe  FlagsApplied=True  | CLEAN (0 oneauth/aadWamExtension DLLs)
```

> **Note on `SearchHost.exe`**: Windows Search runs inside an AppContainer sandbox and ignores Win32 `AdditionalBrowserArguments`. Running with `-IncludeSystemPolicies` (or turning off *Microsoft Account* & *Work/School Account* under *Settings → Privacy & security → Search*) suppresses its cloud-account probes cleanly.

### 3. Roll Back Anytime (One Command)

```powershell
.\scripts\Revert-WebView2Mitigation.ps1 -IncludeSystemPolicies
```

---

## What Else Helps (Optional Complementary Tweaks)

1. **Remove / disable background permissions** for UWP apps you don't use (e.g., Widgets `MicrosoftWindows.Client.WebExperience`, Cross-Device `MicrosoftWindows.CrossDevice`, Store background tasks).
2. **Disable Windows Hello / PIN** if you don't rely on it, or simply keep your Microsoft Account + apply this mitigation to cut the most frequent background TPM triggers dramatically.
3. **Always verify first**: Hardware freezes can also come from NVMe SSDs, GPU drivers, or Wi-Fi DPC spikes. Use [**win-flight-recorder**](https://github.com/ATP-01/win-flight-recorder) to confirm your exact root cause.

## License

[MIT](LICENSE)
