# AMD Ryzen 5000 笔记本 fTPM 卡顿缓解方案（免更新 BIOS / 保留微软账户）

[English](./README.md) | 简体中文

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![OS: Windows 10/11](https://img.shields.io/badge/OS-Windows%2010%2F11-0078D6.svg)](#)

**专为停更在 AGESA 1.2.0.7 之前的老款 AMD Ryzen 5000 笔记本（AMD 公告 `PA-410`）打造的实测有效、100% 可逆的 1–2 秒音频爆音/鼠标冻屏缓解方案——无需退出微软账户，也不破坏 Edge 书签/密码同步。**

> **还不确定你的卡顿到底是不是 AMD fTPM 引起的？**
> 推荐先用配套通用抓包工具 [**win-flight-recorder**](https://github.com/ATP-01/win-flight-recorder)（零 ADK 纯 Python ETW 鉴证器）抓一次现场，它能直接识别 LatencyMon 抓不到的全核硬件冻屏空洞。

---

## 问题背景

2021 年前后发布的大量 AMD Ryzen 5000 轻薄本（如小米笔记本 Pro 14 锐龙版及多款旧款 OEM 机型），厂商 BIOS 停更在 **AGESA 1.2.0.7 之前**（fTPM 固件停留在 `3.57.x` 而非修复后的 `3.92+`），且 OEM 锁死了 BIOS，**没有任何关闭 fTPM 的开关**。

当 Windows 后台触发特定 TPM 校验/NVRAM 操作时（AMD 官方公告 **PA-410**），SPI Flash 总线阻塞会导致**全机所有 CPU 核心同时硬件卡死 1–2 秒**：
- 声音出现机械电音/卡顿爆音（`Microsoft-Windows-Audio Event 118: Pump: missed deadline`）
- 鼠标指针与画面瞬间冻住
- **LatencyMon 查不出来**：因为卡死发生在操作系统内核之下，软件层面的 DPC/ISR 耗时完全正常（实测最大 DPC 仅 `0.44 ms`、最大 ISR 仅 `0.13 ms`）

网上常见方案大多要求“彻底退出微软账户/重装系统/买外置 TPM”，但我们通过 ETW 抓包发现了日常最容易被忽略的**高频隐蔽诱因**。

---

## 我们实测抓到的隐蔽触发链

通过 288 MB 纯内存环形 WPR 抓包（`0` 丢事件），我们在打开一个**普通第三方 WebView2 桌面应用**时，抓到了完整的毫秒级触发证据链：

```text
启动第三方 WebView2 应用
  └─► msedgewebview2.exe 加载 oneauth.dll (+0 ms)
        └─► 加载 aadWamExtension.dll (+27 ms)
              └─► TokenBroker (svchost) -> BackgroundTaskHost (AAD.Core.dll) (+90 ms)
                    └─► wlidsvc (svchost) 加载 wlidsvc.dll (+143 ms) 与 tbs.dll [TPM 基础服务] (+187 ms)
                          └─► 仅 35 ms 后：全机 16 核爆发 18 次连续硬件冻屏空洞
                              （16 × 63–69 ms + 47 ms + 40 ms = 累计冻结 1,146.4 ms，期间最大 DPC 仅 0.44 ms！）
                                └─► audiodg.exe 连续报 21 次 Audio Event 118（音频泵错失截止时间 -506 ms）
```

也就是说，哪怕你**完全不打开微软商店、小组件或 Edge**，日常任意第三方 WebView2 应用启动时，内核都会静默加载 `oneauth.dll` 和 `aadWamExtension.dll` 去探测系统微软账户（WAM → `wlidsvc` → `tbs.dll`），从而反复引爆老版本 fTPM 的硬件卡顿！

完整毫秒级抓包复盘见：[docs/CASE_STUDY.zh-CN.md](docs/CASE_STUDY.zh-CN.md)。

---

## 独家实测大坑：WebView2 策略 ~255 字符静默失效限制

在实测验证中我们踩出一个**官方文档未写明的关键坑**：
- 如果注册表 `HKLM\...\WebView2\AdditionalBrowserArguments` 下的 `*` 值长度超过 **~255/260 字符（`MAX_PATH`）**，WebView2 加载器会**静默丢弃整条策略**，不会报错，但进程会退回默认参数并继续加载 `oneauth.dll`！
- 本仓库脚本采用经过实测打磨的 **235 字符 / 9 个精准特性开关**（包含 `msPinWAMDLLsOnWin10`、`msEnableAADWebToBrowserSignIn` 与 `msAllowMSAPrtSSOForNonMSAProfile`），既稳稳低于长度限制，又能同时将本地页面与加载外网页面的 Win32 WebView2 进程里的 **`oneauth.dll` 与 `aadWamExtension.dll` 彻底清零**。

---

## 快速开始（100% 可逆）

### 方式一：直接下载开箱即用（推荐，双击即可）

1. 前往 [**Releases 页面**](https://github.com/ATP-01/ryzen-ftpm-stutter-mitigation/releases/latest) 下载最新版 **`ryzen-ftpm-stutter-mitigation-v1.0.1.zip`** 并解压到任意目录。
2. 双击 **`1-Apply-Mitigation.cmd`**（按提示选 `[1] Standard` 仅 WebView2/Edge 策略 或 `[2] Full` 含系统云搜索/后台清理，点“是”授予管理员权限）。
3. 重启运行中的 WebView2 应用（或重启电脑），双击 **`2-Verify-Mitigation.cmd`** 实时验证 `oneauth.dll` 与 `aadWamExtension.dll` 是否已彻底清零。
4. 随时想一键恢复默认？双击 **`3-Revert-Mitigation.cmd`** 即可。

### 方式二：PowerShell 命令行用法

#### 1. 应用双层全局策略（需管理员 PowerShell）

```powershell
# 第一层（Edge OS 单点登录策略）+ 第二层（WebView2 全局 235 字符 9 参数加载器策略）
# 保留你的 Windows 微软账户，且不影响 Edge 自身的书签/密码同步！
.\scripts\Apply-WebView2Mitigation.ps1

# 可选：同时关闭 Windows CloudContent、微软商店后台自动下载、Windows 搜索云账户推荐
.\scripts\Apply-WebView2Mitigation.ps1 -IncludeSystemPolicies
```

> 支持加上 `-WhatIf` 参数，先预览将写入的注册表项再执行。

### 2. 重启运行中的 WebView2 应用并实时验证

退出重开你的 WebView2 应用（或重启一次电脑），然后运行验证脚本（无需管理员权限）：

```powershell
.\scripts\Verify-Mitigation.ps1
```

正常生效后，你会看到类似输出：
```text
Length : 235 chars (MUST be < 255 to avoid silent WebView2 drop)
PID=... Host=YourWebView2App.exe  FlagsApplied=True  | CLEAN (0 oneauth/aadWamExtension DLLs)
```

> **关于 `SearchHost.exe` 的说明**：Windows 搜索运行在 AppContainer 沙箱内，不会读取 Win32 的 `AdditionalBrowserArguments`。加上 `-IncludeSystemPolicies`（或在「设置 → 隐私和安全性 → 搜索」里关闭“Microsoft 账户 / 工作或学校账户”云搜索）即可堵住它的后台探测。

### 3. 一键回滚恢复默认

```powershell
.\scripts\Revert-WebView2Mitigation.ps1 -IncludeSystemPolicies
```

---

## 进阶补充建议

1. **精简不需要的 UWP 后台**：关闭或卸载不用的小组件（`MicrosoftWindows.Client.WebExperience`）、跨设备体验（`MicrosoftWindows.CrossDevice`）以及微软商店后台运行权限。
2. **先抓包再对症下药**：同样表现为“1–2 秒卡顿”，也可能是网卡/显卡 DPC 飙升或固态硬盘缓存刷写导致。强烈建议先用 [**win-flight-recorder**](https://github.com/ATP-01/win-flight-recorder) 抓一次 ETW 确认是不是 fTPM。

## 开源协议

[MIT](LICENSE)
