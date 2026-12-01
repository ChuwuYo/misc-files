#Requires -RunAsAdministrator
$ErrorActionPreference = 'Continue'
$adapters = @('WLAN', '以太网')

function Ensure-DohServer ([string]$IP, [string]$Template) {
    if (Get-DnsClientDohServerAddress -ServerAddress $IP -ErrorAction SilentlyContinue) {
        Set-DnsClientDohServerAddress -ServerAddress $IP -DohTemplate $Template -AutoUpgrade $true -AllowFallbackToUdp $true -ErrorAction SilentlyContinue
    } else {
        Add-DnsClientDohServerAddress -ServerAddress $IP -DohTemplate $Template -AutoUpgrade $true -AllowFallbackToUdp $true -ErrorAction SilentlyContinue
    }
}

function Apply-StaticDns ([string[]]$IPv4, [string[]]$IPv6, [hashtable]$DohMap = @{}) {
    if ($DohMap.Count -gt 0) {
        Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters' -Name 'EnableAutoDoh' -Value 2 -Type DWord -ErrorAction SilentlyContinue
        foreach ($kv in $DohMap.GetEnumerator()) {
            Ensure-DohServer -IP $kv.Key -Template $kv.Value
        }
    }
    foreach ($a in $adapters) {
        Set-DnsClientServerAddress -InterfaceAlias $a -ResetServerAddresses -ErrorAction SilentlyContinue
        if ($IPv4.Count -gt 0) {
            Set-DnsClientServerAddress -InterfaceAlias $a -ServerAddresses $IPv4 -ErrorAction SilentlyContinue
        }
        if ($IPv6.Count -gt 0) {
            Set-DnsClientServerAddress -InterfaceAlias $a -ServerAddresses $IPv6 -ErrorAction SilentlyContinue
        }
    }
}

function Show-CurrentDns {
    Write-Host "`n=== 当前网卡 DNS 配置 ===" -ForegroundColor Yellow
    foreach ($a in $adapters) {
        $v4List = (Get-DnsClientServerAddress -InterfaceAlias $a -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses
        $v6List = (Get-DnsClientServerAddress -InterfaceAlias $a -AddressFamily IPv6 -ErrorAction SilentlyContinue).ServerAddresses
        $v4 = $v4List -join ', '
        $v6 = $v6List -join ', '
        $dohTag = ''
        if ($v4List -and $v4List.Count -gt 0) {
            $doh = Get-DnsClientDohServerAddress -ServerAddress $v4List[0] -ErrorAction SilentlyContinue
            $dohTag = if ($doh -and $doh.AutoUpgrade) { ' [原生DoH加密]' } else { ' [纯明文UDP]' }
        }
        Write-Host "$a -> IPv4: $(if ($v4) { $v4 + $dohTag } else { '自动(DHCP)' }) | IPv6: $(if ($v6) { $v6 } else { '自动(DHCP/RA)' })"
    }
}

Show-CurrentDns
Write-Host "`n请选择 DNS 模式（同时应用于 WLAN 和 以太网）：" -ForegroundColor Cyan
Write-Host "  [1] 自动获取 DHCP（酒店/高铁网页认证Wi-Fi、挂Clash/TUN代理时、纯国服下载）"
Write-Host "  [2] 海外主力 DoH：Cloudflare 1.1.1.1 + 1.0.0.1（海外日常推荐）"
Write-Host "  [3] 国内主力 DoH：阿里 223.5.5.5 + 腾讯 1.12.12.12（回苏州直连首选，防运营商劫持）"
Write-Host "  [4] 非大厂纯净 DoH：DNS.SB 185.222.222.222 + Quad9 9.9.9.9（零日志无过滤，国内直连可能偏慢）"
Write-Host "  [5] 国内纯明文低延迟：阿里 223.6.6.6 + 腾讯 119.29.29.29（不走DoH握手，测速/游戏备选）"
Write-Host "  [0] 退出"

$choice = Read-Host "`n请输入选项编号"
switch ($choice) {
    '1' {
        foreach ($a in $adapters) {
            Set-DnsClientServerAddress -InterfaceAlias $a -ResetServerAddresses -ErrorAction SilentlyContinue
        }
        Write-Host "已切换为【自动获取 DHCP DNS】。" -ForegroundColor Green
    }
    '2' {
        Apply-StaticDns -IPv4 @('1.1.1.1', '1.0.0.1') -IPv6 @('2606:4700:4700::1111', '2606:4700:4700::1001') -DohMap @{
            '1.1.1.1'              = 'https://cloudflare-dns.com/dns-query'
            '1.0.0.1'              = 'https://cloudflare-dns.com/dns-query'
            '2606:4700:4700::1111' = 'https://cloudflare-dns.com/dns-query'
            '2606:4700:4700::1001' = 'https://cloudflare-dns.com/dns-query'
        }
        Write-Host "已切换为【海外 Cloudflare 1.1.1.1 + 1.0.0.1 原生 DoH】。" -ForegroundColor Green
    }
    '3' {
        Apply-StaticDns -IPv4 @('223.5.5.5', '1.12.12.12') -IPv6 @('2400:3200::1', '2400:3200:baba::1') -DohMap @{
            '223.5.5.5'         = 'https://dns.alidns.com/dns-query'
            '1.12.12.12'        = 'https://doh.pub/dns-query'
            '2400:3200::1'      = 'https://dns.alidns.com/dns-query'
            '2400:3200:baba::1' = 'https://dns.alidns.com/dns-query'
        }
        Write-Host "已切换为【国内 阿里 223.5.5.5 + 腾讯 1.12.12.12 原生 DoH】。" -ForegroundColor Green
    }
    '4' {
        Apply-StaticDns -IPv4 @('185.222.222.222', '9.9.9.9') -IPv6 @('2a09::', '2620:fe::fe') -DohMap @{
            '185.222.222.222' = 'https://doh.sb/dns-query'
            '9.9.9.9'         = 'https://dns.quad9.net/dns-query'
            '2a09::'          = 'https://doh.sb/dns-query'
            '2620:fe::fe'     = 'https://dns.quad9.net/dns-query'
        }
        Write-Host "已切换为【非大厂纯净 DNS.SB + Quad9 原生 DoH】。" -ForegroundColor Green
    }
    '5' {
        Apply-StaticDns -IPv4 @('223.6.6.6', '119.29.29.29') -IPv6 @('2402:4e00::')
        Write-Host "已切换为【国内纯明文 阿里 223.6.6.6 + 腾讯 119.29.29.29】。" -ForegroundColor Green
    }
    default {
        Write-Host "未作修改，已退出。"
        exit 0
    }
}

Clear-DnsClientCache
Show-CurrentDns
Write-Host ""
Pause