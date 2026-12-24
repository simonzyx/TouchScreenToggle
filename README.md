# TouchScreenToggle

一键禁用 / 恢复 Windows 笔电触摸屏，专治手掌压屏开合盖子或清洁屏幕等行为被当成点击导致的误选、光标乱跳。
One-click disable / restore of your Windows laptop touchscreen, for people whose palms land on the panel as a click while closing the lid or cleaning the screen.

[中文](#中文) · [English](#english)

---

## 中文

### 这个工具解决什么

带触摸屏的笔电，开合盖子、清洁屏幕时手掌压到面板，都会被当成一次点击：光标跳到掌心落点、文字被误选、页面跟着乱滚或缩放。Windows 11 的触摸设置里**没有**「使用鼠标时忽略触摸输入」这个开关（部分机型/版本确实缺失），所以只能从设备层面关掉。

手动关要天天进设备管理器点三下，还不能忘。本项目把它变成一次双击。

### 关键发现：只禁用「一条」没用

设备管理器里通常能看到 **3 条同名**的「符合 HID 标准的触摸屏」。它们**不是重复项、不是驱动装坏了**，而是同一块物理屏被拆出来的多个 HID 集合：

| # | InstanceId（示例，每台机器不同） | 性质 |
|---|---|---|
| 1 | `HID\HID_DEVICE_SYSTEM_VHF&COL04\2&...&0003` | VHF 虚拟设备（Windows 虚拟 HID 框架） |
| 2 | `HID\HID_DEVICE_SYSTEM_VHF&COL04\3&...&0003` | VHF 虚拟设备 |
| 3 | `HID\VEN_8086&DEV_E448&SUBSYS_...&COL01\4&...&0000` | **真正的物理触摸屏**（Intel 控制器） |

- 只禁第 1 条，触摸照旧有效。
- 必须**全部禁掉**，触摸才真正失效 —— 本脚本就是一次性处理全部匹配节点。
- 旁边的 `I2C HID 设备`（传输层父设备）保持 `OK` 属**正常**，不影响触摸已被禁用，不要去禁它。

### 状态怎么判断（给排查的人）

禁用后 Windows 报的不是 `Disabled`，而是：

- `Status = Error`
- `Problem = 22`（`CM_PROB_DISABLED`）
- `DEVPKEY_Device_ConfigFlags` 的 bit0 = 1（`CONFIGFLAG_DISABLED`）

所以脚本内部读 `ConfigFlags`，而不是拿 `Status -eq 'Disabled'` 去比 —— 那个条件永远不成立。

### 快速开始

1. 下载仓库，解压到一个固定位置（路径里带空格也没关系）。
2. 双击 `TouchScreenToggle.bat`：开着就关，关着就开，UAC 弹窗点「是」。
3. 想放桌面：右键 `TouchScreenToggle.bat` → 发送到 → 桌面快捷方式；
   或者跑一次 `powershell -ExecutionPolicy Bypass -File .\TouchScreenToggle.ps1 -InstallShortcut` 自动生成（带图标）。

> 脚本内部用 `Start-Process -Verb RunAs` 自己提权，所以快捷方式**不需要**勾「以管理员身份运行」，否则会连弹两次 UAC。

### 命令行用法

```powershell
.\TouchScreenToggle.ps1                    # Toggle，默认
.\TouchScreenToggle.ps1 -Action Off        # 只禁
.\TouchScreenToggle.ps1 -Action On         # 只开
.\TouchScreenToggle.ps1 -Action Status     # 只看状态，不做修改
.\TouchScreenToggle.ps1 -Action Off -DryRun   # 只列出将操作的设备（同 -WhatIf）
.\TouchScreenToggle.ps1 -Action Off -NoPause  # 不等待按键，适合计划任务
.\TouchScreenToggle.ps1 -InstallShortcut      # 生成桌面快捷方式
.\TouchScreenToggle.bat -Version              # 只打印版本号，不提权、不改任何东西
```

| 参数 | 说明 |
|---|---|
| `-Action` | `Toggle`（默认）/ `Off` / `On` / `Status` |
| `-DryRun` | 只打印计划，不做修改；等价于 `-WhatIf` |
| `-NoPause` | 结束后不等待回车 |
| `-InstallShortcut` | 在当前用户桌面创建快捷方式后退出 |
| `-Match` | 追加自定义设备名通配符（非中英文系统用），可多次传 |
| `-LogPath` | 自定义日志路径，默认 `%LOCALAPPDATA%\TouchScreenToggle\toggle.log` |

### 匹配规则

默认匹配 `*触摸屏*`、`*Touch Screen*`、`*touchscreen*`、`*TouchScreen*`，并显式排除带 `笔 / Pen / Stylus / 触摸板 / TouchPad / Trackpad / Precision / 精密 / 鼠标` 的节点 —— 以免把笔输入和精密触摸板一起关掉。

系统语言不是中文/英文时，先 `-Action Status -Match "<你的设备名通配符>"` 确认抓到的节点对了，再实际执行。

### 日志

每次操作追加一行到 `%LOCALAPPDATA%\TouchScreenToggle\toggle.log`，含时间戳、动作、结果、以及出错时的设备 ID。提 Issue 时把这个文件（去掉用户名）贴上来最快。

### 兼容性

- Windows 10 / 11（需要 `Get-PnpDevice`，即 Windows 8 及以上）
- Windows PowerShell 5.1 与 PowerShell 7.x 均可
- 脚本存为 **UTF-8 with BOM**，否则 PowerShell 5.1 会按 ANSI 解析导致中文乱码

### 什么情况会「治回来」

禁用是注册表持久化的，**重启后仍然有效**。以下操作会把触摸屏重新打开，重新跑一次脚本即可：

- 卸载设备 / 重装 Intel 触摸驱动
- 厂商管家类软件自动修驱动
- Windows 大版本升级
- 系统还原点回滚

### 图标

`assets/touchscreen-off.ico` 含 256 / 128 / 64 / 48 / 32 / 16 六个尺寸，全部 32bpp 未压缩 DIB（BITMAPINFOHEADER + 底行优先 BGRA + 全零 AND 掩码）。

16 和 32 两档是**单独重画**的，不是 256 直接缩下来的：256 版的红斜杠缩到 32 只剩约 1.5px、涟漪变成两团灰雾，缩到 16 几乎只剩一个灰团。所以小尺寸做了三件事——整数倍盒式平均降采样（32 取 8×8、16 取 16×16，避免插值糊边）、涟漪在 32 减淡到 55% / 在 16 直接删除、按 256 版实测几何（端点 60,62 → 194,190，色 #D63536）重描红斜杠并加粗到 2.4px(32) / 2.0px(16)。

改了母版想重新生成：`tools/build-icon.ps1` 会从 `assets/icon-master-256.png` 重算 32 和 16 两个条目，其余尺寸原样保留。

```powershell
.\tools\build-icon.ps1 -MasterPng .\assets\icon-master-256.png -IcoPath .\assets\touchscreen-off.ico -Backup
```

### 隐私

脚本不含任何用户名、本机路径、设备 ID 硬编码，设备 ID 全部运行时读取，可以直接公开分发。
（本仓库也**不包含** `.lnk` 快捷方式，因为它会把绝对路径写死在里面。）

### 许可与作者

MIT License © 2026 simonzyx · <https://github.com/simonzyx>

协议覆盖仓库里的代码与脚本；`assets/` 下的图标随本项目一起分发时可直接使用，但请不要把它当作你自有产品或品牌的 logo。

---

## English

### What it solves

On a touchscreen laptop, a palm landing on the panel is registered as a click while closing the lid or wiping the screen: the caret jumps to where the palm landed, text gets selected, and the page scrolls or zooms. Windows 11 on many machines has no "ignore touch input when I'm using a mouse" option, so the only reliable route is disabling the device itself.

Doing that by hand means three clicks in Device Manager, every single time. This script makes it one double-click.

### The non-obvious part: disabling one node does nothing

Device Manager usually lists **three identically named** "HID-compliant touch screen" nodes. They are not duplicates and your driver is not broken — one physical panel exposes several HID collections:

| # | InstanceId (example) | Role |
|---|---|---|
| 1 | `HID\HID_DEVICE_SYSTEM_VHF&COL04\2&...&0003` | VHF virtual device (Windows virtual HID framework) |
| 2 | `HID\HID_DEVICE_SYSTEM_VHF&COL04\3&...&0003` | VHF virtual device |
| 3 | `HID\VEN_8086&DEV_E448&SUBSYS_...&COL01\4&...&0000` | **the real panel** (Intel controller) |

- Disabling node 1 alone leaves touch fully working.
- All matching nodes must be disabled — that is exactly what this script does.
- The sibling `I2C HID Device` (transport parent) staying `OK` is **normal** and does not mean touch is still on. Do not disable it.

### How the disabled state looks

After disabling, Windows reports `Status = Error`, `Problem = 22` (`CM_PROB_DISABLED`) and `DEVPKEY_Device_ConfigFlags` bit0 = 1 (`CONFIGFLAG_DISABLED`). It never reports `Status = Disabled`, so the script checks `ConfigFlags`.

### Quick start

1. Download and unzip the repo anywhere.
2. Double-click `TouchScreenToggle.bat` — it flips the current state. Accept the UAC prompt.
3. Want it on the desktop? Right-click the `.bat` → Send to → Desktop (create shortcut), or run `.\TouchScreenToggle.ps1 -InstallShortcut`.

The script elevates itself with `Start-Process -Verb RunAs`, so do **not** tick "Run as administrator" on the shortcut — that causes a double UAC prompt.

### Usage

```powershell
.\TouchScreenToggle.ps1                      # toggle (default)
.\TouchScreenToggle.ps1 -Action Off          # disable only
.\TouchScreenToggle.ps1 -Action On           # enable only
.\TouchScreenToggle.ps1 -Action Status       # report only
.\TouchScreenToggle.ps1 -Action Off -DryRun  # list targets, change nothing (same as -WhatIf)
.\TouchScreenToggle.ps1 -Action Off -NoPause # no key press wait (scheduled tasks)
.\TouchScreenToggle.ps1 -InstallShortcut     # create a desktop shortcut
.\TouchScreenToggle.bat -Version             # print the version only; no elevation, no changes
```

| Parameter | Meaning |
|---|---|
| `-Action` | `Toggle` (default) / `Off` / `On` / `Status` |
| `-DryRun` | Print the plan only; equivalent to `-WhatIf` |
| `-NoPause` | Do not wait for Enter at the end |
| `-InstallShortcut` | Create a desktop shortcut and exit |
| `-Match` | Extra friendly-name wildcards (non-English/Chinese systems), repeatable |
| `-LogPath` | Custom log path, default `%LOCALAPPDATA%\TouchScreenToggle\toggle.log` |

### Matching rules

Includes `*触摸屏*`, `*Touch Screen*`, `*touchscreen*`, `*TouchScreen*`, and explicitly excludes names containing pen / stylus / touchpad / trackpad / precision / mouse, so pen input and precision touchpads are never touched.

On other system languages, verify first with `-Action Status -Match "<your wildcard>"`, then run for real.

### Logging

Every run appends one line (timestamp, action, result, device IDs on error) to `%LOCALAPPDATA%\TouchScreenToggle\toggle.log`. Attach it to bug reports.

### Compatibility

- Windows 10 / 11 (needs `Get-PnpDevice`, i.e. Windows 8+)
- Windows PowerShell 5.1 and PowerShell 7.x
- The `.ps1` is stored as UTF-8 **with BOM**; without it, PowerShell 5.1 mis-decodes the Chinese strings

### What re-enables touch

The disabled flag is persisted in the registry and **survives reboots**. These will turn touch back on — just run the script again: uninstalling the device, reinstalling the OEM touch driver, vendor "driver repair" utilities, feature upgrades, system restore.

### Icons

`assets/touchscreen-off.ico` carries six sizes (256/128/64/48/32/16), all 32bpp uncompressed DIB (BITMAPINFOHEADER + bottom-up BGRA + all-zero AND mask).

The 32px and 16px entries are **redrawn by hand**, not downscaled from 256: the red slash would be ~1.5px at 32 and the ripples turn into grey smudges; at 16 the artwork collapses into a single blob. So for small sizes the build does three things — integer box-average downsampling (8×8 for 32, 16×16 for 16) instead of interpolation, ripples dimmed to 55% at 32 and dropped at 16, and the slash re-stroked from the measured 256 geometry (60,62 → 194,190, `#D63536`) at 2.4px / 2.0px with round caps.

Regenerate after editing the master: `tools/build-icon.ps1` recomputes only the 32 and 16 entries from `assets/icon-master-256.png` and leaves the rest untouched.

```powershell
.\tools\build-icon.ps1 -MasterPng .\assets\icon-master-256.png -IcoPath .\assets\touchscreen-off.ico -Backup
```

### Privacy

No usernames, local paths or device IDs are hard-coded; IDs are read at runtime, so the script is safe to redistribute. This repo intentionally does **not** ship a `.lnk`, because shortcuts embed absolute paths.

### License & author

MIT License © 2026 simonzyx · <https://github.com/simonzyx>

The license covers the code and scripts. The artwork under `assets/` may be redistributed along with this project, but please don't use it as the logo of your own product or brand.
