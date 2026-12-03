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
