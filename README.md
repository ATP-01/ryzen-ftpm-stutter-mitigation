# Ryzen fTPM Stutter Mitigation & Root Cure (No BIOS Update / Keep Microsoft Account)

English | [简体中文](./README.zh-CN.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![OS: Windows 10/11](https://img.shields.io/badge/OS-Windows%2010%2F11-0078D6.svg)](#)

**A battle-tested, 100% reversible Two-Tier solution for intermittent 1–2 second audio + mouse freezes on legacy AMD Ryzen 5000 laptops stuck on pre-AGESA 1.2.0.7 BIOS (AMD Advisory `PA-410`) — without flashing risky modded BIOSes or leaving your Microsoft Account.**

> **Not sure if your freeze is caused by AMD fTPM vs. a kernel driver/DPC/NVMe issue?**
> Diagnose it first with our companion tool: [**win-flight-recorder**](https://github.com/ATP-01/win-flight-recorder) (zero-ADK pure-Python ETW analyzer — catches all-core hardware freeze holes that LatencyMon misses!).

---

## Choose Your Tier (Both 100% Reversible & Keep Microsoft Account)

Through live ETW kernel forensics, we proved there are **TWO separate triggers** hitting vulnerable pre-AGESA 1.2.0.7 AMD fTPM firmware (`3.57.x`) on Windows 11:

1. **User-space apps** (especially third-party **WebView2** apps silently loading `oneauth.dll` + `aadWamExtension.dll` → `wlidsvc` → `tbs.dll` → fTPM).
2. **Windows kernel itself** (`cng.sys` / `PID 4 System`) polling `tpm.sys` (`TPM2_GetRandom`) every **~8–9 minutes** for entropy pool reseeding — the exact same bug Linux kernel `6.4+` patched by blocklisting AMD fTPM `hwrng`!

| Tier | What It Does | Stutter Reduction | Keeps TPM 2.0 / BitLocker / Valorant / Hardware Passkeys? | Keeps Microsoft Account & Fingerprint? |
|---|---|---|---|---|
| **Tier 1** (`1-Apply-Mitigation.cmd`) | Global `HKLM` Edge + WebView2 9-flag policy (`235` chars, `< 255` limit) | Eliminates **all** app/WebView2-triggered stutters (zero `oneauth.dll` / `wlidsvc` activity); only rare kernel RNG stalls remain | **YES (100% intact)** | **YES (100% intact)** |
| **Tier 2** (`4-Toggle-TPM-Driver-Advanced.cmd`) | Cleanly disables `Services\TPM` (`Start=4`, zero BIOS mod, zero renaming `tpm.sys`) with built-in BitLocker safety guard | **100% complete cure** (also stops kernel `cng.sys → tpm.sys` ~9-min RNG polling!) | **NO** while disabled (BitLocker MUST be OFF; Valorant Vanguard & old TPM passkeys won't work until restored) | **YES!** On Win11 Personal, sign in once with password → re-enroll **software-mode PIN + Fingerprint**! |

---

## Quick Start (Out-of-the-Box Download — Just Double-Click)

Download **`ryzen-ftpm-stutter-mitigation-v1.1.0.zip`** from [**Releases**](https://github.com/ATP-01/ryzen-ftpm-stutter-mitigation/releases/latest) and unzip it anywhere.

### Tier 1: Zero Side-Effects Mitigation (Start Here)
1. Double-click **`1-Apply-Mitigation.cmd`** (choose `[1] Standard` or `[2] Full`, and accept UAC).
2. Restart running WebView2 apps (or reboot), then double-click **`2-Verify-Mitigation.cmd`** to verify `oneauth.dll` and `aadWamExtension.dll` are eliminated (`CLEAN`).
3. Roll back anytime via **`3-Revert-Mitigation.cmd`**.

### Tier 2 (Optional Advanced): 100% Complete Cure by Detaching `tpm.sys`
If you have **NO BitLocker**, don't play TPM-mandatory anti-cheat games (e.g., Valorant), and want to eliminate even the remaining ~8–9 min kernel `cng.sys → tpm.sys` RNG freezes:

> **Mandatory 30-Second Anti-Lockout Checklist BEFORE Tier 2:**
> 1. Confirm **BitLocker is OFF** on all drives (`4-Toggle-TPM-Driver-Advanced.cmd` option `[1]` checks this automatically and **refuses to disable TPM** if BitLocker is active).
> 2. In *Settings → Accounts → Sign-in options → Additional settings*, turn **OFF** *"For improved security, only allow Windows Hello sign-in for Microsoft accounts on this device"*.
> 3. Press **`Win + L`** and test signing in with your **Microsoft Account password** once!
> 4. Note: Existing device-bound Windows Hello Passkeys sealed to the TPM will be unusable while TPM is disabled (cloud/phone/Bitwarden/1Password passkeys are unaffected).

Then:
1. Double-click **`4-Toggle-TPM-Driver-Advanced.cmd`** → run `[1]` to audit safety, then `[2]` to set `HKLM:\SYSTEM\CurrentControlSet\Services\TPM\Start = 4` (keeps `AMD PSP 10.0 Device` untouched and never renames `tpm.sys`).
2. Reboot. If lock screen says PIN unavailable, click **Sign-in options → Password** to enter desktop.
3. Open *Settings → Accounts → Sign-in options* → re-create your PIN and re-enroll your **Fingerprint** (Windows 11 Personal falls back cleanly to software-protected PIN + Fingerprint!).
4. Want to undo anytime? Run **`4-Toggle-TPM-Driver-Advanced.cmd`** → `[3]` (`Start = 3`) and reboot — everything (including original TPM passkeys) comes right back!

---

## Key Forensic Findings (Why This Repo Exists)

Full millisecond-level ETW captures & timelines are documented in [docs/CASE_STUDY.md](docs/CASE_STUDY.md):

1. **Hidden Trigger #1 (User-space)**: Ordinary non-Microsoft WebView2 desktop apps silently load `oneauth.dll` + `aadWamExtension.dll` → `TokenBroker` → `wlidsvc` → `tbs.dll` → **18×66 ms all-core hardware freeze (`1,146 ms`)** + `21× Audio Event 118` while `Max DPC = 0.44 ms`.
2. **Undocumented WebView2 ~255-char (`MAX_PATH`) Limit**: Setting `AdditionalBrowserArguments` (`*`) over ~255 chars causes WebView2 to **silently ignore the entire policy**. Our live-verified **235-char, 9-feature** list (including `msPinWAMDLLsOnWin10`, `msEnableAADWebToBrowserSignIn`, `msAllowMSAPrtSSOForNonMSAProfile`) eliminates both `oneauth.dll` and `aadWamExtension.dll` even in WebView2 apps loading external websites.
3. **Hidden Trigger #2 (Kernel-space)**: In a follow-up 51-minute trace (`7.28M` events, `0` dropped) with **0 `oneauth.dll` loads** and `wlidsvc` completely stopped, `SampledProfile` caught `PID=4 (System) TID=488` calling `tpm.sys` on a clockwork **~8–9 minute cadence** (`11:03:12`, `11:12:11`, `11:21:10`, `11:29:11`, and `11:37:59.554` — **1.2 ms before an 18×66 ms = `1,156 ms` freeze**!), proving Windows `cng.sys` kernel RNG reseeding hits the same AMD `PA-410` SPI-flash stall even when user-space is completely quiet.
4. **Why NOT Modded BIOS**: AMD fTPM firmware runs inside the cryptographically signed AMD PSP. Community tools like `Smokeless_UMAF` can only disable fTPM (not upgrade firmware `3.57.x` to `3.92+`), while flashing untrusted modded BIOSes risks bricking the laptop. Cleanly setting `Services\TPM Start=4` achieves the exact same 100% cure with **zero brick risk**.

---

## CLI / PowerShell Usage

```powershell
# Tier 1: Apply / Verify / Revert
.\scripts\Apply-WebView2Mitigation.ps1                  # Add -IncludeSystemPolicies for full cleanup
.\scripts\Verify-Mitigation.ps1                         # Non-elevated live check
.\scripts\Revert-WebView2Mitigation.ps1 -IncludeSystemPolicies

# Tier 2: Inspect / Disable / Restore TPM Driver
.\scripts\Set-TpmDriverState.ps1 -Action Status         # Read-only BitLocker & TPM audit
.\scripts\Set-TpmDriverState.ps1 -Action Disable        # Admin; aborts if BitLocker is active
.\scripts\Set-TpmDriverState.ps1 -Action Enable         # Admin; restores Start=3
```

## License

[MIT](LICENSE)
