#Requires -RunAsAdministrator
$ErrorActionPreference = 'Continue'
$backupDir = $PSScriptRoot

Write-Host "1. 恢复 TCP/IP 注册表项与全局参数..." -ForegroundColor Cyan
$tcpPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters'
Set-ItemProperty -Path $tcpPath -Name 'EnablePMTUBHDetect' -Value 1 -Type DWord
Set-ItemProperty -Path $tcpPath -Name 'GlobalMaxTcpWindowSize' -Value 32767 -Type DWord
Set-ItemProperty -Path $tcpPath -Name 'MaxUserPort' -Value 15000 -Type DWord
Remove-ItemProperty -Path $tcpPath -Name 'TcpTimedWaitDelay' -ErrorAction SilentlyContinue
netsh int tcp set global maxsynretransmissions=4 | Out-Null

Write-Host "2. 恢复全局 NDIS PacketCoalescingFilter..." -ForegroundColor Cyan
Set-NetOffloadGlobalSetting -PacketCoalescingFilter Enabled

Write-Host "3. 恢复 Realtek 有线网卡高级属性..." -ForegroundColor Cyan
Set-NetAdapterAdvancedProperty -Name '以太网' -RegistryKeyword 'PowerSavingMode' -RegistryValue '1' -NoRestart
Set-NetAdapterAdvancedProperty -Name '以太网' -RegistryKeyword 'GigaLite' -RegistryValue '1'

Write-Host "4. 恢复 Intel AX200 WLAN 高级属性..." -ForegroundColor Cyan
Set-NetAdapterAdvancedProperty -Name 'WLAN' -RegistryKeyword 'MIMOPowerSaveMode' -RegistryValue '0' -NoRestart
Set-NetAdapterAdvancedProperty -Name 'WLAN' -RegistryKeyword '*PacketCoalescing' -RegistryValue '1' -NoRestart
Set-NetAdapterAdvancedProperty -Name 'WLAN' -RegistryKeyword 'RoamAggressiveness' -RegistryValue '2'

Write-Host "5. 恢复 WLAN / 以太网 DHCP DNS 与 DoH 默认配置..." -ForegroundColor Cyan
foreach ($a in @('WLAN', '以太网')) {
    Set-DnsClientServerAddress -InterfaceAlias $a -ResetServerAddresses -ErrorAction SilentlyContinue
}
foreach ($builtinIp in @('1.1.1.1', '1.0.0.1', '2606:4700:4700::1111', '2606:4700:4700::1001', '9.9.9.9', '2620:fe::fe')) {
    Set-DnsClientDohServerAddress -ServerAddress $builtinIp -AutoUpgrade $false -AllowFallbackToUdp $false -ErrorAction SilentlyContinue
}
foreach ($customIp in @('223.5.5.5', '2400:3200::1', '2400:3200:baba::1', '1.12.12.12', '120.53.53.53', '119.29.29.29', '185.222.222.222', '2a09::')) {
    Remove-DnsClientDohServerAddress -ServerAddress $customIp -ErrorAction SilentlyContinue
}
Remove-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters' -Name 'EnableAutoDoh' -ErrorAction SilentlyContinue

Write-Host "6. 恢复 hosts 文件..." -ForegroundColor Cyan
if (Test-Path "$backupDir\hosts.backup") {
    Copy-Item "$backupDir\hosts.backup" "$env:SystemRoot\System32\drivers\etc\hosts" -Force
}

Clear-DnsClientCache
Write-Host "`n已恢复至优化前状态（TCP/IP 注册表项需重启后完全生效；已删除的残余虚拟网卡不自动重装）。" -ForegroundColor Green
Pause