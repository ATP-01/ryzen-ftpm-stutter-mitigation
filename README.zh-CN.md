# Ryzen fTPM 卡顿缓解方案（Windows）

[English](./README.md) | 简体中文

[![最新版本](https://img.shields.io/github/v/release/ATP-01/ryzen-ftpm-stutter-mitigation?color=475569)](https://github.com/ATP-01/ryzen-ftpm-stutter-mitigation/releases/latest)
[![MIT 许可证](https://img.shields.io/badge/license-MIT-475569)](LICENSE)

本项目提供 PowerShell 脚本，用于缓解部分 Ryzen 5000 笔记本因 AMD fTPM 引发的约 1 至 2 秒输入卡顿和音频中断。适用范围是 BIOS 仍使用低于 AGESA 1.2.0.7 版本的设备，相关问题见 AMD 公告 PA-410。脚本在 Windows 侧实施缓解措施。[案例分析](docs/CASE_STUDY.zh-CN.md)记录了 Windows 11 上的实测情况。

## 方案选择

```mermaid
flowchart LR
    A["录制卡顿时的 ETW 事件"] --> B["排查是否涉及 fTPM"]
    B -->|跟踪提示涉及 fTPM| C["应用并验证 WebView2 策略"]
    B -->|原因未明| G["继续排查其他原因"]
    C --> D{"是否仍有内核触发的卡顿？"}
    D -->|是| E["评估禁用 TPM 驱动的条件"]
    D -->|否| F["继续观察"]
```

| 方案 | 作用 | 影响 |
| --- | --- | --- |
| **1. 应用 Edge 和 WebView2 策略** | 减少应用层对 fTPM 的调用。Windows 内核的周期性 TPM 调用仍可能引发卡顿。 | TPM 保持启用，依赖 TPM 的功能可继续使用。建议优先采用。 |
| **2. 禁用 Windows TPM 驱动** | 禁用期间阻止 Windows 访问 TPM，包括案例中观察到的内核周期性调用。 | 要求关闭 BitLocker 和设备加密。禁用期间，TPM 通行密钥和要求 TPM 2.0 的软件无法使用。 |

如果尚未确定卡顿原因，可以先用 [Windows ETW 飞行记录器](https://github.com/ATP-01/win-flight-recorder)采集一次跟踪记录。

## 快速开始

在[最新发行版](https://github.com/ATP-01/ryzen-ftpm-stutter-mitigation/releases/latest)下载 ZIP 并解压。应用和撤销修改需要管理员权限。

### 应用 Edge 和 WebView2 策略（方案 1）

1. 运行 `1-Apply-Mitigation.cmd` 并选择 **Standard**，应用 Edge 和 WebView2 策略。**Full** 还会修改 Windows 云搜索、云内容和 Microsoft Store 策略。
2. 重启受影响的应用或重启 Windows。运行 `2-Verify-Mitigation.cmd`，检查运行中的 WebView2 进程是否加载了 `oneauth.dll` 和 `aadWamExtension.dll`。
3. 如需撤销，运行 `3-Revert-Mitigation.cmd` 移除脚本应用的策略。

### 禁用 Windows TPM 驱动（方案 2）

> [!WARNING]
> 执行前，请确认所有磁盘均已完成解密，并验证能够使用账户密码解锁 Windows。禁用期间，TPM 通行密钥和要求 TPM 2.0 的软件（包括部分游戏反作弊系统）无法使用。

1. 在 **设置 → 账户 → 登录选项 → 其他设置** 中关闭 **为了提高安全性，仅允许此设备上的 Microsoft 账户使用 Windows Hello 登录**。按 `Win + L`，验证账户密码可以解锁。
2. 运行 `4-Toggle-TPM-Driver-Advanced.cmd`。先选 `[1]` 检查系统，再选 `[2]` 禁用驱动。检测到 BitLocker 或设备加密时，脚本会中止操作。
3. 重启 Windows。若 Windows Hello 不可用，请用账户密码登录。测试设备可以在软件保护模式下重新设置 PIN 和指纹。
4. 如需恢复驱动，选择 `[3]` 并重启 Windows。

## 案例分析

Windows 11 的跟踪记录显示，测试设备上的卡顿与两条路径有关。一条是 Edge 或 WebView2 的身份验证组件调用 `tbs.dll`，另一条是 Windows 内核从 `cng.sys` 到 `tpm.sys` 的周期性调用，实测间隔约 8 至 9 分钟。跟踪时间线、WebView2 策略参数和实测结果见[案例分析](docs/CASE_STUDY.zh-CN.md)。

## PowerShell 命令

```powershell
# 应用、验证和撤销策略
# Full 模式需向 Apply-WebView2Mitigation.ps1 传入 -IncludeSystemPolicies。
.\scripts\Apply-WebView2Mitigation.ps1
.\scripts\Verify-Mitigation.ps1
.\scripts\Revert-WebView2Mitigation.ps1 -IncludeSystemPolicies

# 检查、禁用和恢复 Windows TPM 驱动
.\scripts\Set-TpmDriverState.ps1 -Action Status
.\scripts\Set-TpmDriverState.ps1 -Action Disable
.\scripts\Set-TpmDriverState.ps1 -Action Enable
```

## 许可证

[MIT](LICENSE)
