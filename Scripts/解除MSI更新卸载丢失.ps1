#Requires -RunAsAdministrator
$ErrorActionPreference = 'Continue'

function ConvertFrom-PackedGuid ([string]$p) {
    if ($p.Length -ne 32) { return $null }
    $g1 = -join $p[7..0]
    $g2 = -join $p[11..8]
    $g3 = -join $p[15..12]
    $g4 = -join @($p[17], $p[16], $p[19], $p[18])
    $g5 = -join @(for ($i = 20; $i -lt 32; $i += 2) { $p[$i + 1]; $p[$i] })
    return ('{' + $g1 + '-' + $g2 + '-' + $g3 + '-' + $g4 + '-' + $g5 + '}').ToUpper()
}

function Get-BrokenMsiItems {
    $list = @()
    $userDataRoot = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Installer\UserData'
    foreach ($sidKey in (Get-ChildItem $userDataRoot -ErrorAction SilentlyContinue)) {
        $prodRoot = Join-Path $sidKey.PSPath 'Products'
        if (-not (Test-Path $prodRoot)) { continue }
        foreach ($pKey in (Get-ChildItem $prodRoot -ErrorAction SilentlyContinue)) {
            $ip = Get-ItemProperty (Join-Path $pKey.PSPath 'InstallProperties') -ErrorAction SilentlyContinue
            if ($ip -and $ip.LocalPackage -and -not (Test-Path $ip.LocalPackage)) {
                $packed = $pKey.PSChildName
                $list += [PSCustomObject]@{
                    软件名称       = [string]$ip.DisplayName
                    版本号         = [string]$ip.DisplayVersion
                    发布者         = [string]$ip.Publisher
                    丢失缓存包     = [string]$ip.LocalPackage
                    PackedGuid     = $packed
                    ProductCode    = (ConvertFrom-PackedGuid $packed)
                    Sid            = $sidKey.PSChildName
                }
            }
        }
    }
    return ($list | Sort-Object 软件名称, 版本号)
}

function Remove-PackedValueFromSubkeys ([string]$RegSubPath, [string]$ValueName) {
    $root = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($RegSubPath, $false)
    if (-not $root) { return }
    try {
        foreach ($subName in $root.GetSubKeyNames()) {
            $sub = $root.OpenSubKey($subName, $false)
            if (-not $sub) { continue }
            $hasVal = $null -ne $sub.GetValue($ValueName, $null)
            $sub.Close()
            if ($hasVal) {
                $wSub = $root.OpenSubKey($subName, $true)
                if ($wSub) {
                    $wSub.DeleteValue($ValueName, $false)
                    $wSub.Close()
                }
            }
        }
    } finally {
        $root.Close()
    }
}

try {
    Write-Host "正在扫描本机丢失 C:\Windows\Installer\*.msi 缓存包的软件..." -ForegroundColor Cyan
    $broken = @(Get-BrokenMsiItems)

    if ($broken.Count -eq 0) {
        Write-Host "未发现任何丢失 .msi 缓存包的损坏记录！" -ForegroundColor Green
        Pause
        exit 0
    }

    Write-Host ("共找到 {0} 条丢失 .msi 存根的记录。正在打开图形选择窗口..." -f $broken.Count) -ForegroundColor Yellow
    Write-Host "提示：本工具【只摘除卡死安装器的 MSI 注册表存根】，绝不删除软件本体文件与个人配置，摘除后即可直接运行新版安装包完成覆盖升级！" -ForegroundColor Green

    $selected = @($broken | Out-GridView -Title '勾选要解除更新/卸载锁死的软件（顶部可搜索，按住 Ctrl/Shift 可多选，点右下角“确定”执行）' -PassThru)

    if ($selected.Count -eq 0) {
        Write-Host "`n未选择任何项目，已取消退出。"
        exit 0
    }

    Write-Host "`n即将解除以下 $($selected.Count) 条 MSI 锁死存根（保留软件本体文件与配置）：" -ForegroundColor Cyan
    $selected | ForEach-Object { Write-Host ("  - {0} ({1}) [{2}]" -f $_.软件名称, $_.版本号, $_.ProductCode) }
    $confirm = Read-Host "`n确认执行请输入 Y（其他键取消）"
    if ($confirm -notmatch '^[Yy]$') {
        Write-Host "已取消。"
        exit 0
    }

    $backupDir = Join-Path $PSScriptRoot 'msi-stub-backups'
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    $ts = Get-Date -Format 'yyyyMMdd-HHmmss'

    foreach ($item in $selected) {
        $p = $item.PackedGuid
        $u = $item.ProductCode
        $sid = $item.Sid
        Write-Host "`n正在处理: $($item.软件名称) ($($item.版本号))..." -ForegroundColor Yellow

        # 导出关键注册表备份
        $safeName = ($item.软件名称 -replace '[\\/:*?"<>| ]', '_')
        $bakFile = Join-Path $backupDir "$ts-$safeName-$p.reg"
        reg.exe export "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Installer\UserData\$sid\Products\$p" $bakFile /y 2>$null | Out-Null

        # 1. 移除 UserData Products / Classes Products / Features
        foreach ($keyPath in @(
            "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Installer\UserData\$sid\Products\$p",
            "HKLM:\SOFTWARE\Classes\Installer\Products\$p",
            "HKLM:\SOFTWARE\Classes\Installer\Features\$p",
            "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$u",
            "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$u"
        )) {
            if (Test-Path $keyPath) {
                Remove-Item -Path $keyPath -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        # 2. 移除 UpgradeCodes 关联（防止新版安装时报 Error 1714 无法移除旧版本）
        Remove-PackedValueFromSubkeys -RegSubPath 'SOFTWARE\Classes\Installer\UpgradeCodes' -ValueName $p
        Remove-PackedValueFromSubkeys -RegSubPath 'SOFTWARE\Microsoft\Windows\CurrentVersion\Installer\UpgradeCodes' -ValueName $p

        # 3. 清理 Components 客户端引用
        Remove-PackedValueFromSubkeys -RegSubPath "SOFTWARE\Microsoft\Windows\CurrentVersion\Installer\UserData\$sid\Components" -ValueName $p

        Write-Host "  -> 已解除 MSI 存根锁死！（备份已存至 msi-stub-backups）" -ForegroundColor Green
    }

    Write-Host "`n全部完成！现在你可以直接运行新版安装包覆盖升级（或用常规方式清理目录）了。" -ForegroundColor Green
    Pause
} catch {
    Write-Host "`n执行出错：$($_.Exception.Message)" -ForegroundColor Red
    Pause
    exit 1
}
