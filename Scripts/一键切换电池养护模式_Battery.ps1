param(
    [ValidateSet('Conservation', 'Normal', 'RapidCharge')]
    [string]$Mode
)

$ErrorActionPreference = 'Stop'

if ($PSVersionTable.PSEdition -ne 'Core') {
    $pwsh = 'C:\Program Files\PowerShell\7\pwsh.exe'
    if (-not (Test-Path -LiteralPath $pwsh)) {
        Write-Host "未找到 PowerShell 7：$pwsh" -ForegroundColor Red
        Read-Host "按回车键关闭窗口" | Out-Null
        exit 1
    }
    $passArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath)
    if ($Mode) { $passArgs += @('-Mode', $Mode) }
    & $pwsh @passArgs
    exit $LASTEXITCODE
}

$labels = @{
    Conservation = '养护模式（日常插电锁 55%~60%，防鼓包延寿）'
    Normal       = '普通模式（可充至 100%）'
    RapidCharge  = '快速充电（急出门快充 100%）'
}

try {
    $dll = Join-Path $env:LOCALAPPDATA 'Programs\LenovoLegionToolkit\LenovoLegionToolkit.Lib.dll'
    if (-not (Test-Path -LiteralPath $dll)) {
        throw "未找到 LenovoLegionToolkit.Lib.dll：$dll"
    }
    Add-Type -Path $dll
    $bf = New-Object LenovoLegionToolkit.Lib.Features.BatteryFeature

    $curState = [string]($bf.GetStateAsync().GetAwaiter().GetResult())
    $batt = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
    $pct = if ($batt) { "$($batt.EstimatedChargeRemaining)%" } else { '未知' }

    Write-Host "==============================================" -ForegroundColor DarkCyan
    Write-Host "  拯救者电池模式一键切换（R9000P）" -ForegroundColor Cyan
    Write-Host "==============================================" -ForegroundColor DarkCyan
    Write-Host ("当前电量：{0}" -f $pct) -ForegroundColor White
    Write-Host ("当前模式：{0}  [{1}]" -f $labels[$curState], $curState) -ForegroundColor Yellow

    $target = $Mode
    if (-not $target) {
        Write-Host ""
        Write-Host "  [1] 开启养护模式（推荐，日常插电锁 55%~60%）" -ForegroundColor Green
        Write-Host "  [2] 切换普通模式（出门前充到 100%）" -ForegroundColor White
        Write-Host "  [3] 切换快充模式（急出门快充 100%）" -ForegroundColor White
        Write-Host "  [0] 保持现状退出" -ForegroundColor DarkGray
        Write-Host ""
        $choice = Read-Host "请输入数字 (0-3)"
        switch ($choice.Trim()) {
            '1' { $target = 'Conservation' }
            '2' { $target = 'Normal' }
            '3' { $target = 'RapidCharge' }
            '0' { Write-Host "保持现状，已退出。"; exit 0 }
            default { Write-Host "无效输入，已取消。" -ForegroundColor Red; Read-Host "按回车键退出"; exit 1 }
        }
    }

    $bf.SetStateAsync([LenovoLegionToolkit.Lib.BatteryState]::$target).GetAwaiter().GetResult() | Out-Null
    $afterState = [string]($bf.GetStateAsync().GetAwaiter().GetResult())
    if ($afterState -ne $target) {
        throw "切换校验失败：期望 $target，实际读取为 $afterState"
    }

    Write-Host ""
    Write-Host ("已切换为：{0}  [{1}]" -f $labels[$afterState], $afterState) -ForegroundColor Green
    if ($afterState -eq 'Conservation') {
        Write-Host "提示：养护模式保存在主板 EC 中，重启后依然有效；插电满电时会自动停止继续充电。" -ForegroundColor DarkGray
    }
    if (-not $Mode) {
        Write-Host ""
        Read-Host "按回车键关闭窗口" | Out-Null
    }
} catch {
    Write-Host "`n执行出错：$($_.Exception.Message)" -ForegroundColor Red
    if (-not $Mode) {
        Read-Host "按回车键关闭窗口" | Out-Null
    }
    exit 1
}
