# AMD Ryzen 5000 笔记本 fTPM 卡顿分级缓解与彻底根治方案（免刷 BIOS / 保留微软账户与指纹）

[English](./README.md) | 简体中文

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![OS: Windows 10/11](https://img.shields.io/badge/OS-Windows%2010%2F11-0078D6.svg)](#)

**专为停更在 AGESA 1.2.0.7 之前的老款 AMD Ryzen 5000 笔记本（AMD 公告 `PA-410`）打造的实测有效、100% 可逆的“两级方案”——不刷高危魔改 BIOS、不退出微软账户，哪怕走第二级根治也能在 Win11 个人版下保留指纹与 PIN 解锁！**

> **还不确定你的卡顿到底是不是 AMD fTPM 引起的？**
> 推荐先用配套通用抓包工具 [**win-flight-recorder**](https://github.com/ATP-01/win-flight-recorder)（零 ADK 纯 Python ETW 鉴证器）抓一次现场，它能直接抓出 LatencyMon 根本看不到的全核硬件冻屏空洞。

---

## 两级方案怎么选？（均 100% 可逆，且均保留微软账户）

通过多轮毫秒级 ETW 内核抓包，我们完整证实了 Windows 11 下触发老款 AMD fTPM 固件（`3.57.x`）卡死的**两条独立暗线**：

1. **应用层触发线**：第三方 **WebView2** 桌面应用静默加载 `oneauth.dll` + `aadWamExtension.dll` → `TokenBroker` → `wlidsvc` → `tbs.dll` → 触发 1.2 秒冻屏。
2. **内核层定时触发线**：哪怕应用层彻底清零，Windows 内核自身 **`cng.sys`（`PID=4 System`）** 也会每 **~8~9 分钟** 定时调一次 `tpm.sys`（`TPM2_GetRandom`）采熵播种——这正是 Linux 内核 `6.4+` 专门针对老 AMD fTPM 屏蔽 `hwrng` 的同一个底层 Bug！

| 方案级别 | 原理 | 防卡顿效果 | 保留 TPM 2.0 / BitLocker / 无畏契约 / 本机硬件通行密钥？ | 保留微软账户与指纹？ |
|---|---|---|---|---|
| **第一级：无副作用缓解**（`1-Apply-Mitigation.cmd`） | 写入全局 `HKLM` Edge + WebView2 9 参数（`235` 字符，`< 255` 上限） | 彻底消灭**所有应用层 / WebView2** 高频触发（51 分钟实测 `oneauth.dll` 0 加载、`wlidsvc` 0 启动），仅剩内核每 9 分钟采熵偶发撞上的极低频抖动 | **完全保留（0 副作用）** | **完全保留** |
| **第二级：100% 彻底根治**（`4-Toggle-TPM-Driver-Advanced.cmd`） | 干净禁用 `Services\TPM`（`Start=4`，不刷 BIOS、不改名系统文件），内置 BitLocker 硬保护检查 | **100% 彻底 0 卡顿**（连内核 `cng.sys → tpm.sys` 9 分钟周期采熵一起切断！） | 禁用期间 **不可用**（必须关闭 BitLocker；强 TPM 反作弊如无畏契约与旧硬件通行密钥暂不可用，恢复后即回来） | **可以保留！** Win11 个人版用密码进一次桌面后，可顺利重录 **软件保护模式 PIN + 指纹**！ |

---

## 快速开始（直接下载解压，双击即可）

前往 [**Releases 页面**](https://github.com/ATP-01/ryzen-ftpm-stutter-mitigation/releases/latest) 下载最新版 **`ryzen-ftpm-stutter-mitigation-v1.1.0.zip`** 并解压到任意目录。

### 第一级：零副作用应用层缓解（建议所有人先做这步）
1. 双击 **`1-Apply-Mitigation.cmd`**（按提示选 `[1] Standard` 仅 WebView2/Edge 策略 或 `[2] Full` 含系统云搜索/商店清理，点“是”授予管理员权限）。
2. 重启运行中的 WebView2 应用（或重启电脑），双击 **`2-Verify-Mitigation.cmd`** 验证 `oneauth.dll` 与 `aadWamExtension.dll` 已清零（`CLEAN`）。
3. 随时想一键恢复默认？双击 **`3-Revert-Mitigation.cmd`** 即可。

### 第二级（进阶）：100% 彻底根治（禁用 `tpm.sys` 驱动挂载）
如果你的电脑 **没开 BitLocker**、不玩《无畏契约》这类强校验 TPM 2.0 的反作弊游戏，且希望把最后那点内核每 9 分钟采熵导致的偶发冻屏也彻底清零：

> **执行第二级前必做的 30 秒“防锁门检查清单”：**
> 1. **确认所有盘未开启 BitLocker 加密**（`4-Toggle-TPM-Driver-Advanced.cmd` 选 `[1]` 会自动检查，且 `[2]` 发现任一盘开启 BitLocker 会**直接拒绝执行**以防触发恢复密钥蓝屏）。
> 2. 在 **设置 → 账户 → 登录选项 → 其他设置** 中，关闭 **「为了提高安全性，仅允许此设备上的 Microsoft 账户使用 Windows Hello 登录」**。
> 3. 按 **`Win + L`** 锁屏，亲手点 **登录选项 → 密码** 用你的微软账户密码成功解锁一次！
> 4. 提前知晓：原先绑定在本机 Windows Hello 硬件 TPM 里的旧通行密钥在禁用期间无法解锁（存在 Bitwarden / 1Password / 手机扫码的通行密钥不受影响）。

操作步骤：
1. 双击 **`4-Toggle-TPM-Driver-Advanced.cmd`** → 先选 `[1]` 做只读体检，确认 BitLocker 为 `Safe` 后，选 `[2]` 将 `HKLM:\SYSTEM\CurrentControlSet\Services\TPM\Start` 设为 `4`（不动 `AMD PSP 10.0 Device`，不改系统文件）。
2. 重启电脑。若锁屏提示 PIN 不可用，点 **登录选项 → 密码** 进桌面。
3. 打开 **设置 → 账户 → 登录选项**，重设 PIN 并重新录入 **指纹**（已在本机 Windows 11 个人版实测完美重录并使用！）。
4. 随时想无损复原？双击 **`4-Toggle-TPM-Driver-Advanced.cmd`** → 选 `[3]` 恢复 `Start = 3` 重启，原有 TPM 与旧通行密钥立刻原样回来。

---

## 本仓库的 4 项独家实战发现

完整毫秒级抓包证据见 [docs/CASE_STUDY.zh-CN.md](docs/CASE_STUDY.zh-CN.md)：

1. **应用层隐蔽诱因**：哪怕你根本没开微软软件，普通第三方 WebView2 应用也会悄悄拉起 `oneauth.dll` + `aadWamExtension.dll` → `TokenBroker` → `wlidsvc` → `tbs.dll` → 爆发 **18 × 66 ms = `1,146 ms` 全核冻屏** + `21 次 Audio Event 118`，而 LatencyMon 测出的 DPC 只有 `0.44 ms`。
2. **WebView2 未公开的 ~255 字符截断大坑**：`AdditionalBrowserArguments` 超过 ~255 字符会被 WebView2 **静默丢弃**；且加载外网的 WebView2 应用仅禁 6 参数仍会漏加载 `aadWamExtension.dll`。本仓库采用的 **235 字符 / 9 参数**（含 `msPinWAMDLLsOnWin10`、`msEnableAADWebToBrowserSignIn`、`msAllowMSAPrtSSOForNonMSAProfile`）已实测将本地与外网型 WebView2 应用双双清零。
3. **内核层 `cng.sys → tpm.sys` 9 分钟周期采熵实锤**：在清零 `oneauth.dll` 后的 51 分钟满格抓包（`728 万` 事件、0 丢事件）中，我们直接从 `SampledProfile` 抓到 `PID=4 (System) TID=488` 每隔 **~8~9 分钟** 准时调用 `tpm.sys`（`11:03:12`、`11:12:11`、`11:21:10`、`11:29:11`、`11:37:59.554` —— 仅 **1.2 ms 后** 爆发 **18 × 66 ms = `1,156 ms` 冻屏**！），彻底解释了为什么只清应用层无法 100% 归零。
4. **为什么不建议找“魔改 BIOS”**：AMD fTPM 固件运行在带硬件签名校验的 AMD PSP 中，社区免刷机工具 `Smokeless_UMAF` 也只能关掉 fTPM 而无法把旧固件升级到修复版，强刷第三方魔改 BIOS 更是极易变砖。直接设置 `Services\TPM Start=4` 即可零变砖风险实现同等的 100% 根治，且一键可逆。

---

## PowerShell 命令行用法

```powershell
# 第一级：应用 / 验证 / 回滚
.\scripts\Apply-WebView2Mitigation.ps1                  # 加 -IncludeSystemPolicies 同步清理云搜索/商店
.\scripts\Verify-Mitigation.ps1                         # 无需管理员实时检查
.\scripts\Revert-WebView2Mitigation.ps1 -IncludeSystemPolicies

# 第二级：体检 / 禁用 / 恢复 TPM 驱动
.\scripts\Set-TpmDriverState.ps1 -Action Status         # 只读检查 BitLocker 与 TPM 状态
.\scripts\Set-TpmDriverState.ps1 -Action Disable        # 需管理员；检测到 BitLocker 会自动中止
.\scripts\Set-TpmDriverState.ps1 -Action Enable         # 需管理员；恢复默认 Start=3
```

## 开源协议

[MIT](LICENSE)
