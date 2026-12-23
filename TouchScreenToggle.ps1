<#
.SYNOPSIS
    一键开关 Windows 笔电触摸屏（禁用 / 启用），避免手掌压屏被当成误点击。
    Toggle a Windows laptop touchscreen on/off to stop palms from registering as stray taps.

.DESCRIPTION
    设备管理器里，同一块触摸屏常常会显示成多个同名的「符合 HID 标准的触摸屏」
    （HID-compliant touch screen）。它们不是重复项，而是同一块屏被拆出的多个 HID 集合：
    其中可能有 Windows 的 VHF 虚拟设备，也有真正的物理控制器（如 Intel）。
    只禁用其中一个，触摸依然有效 —— 必须全部一起处理，本脚本就是这么做的。

    Windows shows several identically named "HID-compliant touch screen" nodes for
    one physical panel (multiple HID collections, some of them VHF virtual devices).
    Disabling only one of them does nothing. This script handles all of them.

.PARAMETER Action
    Toggle  默认。开着就关，关着就开。 / default: flip current state
    Off     强制禁用 / force disable
    On      强制启用 / force enable
    Status  只显示状态，不做修改 / report only

.PARAMETER DryRun
    只列出将要操作的设备，不做任何修改（等同 -WhatIf）。
    List what would be changed and exit without touching anything.

.PARAMETER NoPause
    结束后不等待按键，适合计划任务 / do not wait for a key press (for scheduled tasks)

.PARAMETER InstallShortcut
    在当前用户桌面创建一个双击即可开关触摸屏的快捷方式（带图标），然后退出。
    Create a desktop shortcut that toggles the touchscreen, then exit.

.PARAMETER Match
    追加自定义的设备名通配符（用于非中英文系统）。
    Extra friendly-name wildcards, for other system languages.

.PARAMETER LogPath
    自定义日志路径，默认 %LOCALAPPDATA%\TouchScreenToggle\toggle.log

.EXAMPLE
    .\TouchScreenToggle.ps1
    .\TouchScreenToggle.ps1 -Action Status
    .\TouchScreenToggle.ps1 -Action Off -DryRun
    .\TouchScreenToggle.ps1 -Action Off -NoPause
    .\TouchScreenToggle.ps1 -InstallShortcut

.NOTES
    Author : simonzyx
    Project: https://github.com/simonzyx/TouchScreenToggle
    License: MIT
    Version: 1.0.0
    需要 Windows 8 及以上 / Windows PowerShell 5.1+
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateSet('Toggle', 'Off', 'On', 'Status')]
    [string]$Action = 'Toggle',

    [switch]$DryRun,
    [switch]$NoPause,
    [switch]$InstallShortcut,

    [string[]]$Match = @(),
    [string]$LogPath
)

$ErrorActionPreference = 'Stop'
$script:Version = '1.0.0'

# 只匹配触摸屏，明确排除笔 / 触摸板 / 精密触摸板
$script:IncludePatterns = @('*触摸屏*', '*Touch Screen*', '*touchscreen*', '*TouchScreen*') + $Match
$script:ExcludePatterns = @('*笔*', '*Pen *', '*Stylus*', '*触摸板*', '*TouchPad*', '*Touch Pad*',
                            '*Trackpad*', '*Precision*', '*精密*', '*鼠标*', '*Mouse*')

# ---------------------------------------------------------------- 输出与日志
function Write-Log {
    param([string]$Message)

    $target = if ($LogPath) { $LogPath } else { Join-Path $env:LOCALAPPDATA 'TouchScreenToggle\toggle.log' }
    try {
        $dir = Split-Path -Parent $target
        if ($dir -and -not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force -WhatIf:$false | Out-Null
        }
        $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
        Add-Content -LiteralPath $target -Value $line -Encoding UTF8 -WhatIf:$false
    } catch {
        # 日志失败不影响主流程 / logging must never break the main flow
    }
}

function Pause-IfNeeded {
    if (-not $NoPause) { Read-Host '按回车退出 / Press Enter to exit' | Out-Null }
}

# ------------------------------------------------------------ 桌面快捷方式
if ($InstallShortcut) {
    $desktop = [Environment]::GetFolderPath('Desktop')
    $lnkPath = Join-Path $desktop '触摸屏开关.lnk'
    $shell = New-Object -ComObject WScript.Shell
    $lnk = $shell.CreateShortcut($lnkPath)
    $scriptDir = Split-Path -Parent $PSCommandPath
    # .ps1 在多数机器上没有文件关联，直接指向脚本会双击打不开；
    # 指向同目录的 .bat 最稳，没有 .bat 时才退回脚本本身。
    $batPath = Join-Path $scriptDir 'TouchScreenToggle.bat'
    if (Test-Path -LiteralPath $batPath) { $lnk.TargetPath = $batPath } else { $lnk.TargetPath = $PSCommandPath }
    $lnk.Arguments = ''
    $lnk.WorkingDirectory = $scriptDir
    # 图标可能位于 assets\（仓库/发布包）或与脚本同目录（就地使用的副本）
    $iconCandidates = @(
        (Join-Path $scriptDir 'assets\touchscreen-off.ico'),
        (Join-Path $scriptDir 'touchscreen-off.ico')
    )
    $icon = $iconCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $icon) { $icon = $iconCandidates[0] }
    $lnk.IconLocation = "$icon,0"
    $lnk.Description = '一键禁用/启用触摸屏'
    $lnk.Save()

    Write-Host ("已创建桌面快捷方式：{0}" -f $lnkPath) -ForegroundColor Green
    Write-Host '提示：右键快捷方式 -> 属性 -> 高级，可勾选「以管理员身份运行」（本脚本自身也会提权，非必须）。' -ForegroundColor DarkGray
    Write-Log "InstallShortcut -> $lnkPath"
    Pause-IfNeeded
    return
}

# ---------------------------------------------------------------- 只读模式
$reportOnly = $DryRun -or $WhatIfPreference -or $Action -eq 'Status'

# ---------------------------------------------------------------- 自动提权
if (-not $reportOnly) {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

    if (-not $isAdmin) {
        $psExe = (Get-Process -Id $PID).Path
        $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Action', $Action)
        if ($NoPause) { $argList += '-NoPause' }
        if ($LogPath) { $argList += @('-LogPath', "`"$LogPath`"") }
        foreach ($m in $Match) { $argList += @('-Match', "`"$m`"") }

        try {
            Start-Process -FilePath $psExe -ArgumentList $argList -Verb RunAs | Out-Null
        } catch {
            Write-Host '提权被取消，脚本没有做任何修改。' -ForegroundColor Yellow
            Write-Host 'Elevation was cancelled; nothing was changed.' -ForegroundColor Yellow
            Pause-IfNeeded
        }
        return
    }
}

# ------------------------------------------------------------ 查找触摸设备
function Test-IsTouchScreen {
    param($Device)

    $name = $Device.FriendlyName
    if (-not $name) { return $false }

    foreach ($p in $script:ExcludePatterns) {
        if ($name -like $p) { return $false }
    }
    foreach ($p in $script:IncludePatterns) {
        if ($name -like $p) { return $true }
    }
    return $false
}

function Get-TouchDevices {
    Get-PnpDevice -Class HIDClass -ErrorAction SilentlyContinue |
        Where-Object { Test-IsTouchScreen $_ }
}

function Test-IsDisabled {
    param($Device)

    # 禁用状态下 Windows 报告 Status = Error、Problem = 22，不能只靠 Status -eq 'Disabled' 判断。
    try {
        $cfg = Get-PnpDeviceProperty -InstanceId $Device.InstanceId -KeyName 'DEVPKEY_Device_ConfigFlags' -ErrorAction Stop
        if (($cfg.Data -band 1) -eq 1) { return $true }
    } catch { }

    return ($Device.Status -ne 'OK')
}

$devices = @(Get-TouchDevices)

if ($devices.Count -eq 0) {
    Write-Host '没找到触摸屏设备。 / No touch screen found.' -ForegroundColor Yellow
    Write-Host ''
    Write-Host '请确认这里有没有东西 / check this branch in Device Manager:'
    Write-Host '  设备管理器 -> 人体学输入设备 -> 符合 HID 标准的触摸屏'
    Write-Host '  Device Manager -> Human Interface Devices -> HID-compliant touch screen'
    Write-Host ''
    Write-Host '名字不一样时，用 -Match 指定，例如 / otherwise pass your own wildcard:'
    Write-Host '  .\TouchScreenToggle.ps1 -Action Status -Match "*タッチスクリーン*"'
    Write-Log "No device matched. Include=[$($script:IncludePatterns -join ', ')]"
    Pause-IfNeeded
    return
}

$enabled = @($devices | Where-Object { -not (Test-IsDisabled $_) })

Write-Host ("v{0}  找到 {1} 个触摸屏节点 / {1} touch node(s) found，" -f $script:Version, $devices.Count) -NoNewline
if ($enabled.Count -gt 0) {
    Write-Host '当前【已启用】/ ENABLED' -ForegroundColor Green
} else {
    Write-Host '当前【已禁用】/ DISABLED' -ForegroundColor DarkGray
}
Write-Host ''

foreach ($d in $devices) {
    $state = if (Test-IsDisabled $d) { 'off' } else { 'ON ' }
    Write-Host ("  [{0}] {1}" -f $state, $d.FriendlyName) -ForegroundColor DarkGray
    Write-Host ("         {0}" -f $d.InstanceId) -ForegroundColor DarkGray
}
Write-Host ''

# ------------------------------------------------------------ 只读模式收尾
if ($Action -eq 'Status') {
    if ($enabled.Count -gt 0) {
        Write-Host '结论：触摸屏是开着的。/ Touch is enabled.' -ForegroundColor Green
    } else {
        Write-Host '结论：触摸屏已关闭。/ Touch is disabled.' -ForegroundColor DarkGray
    }
    Write-Log "Status: $($enabled.Count)/$($devices.Count) enabled"
    Pause-IfNeeded
    return
}

# ------------------------------------------------------------ 决定做什么
$effective = $Action
if ($effective -eq 'Toggle') {
    $effective = if ($enabled.Count -gt 0) { 'Off' } else { 'On' }
}

$verbZh = if ($effective -eq 'Off') { '禁用' } else { '启用' }
$verbEn = if ($effective -eq 'Off') { 'DISABLE' } else { 'ENABLE' }

if ($reportOnly) {
    Write-Host ("-- DryRun / WhatIf：将{0} {1} 个设备，实际未做修改。" -f $verbZh, $devices.Count) -ForegroundColor Cyan
    Write-Host ("-- DryRun: would {0} {1} device(s); nothing changed." -f $verbEn, $devices.Count) -ForegroundColor Cyan
    foreach ($d in $devices) {
        Write-Host ("   {0} -> {1}" -f $verbEn, $d.InstanceId)
    }
    Write-Log "DryRun ${effective}: " + (($devices | ForEach-Object { $_.InstanceId }) -join '; ')
    Pause-IfNeeded
    return
}

if (-not $PSCmdlet.ShouldProcess("$($devices.Count) touch screen node(s)", $verbEn)) {
    return
}

Write-Host ("正在{0}触摸屏… / {1} in progress…" -f $verbZh, $verbEn) -ForegroundColor Cyan

foreach ($d in $devices) {
    try {
        if ($effective -eq 'Off') {
            Disable-PnpDevice -InstanceId $d.InstanceId -Confirm:$false -ErrorAction Stop
        } else {
            Enable-PnpDevice -InstanceId $d.InstanceId -Confirm:$false -ErrorAction Stop
        }
    } catch {
        Write-Host ("  跳过 / skipped {0}: {1}" -f $d.InstanceId, $_.Exception.Message) -ForegroundColor Yellow
        Write-Log "  error on $($d.InstanceId): $($_.Exception.Message)"
    }
}

Start-Sleep -Milliseconds 900

# ---------------------------------------------------------------- 复核结果
$after = @(Get-TouchDevices)
$afterEnabled = @($after | Where-Object { -not (Test-IsDisabled $_) })

Write-Host ''

if ($effective -eq 'Off') {
    if ($afterEnabled.Count -eq 0) {
        Write-Host 'OK 触摸屏已禁用，鼠标和键盘不受影响。/ Touch disabled; mouse and keyboard are unaffected.' -ForegroundColor Green
        Write-Host '再运行一次本脚本即可恢复。/ Run again to restore.'
    } else {
        Write-Host '警告：还有设备处于启用状态，触摸可能仍然有效。' -ForegroundColor Yellow
        Write-Host 'Warning: some nodes are still enabled; touch may still work.' -ForegroundColor Yellow
        foreach ($d in $afterEnabled) { Write-Host ("   仍启用 / still on: {0}" -f $d.InstanceId) -ForegroundColor Yellow }
        Write-Host '常见漏网 / usual culprits：符合 HID 标准的笔、I2C HID 设备、Intel(R) Precise Touch Device。'
        Write-Host '也可以进 BIOS 把 Touch Panel 设为 Disabled（最彻底 / the most thorough option）。'
    }
} else {
    if ($afterEnabled.Count -gt 0) {
        Write-Host 'OK 触摸屏已恢复。/ Touch restored.' -ForegroundColor Green
    } else {
        Write-Host '警告：没能启用。/ Warning: could not re-enable.' -ForegroundColor Yellow
        Write-Host '可以到设备管理器右键「扫描检测硬件改动」，或重装厂商触摸驱动。'
        Write-Host 'Try "Scan for hardware changes" in Device Manager, or reinstall the OEM touch driver.'
    }
}

Write-Log ("{0}: {1}/{2} still enabled" -f $effective, $afterEnabled.Count, $after.Count)
Pause-IfNeeded
