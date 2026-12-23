<#
.SYNOPSIS
    由 256x256 母版 PNG 重新生成 .ico 中的 32 和 16 两个小尺寸条目。
    Regenerate the 32px and 16px entries of an .ico from a 256px master PNG.

.DESCRIPTION
    为什么要单独重画小尺寸：
    256 版的手指 + 涟漪 + 12px 粗红斜杠，直接缩小到 32 时斜杠只剩 ~1.5px、涟漪变成两团灰雾；
    缩到 16 时几乎只剩一个深灰团。这里对小尺寸做三件事：

      1. 用整数倍盒式平均（32 取 8x8、16 取 16x16）代替双三次插值，避免糊边；
      2. 减淡（32）或删掉（16）涟漪弧线，16 再做一次 alpha 重映射把轮廓压脆；
      3. 按 256 版实测几何重新描一遍红斜杠，加粗到 2.4px(32) / 2.0px(16)、圆头端帽。

    其余尺寸条目（256/128/64/48）原样保留，不做任何改动。

.PARAMETER MasterPng
    256x256 母版 PNG 路径。

.PARAMETER IcoPath
    要就地更新的 .ico 路径。

.PARAMETER Backup
    更新前把原 ico 备份到同目录 *.bak。

.EXAMPLE
    .\build-icon.ps1 -MasterPng ..\assets\icon-master-256.png -IcoPath ..\assets\touchscreen-off.ico -Backup
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$MasterPng,
    [string]$IcoPath = (Join-Path $PSScriptRoot '..\assets\touchscreen-off.ico'),
    [switch]$Backup
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

# 256 版实测几何与配色 / measured from the 256px artwork
$script:SlashFrom = @(60.0, 62.0)
$script:SlashTo = @(194.0, 190.0)
$script:SlashColor = [System.Drawing.Color]::FromArgb(255, 214, 53, 54)
$script:SlashWidth32 = 2.4
$script:SlashWidth16 = 2.0

function Get-IcoEntries {
    param([byte[]]$Bytes)

    $count = [BitConverter]::ToUInt16($Bytes, 4)
    $entries = @()
    for ($i = 0; $i -lt $count; $i++) {
        $o = 6 + $i * 16
        $w = [int]$Bytes[$o]; if ($w -eq 0) { $w = 256 }
        $h = [int]$Bytes[$o + 1]; if ($h -eq 0) { $h = 256 }
        $entries += [pscustomobject]@{
            Width  = $w
            Height = $h
            Length = [BitConverter]::ToUInt32($Bytes, $o + 8)
            Offset = [BitConverter]::ToUInt32($Bytes, $o + 12)
        }
    }
    return $entries
}

function New-SmallBitmap {
    <#
        盒式平均降采样 + 涟漪处理 + 重描斜杠
    #>
    param(
        [System.Drawing.Bitmap]$Master,
        [int]$Target
    )

    $block = [int]($Master.Width / $Target)
    $bmp = New-Object System.Drawing.Bitmap -ArgumentList $Target, $Target, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)

    $area = $block * $block
    for ($ty = 0; $ty -lt $Target; $ty++) {
        for ($tx = 0; $tx -lt $Target; $tx++) {
            $sumA = 0.0; $sumR = 0.0; $sumG = 0.0; $sumB = 0.0
            for ($sy = 0; $sy -lt $block; $sy++) {
                for ($sx = 0; $sx -lt $block; $sx++) {
                    $p = $Master.GetPixel($tx * $block + $sx, $ty * $block + $sy)
                    $sumA += $p.A
                    # 预乘累加，避免透明边缘把颜色往黑里拉
                    $sumR += $p.R * $p.A
                    $sumG += $p.G * $p.A
                    $sumB += $p.B * $p.A
                }
            }

            $a = $sumA / $area
            if ($sumA -gt 0) {
                $r = $sumR / $sumA
                $g = $sumG / $sumA
                $b = $sumB / $sumA
            } else {
                $r = 0; $g = 0; $b = 0
            }

            $lum = ($r + $g + $b) / 3

            # 涟漪（浅灰 ~#CFCFD0）在 32 减淡到 55%，在 16 直接去掉
            if ($lum -gt 150 -and $a -gt 0) {
                if ($Target -le 16) { $a = 0 } else { $a = $a * 0.55 }
            }

            # 16 尺寸把 alpha 压脆，避免盒式平均留下的灰边
            if ($Target -le 16 -and $a -gt 0) {
                $t = (($a / 255.0) - 0.28) / 0.50
                if ($t -lt 0) { $t = 0 } elseif ($t -gt 1) { $t = 1 }
                $a = $t * 255
            }

            if ($a -le 0) {
                $bmp.SetPixel($tx, $ty, [System.Drawing.Color]::Transparent)
            } else {
                $bmp.SetPixel($tx, $ty, [System.Drawing.Color]::FromArgb([int][math]::Round($a), [int]$r, [int]$g, [int]$b))
            }
        }
    }

    # 重描红斜杠：几何按 256 版比例缩放，线宽单独给（不跟着缩）
    $scale = $Target / 256.0
    $width = if ($Target -le 16) { $script:SlashWidth16 } else { $script:SlashWidth32 }
    $pen = New-Object System.Drawing.Pen -ArgumentList $script:SlashColor, ([single]$width)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.DrawLine($pen, [single]($script:SlashFrom[0] * $scale), [single]($script:SlashFrom[1] * $scale),
                     [single]($script:SlashTo[0] * $scale), [single]($script:SlashTo[1] * $scale))
    $g.Dispose()
    $pen.Dispose()

    return $bmp
}

function ConvertTo-DibEntry {
    <#
        BITMAPINFOHEADER(40B) + 底行优先 BGRA + 全零 AND 掩码
    #>
    param([System.Drawing.Bitmap]$Bitmap)

    $w = $Bitmap.Width
    $h = $Bitmap.Height
    $maskStride = [int]([math]::Floor(($w + 31) / 32) * 4)
    $pxBytes = $w * $h * 4
    $maskBytes = $maskStride * $h
    $size = 40 + $pxBytes + $maskBytes
    $buf = New-Object byte[] $size

    # BITMAPINFOHEADER
    [BitConverter]::GetBytes([int]40).CopyTo($buf, 0)
    [BitConverter]::GetBytes([int]$w).CopyTo($buf, 4)
    [BitConverter]::GetBytes([int]($h * 2)).CopyTo($buf, 8)   # 高度是 XOR + AND 两段
    [BitConverter]::GetBytes([int16]1).CopyTo($buf, 12)
    [BitConverter]::GetBytes([int16]32).CopyTo($buf, 14)
    [BitConverter]::GetBytes([int]$pxBytes).CopyTo($buf, 20)

    for ($y = 0; $y -lt $h; $y++) {
        $srcY = $h - 1 - $y                      # 底行优先
        $dst = 40 + $y * $w * 4
        for ($x = 0; $x -lt $w; $x++) {
            $p = $Bitmap.GetPixel($x, $srcY)
            $buf[$dst + $x * 4 + 0] = $p.B
            $buf[$dst + $x * 4 + 1] = $p.G
            $buf[$dst + $x * 4 + 2] = $p.R
            $buf[$dst + $x * 4 + 3] = $p.A
        }
    }
    # AND 掩码保持全零，交给 alpha 通道
    return $buf
}

# ------------------------------------------------------------------ 主流程
$IcoPath = [IO.Path]::GetFullPath($IcoPath)
$MasterPng = [IO.Path]::GetFullPath($MasterPng)

if (-not (Test-Path -LiteralPath $MasterPng)) { throw "找不到母版 PNG: $MasterPng" }
if (-not (Test-Path -LiteralPath $IcoPath)) { throw "找不到 ico: $IcoPath" }

$master = New-Object System.Drawing.Bitmap -ArgumentList $MasterPng
if ($master.Width -ne 256 -or $master.Height -ne 256) {
    throw "母版必须是 256x256，当前是 $($master.Width)x$($master.Height)"
}

if ($Backup) {
    Copy-Item -LiteralPath $IcoPath -Destination ($IcoPath + '.bak') -Force
}

$icoBytes = [IO.File]::ReadAllBytes($IcoPath)
$entries = Get-IcoEntries -Bytes $icoBytes
Write-Host ("原 ico: {0} 条 — {1}" -f $entries.Count, (($entries | ForEach-Object { "$($_.Width)" }) -join '/'))

$payloads = New-Object "System.Collections.Generic.List[byte[]]"
foreach ($e in $entries) {
    if ($e.Width -eq 32 -or $e.Width -eq 16) {
        $bmp = New-SmallBitmap -Master $master -Target $e.Width
        $payload = ConvertTo-DibEntry -Bitmap $bmp
        Write-Host ("  重建 {0}x{1}: {2} B" -f $e.Width, $e.Height, $payload.Length)
        $bmp.Dispose()
    } else {
        $payload = New-Object byte[] $e.Length
        [Array]::Copy($icoBytes, $e.Offset, $payload, 0, $e.Length)
    }
    $payloads.Add($payload)
}
$master.Dispose()

# 重新拼 ico
$out = New-Object System.Collections.Generic.List[byte]

# ICONDIR: reserved=0, type=1, count
$dir = New-Object byte[] 6
$dir[2] = 1
$dir[4] = [byte]$entries.Count
$out.AddRange($dir)

$offset = 6 + 16 * $entries.Count
for ($i = 0; $i -lt $entries.Count; $i++) {
    $e = $entries[$i]
    $payload = $payloads[$i]

    $dim = [byte]0
    if ($e.Width -lt 256) { $dim = [byte]$e.Width }

    # ICONDIRENTRY: w, h, colors=0, reserved=0, planes=1, bpp=32, bytes, offset
    $ent = New-Object byte[] 16
    $ent[0] = $dim
    $ent[1] = $dim
    [BitConverter]::GetBytes([int16]1).CopyTo($ent, 4)
    [BitConverter]::GetBytes([int16]32).CopyTo($ent, 6)
    [BitConverter]::GetBytes([uint32]$payload.Length).CopyTo($ent, 8)
    [BitConverter]::GetBytes([uint32]$offset).CopyTo($ent, 12)
    $out.AddRange($ent)

    $offset += $payload.Length
}
foreach ($payload in $payloads) { $out.AddRange($payload) }

[IO.File]::WriteAllBytes($IcoPath, $out.ToArray())
Write-Host ("已写出: {0} ({1} B)" -f $IcoPath, $out.Count) -ForegroundColor Green
