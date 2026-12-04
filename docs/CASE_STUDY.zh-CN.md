# 深度排障复盘：一次由第三方 WebView2 应用引爆的 AMD Ryzen 5000 fTPM 冻屏现场

[English](./CASE_STUDY.md)

## 1. 脱敏后的环境画像

- **硬件平台**：2021 年款 AMD Ryzen 7 5800H 笔记本（16 逻辑核心，Radeon 核显）
- **BIOS / fTPM**：OEM BIOS 停更于 2021 年底，AMD fTPM 固件版本 `3.57.0.5`（早于 AGESA 1.2.0.7，命中 AMD 官方公告 **PA-410**；BIOS 无关闭 fTPM 选项）
- **系统**：Windows 11 专业版（26H2）
- **症状**：毫无规律地偶发 1–2 秒整机卡死，鼠标与音频同步电音/断流；使用 LatencyMon 监测却显示完全正常。

## 2. 为什么 LatencyMon 抓不到？

在我们抓到的 13 分钟 WPR 环形缓冲记录（`88.75 MB`，`6,719,641` 条事件，`0` 丢事件）中：
- **内核最大 DPC 耗时**：仅 `0.44 ms`
- **内核最大 ISR 耗时**：仅 `0.13 ms`
- **驱动 CPU 占比**：13 分钟内所有内核驱动（显卡、网卡、文件系统、安全软件）全部健康，无任何异常抖动。

但在卡死的 1.3 秒窗口内，**全机 16 个逻辑核心同时停止产生任何 ETW 事件**，呈现出极其典型的硬件/固件锯齿状冻结特征：

```text
  68.72 ms | T+0.000s -> T+0.069s
  66.57 ms | T+0.079s -> T+0.146s
  64.68 ms | T+0.156s -> T+0.221s
  67.33 ms | T+0.231s -> T+0.298s
  68.69 ms | T+0.310s -> T+0.378s
  ……（连续 16 个 63–69 ms 空洞 + 47.18 ms + 39.63 ms）……
  累计硬件冻结时长：1,146.4 ms（在 1,314 ms 真实时间内，CPU 约 87% 时间彻底停摆）
```

刚一恢复调度，`audiodg.exe` 立刻连续喷出 **21 条 `Microsoft-Windows-Audio` Event 118**（`Pump: missed deadline!`，最严重迟到 `-506.22 ms`）。

## 3. 毫秒级完整触发链

把 13 分钟内所有 `ProcessStart` 和 `ImageLoad` 事件拉通扫描后，我们发现 `oneauth.dll` 与 `aadWamExtension.dll` **整整 13 分钟只加载过这一次**，而且正好就发生在冻屏开始前 **222 ms**：

| 距冻屏开始 | 进程 | 事件 / 加载模块 | 作用 |
|---:|---|---|---|
| `-3,659 ms` | 第三方桌面应用 | 进程启动 | 内嵌 WebView2 界面 |
| `-222 ms` | `msedgewebview2.exe` | **`oneauth.dll`** | 微软 OneAuth 后台 SSO 探测 |
| `-215 ms` | `msedgewebview2.exe` | `Windows.Security.Authentication.Web.Core.dll` | 调用 Windows Web 账户管理器（WAM） |
| `-211 ms` | `svchost.exe (TokenBroker)` | WAM 代理激活 | 协调系统令牌请求 |
| `-195 ms` | `msedgewebview2.exe` | **`aadWamExtension.dll`** | AAD/Entra WAM 扩展探测 |
| `-132 ms` | `BackgroundTaskHost.exe` | `AAD.Core.dll` | `WebAccountProvider` 后台任务 |
| `-79 ms` | `svchost.exe (wlidsvc)` | `wlidsvc.dll` | Microsoft Account 登录助手 |
| **`-35 ms`** | `svchost.exe (wlidsvc)` | **`tbs.dll`** | **TPM 基础服务——直接调用 AMD fTPM** |
| **`0 ms`** | **全机 16 个 CPU 核心** | **18 次连续全局冻屏空洞（`1,146.4 ms`）** | **AMD fTPM SPI Flash 总线卡死（PA-410）** |
| `+1,216 ms` | `audiodg.exe` | 21 次 `Audio Event 118` | 人耳可闻的音频爆音/卡顿 |

而在此之前长达 12 分钟以上的活跃使用期内，全机 **0 次 ≥ 30 ms 的全局卡顿空洞**。

## 4. 缓解策略设计与踩坑实录

### 实测踩出的 WebView2 ~255 字符隐藏上限
在第一轮加固时，我们把 `HKLM:\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments` 的 `*` 值写成了包含 10 个特性开关、总长 **296 字符** 的字符串：
- 重启 WebView2 应用后，通过检查 `Win32_Process.CommandLine` 发现：WebView2 加载器**静默丢弃了整条自定义参数**，退回默认参数并重新加载了 `oneauth.dll` 和 `aadWamExtension.dll`！
- 当我们先精简到 **152 字符、6 个核心特性开关** 后，仅加载本地界面的 WebView2 应用立刻清零；但在进一步测试**会加载真实外网页面的第三方 WebView2 应用**时，发现虽然 `oneauth.dll` 已被拦住，却仍会漏加载 `aadWamExtension.dll`。
- 随后我们补入 `msPinWAMDLLsOnWin10`、`msEnableAADWebToBrowserSignIn` 和 `msAllowMSAPrtSSOForNonMSAProfile`，组成总长 **235 字符、9 个核心特性开关**（依然稳稳低于 ~255 字符上限）：
  ```text
  --disable-features=msLoadOneAuthInBackground,msOneAuthWAM,msForceOneAuthWAM,msCacheWebAccounts,msEnableProfileAADAccountSSO,msEnableProfileMSAAccountSSO,msPinWAMDLLsOnWin10,msEnableAADWebToBrowserSignIn,msAllowMSAPrtSSOForNonMSAProfile
  ```
  重新拉起加载外网的 WebView2 应用后，9 个开关全部完整合并进了命令行，且实测进程模块列表中 **`oneauth.dll`、`aadWamExtension.dll` 与 `MicrosoftAccountWAMExtension.dll` 全部彻底清零**。

### 关于 Edge / WebView2 更新后的持久性
- 两层策略均写入 `HKLM:\SOFTWARE\Policies\Microsoft\Edge\...`，不会被 Edge 或 WebView2 常规升级覆盖，且对本机所有用户全局生效。
- 在 WebView2 大版本升级后，可随时运行 `scripts/Verify-Mitigation.ps1` 确认特性开关仍处于生效状态。

## 5. 51 分钟复测新突破：抓到 Windows 内核 `cng.sys → tpm.sys` 每 8~9 分钟定时采熵

应用 9 参数 WebView2 缓解后，日常开软件触发的卡顿已大幅下降。为了验证是否还存在其他暗线，我们录制了一份长达 **51 分钟** 的满格环形抓包（`288 MB`，`7,281,628` 条事件，`0` 丢事件），结果又抓到了一次 `1,156 ms` 冻屏（连续 `18` 个 65–70 ms 空洞 + `24 次 Audio Event 118`）：

- **整整 51 分钟内 `oneauth.dll` 加载次数**：**`0`**
- **`wlidsvc` 服务状态**：**`Stopped`（全程未启动！）**
- **冻屏前 5 秒内新进程 / 新 DLL / 新线程事件**：**`0`**

将 `SampledProfile` 指令地址映射到驱动模块与线程 ID 后，真正藏在最底层的第二号元凶现身——**Windows 内核自身（`PID=4 System, TID=488`）每隔 ~8~9 分钟准时调用一次 `tpm.sys`**：

```text
[11:03:12.150] PID=4 (System) TID=488 | tpm.sys
[11:12:11.172] PID=4 (System) TID=488 | tpm.sys  （+8分59秒）
[11:21:10.477] PID=4 (System) TID=488 | tpm.sys  （+8分59秒）
[11:29:11.393] PID=4 (System) TID=488 | tpm.sys  （+8分01秒）
[11:37:59.554] PID=4 (System) TID=488 | tpm.sys  （+8分48秒 —— 仅 1.2 ms 后爆发 18×66 ms 冻屏！）
[11:38:00.893] PID=4 (System) TID=488 | tpm.sys  （冻屏结束瞬间返回！）
```

### 底层机理与第二级彻底根治验证
- Windows 内核 `cng.sys`（`Microsoft-Windows-Crypto-RNG`）每 8~9 分钟会调一次 `tpm.sys`（`TPM2_GetRandom`）收集硬件熵给系统随机数池重新播种。多数时候仅耗时几毫秒（如 `11:03`~`11:29`），但只要老款 `3.57.0.5` AMD fTPM 固件恰好在某次采熵时撞上内部 SPI Flash 擦写周期（`11:37:59.554`），全机 16 核就会被焊死 1.15 秒。
- **Linux 内核 6.4+** 正是靠在内核黑名单禁用受影响 AMD fTPM 的 `hwrng`（`TPM2_GetRandom`）彻底修掉了此问题，但 Windows 未提供单独关闭 `cng.sys` 向 TPM 采熵的开关。
- **第二级根治实测**：由于设备管理器里 `ACPI\MSFT0101` 的“禁用设备”按钮被灰掉，通过设置 `HKLM:\SYSTEM\CurrentControlSet\Services\TPM\Start = 4`（使用内置 BitLocker 防护校验的 `scripts/Set-TpmDriverState.ps1 -Action Disable`，并提前关闭“仅允许 Windows Hello 登录”且通过 `Win+L` 测通密码登录），重启后设备管理器中 `受信任的平台模块 2.0` 进入 `CM_PROB_DISABLED_SERVICE` 断开状态（`Win32_Tpm` 为空、`AMD PSP 10.0 Device` 正常 `OK`，无需魔改 BIOS 也不必改名 `tpm.sys`）。重启后在 Windows 11 个人版下用微软账户密码登录一次，即可成功在**软件保护模式下重新录入 PIN 与指纹**，完整保留微软账户与指纹解锁。

