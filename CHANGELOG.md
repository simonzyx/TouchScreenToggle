# Changelog

版本号遵循 [SemVer](https://semver.org/lang/zh-CN/)。

## 1.0.0 — 2026-12-22

首个公开发布版本。

### 功能

- `-Action Toggle / Off / On / Status`：切换、强制禁用、强制启用、只读查看。
- 一次性处理全部同名 HID 触摸屏节点。Windows 会把一块物理屏拆成多个 HID 集合（含 VHF 虚拟设备），只禁其中一个触摸仍然有效，这是本工具存在的理由。
- 自动 UAC 提权（`Start-Process -Verb RunAs`），因此快捷方式不必勾「以管理员身份运行」，避免双重 UAC。
- `-DryRun`：只列出将被操作的设备，不做任何修改；与 `-WhatIf` 等价。
- 操作日志：每次运行追加一行到 `%LOCALAPPDATA%\TouchScreenToggle\toggle.log`（时间戳、动作、结果、出错设备 ID），可用 `-LogPath` 覆盖。
- `-InstallShortcut`：在当前用户桌面创建带图标的快捷方式，目标指向同目录的 `TouchScreenToggle.bat`（仓库本身不放 `.lnk`，避免把绝对路径写死进去）。
- `-Match`：追加自定义设备名通配符，适配非中文/英文系统（如日文 `*タッチスクリーン*`）。
- `-NoPause`：结束后不等待回车，便于计划任务。

### 说明

- 设备匹配：包含 `触摸屏 / Touch Screen / touchscreen`，显式排除 `笔 / Pen / Stylus / 触摸板 / TouchPad / Trackpad / Precision / 精密 / 鼠标`，不会误伤笔输入与精密触摸板。
- 状态判定读 `DEVPKEY_Device_ConfigFlags` 的 bit0（`CONFIGFLAG_DISABLED`）。禁用后 Windows 报的是 `Status = Error / Problem = 22`，不是 `Disabled`。
- 逐设备处理并 try/catch 包裹，单个节点失败不中断整轮；复核失败会列出仍启用的具体设备 ID。
- 禁用状态由注册表持久化，重启后仍有效；重装触摸驱动、厂商管家修驱动、系统大版本升级、系统还原会使其失效，重跑一次即可。
- 图标：六尺寸 ico（256/128/64/48/32/16，32bpp DIB）。其中 32 与 16 两档单独重绘——盒式平均降采样、涟漪在 32 减淡 / 16 删除、红斜杠按 256 版实测几何重描到 2.4px / 2.0px，其余尺寸不做改动。
- `tools/build-icon.ps1`：由 `assets/icon-master-256.png` 重新生成 32/16 两个条目，附 `-Backup`，便于后续改图。
- 快捷方式不指向 `.ps1`：多数 Windows 没有 `.ps1` 文件关联，双击只会弹出「选择打开方式」。因此 `-InstallShortcut` 指向 `.bat`，图标优先取 `assets\touchscreen-off.ico`，没有则取脚本同目录的 `touchscreen-off.ico`。
- 输出中英双语；`.ps1` 存为 UTF-8 with BOM，否则 PowerShell 5.1 按 ANSI 解析会中文乱码。
