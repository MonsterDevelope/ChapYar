#Requires -RunAsAdministrator
param(
    [string]$ServiceName = "ChapYarPrintServer",
    [string]$DisplayName = "چاپ‌یار - سرور پرینتر تحت شبکه",
    [int]$Port = 5150
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$exePath = Join-Path $scriptDir "ChapYar.exe"

if (-not (Test-Path $exePath)) {
    Write-Error "فایل ChapYar.exe در کنار این اسکریپت یافت نشد: $exePath"
    exit 1
}

Write-Host "=== نصب سرویس ویندوز $DisplayName ===" -ForegroundColor Cyan

# Stop and remove existing service if present
$existing = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
if ($existing) {
    Write-Host "سرویس قبلی یافت شد؛ در حال توقف و حذف..." -ForegroundColor Yellow
    if ($existing.Status -ne "Stopped") {
        Stop-Service -Name $ServiceName -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
    }
    sc.exe delete $ServiceName | Out-Null
    Start-Sleep -Seconds 2
}

# Create Windows Service
$binPath = "`"$exePath`" --urls `"http://0.0.0.0:$Port`""
Write-Host "در حال ایجاد سرویس ($ServiceName)..." -ForegroundColor Green
sc.exe create $ServiceName binPath= $binPath start= auto DisplayName= $DisplayName | Out-Null
sc.exe description $ServiceName "سرور پرینتر تحت شبکه و وب‌اپلیکیشن چاپ‌یار (پورت $Port)" | Out-Null
sc.exe failure $ServiceName reset= 86400 actions= restart/5000/restart/10000/restart/30000 | Out-Null

# Open Windows Firewall port
$ruleName = "ChapYar Print Server (TCP $Port)"
if (-not (Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue)) {
    Write-Host "در حال باز کردن پورت $Port در فایروال ویندوز..." -ForegroundColor Green
    New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Protocol TCP -LocalPort $Port -Action Allow | Out-Null
}

# Start Service
Write-Host "در حال اجرای سرویس..." -ForegroundColor Green
Start-Service -Name $ServiceName
Start-Sleep -Seconds 3

$svc = Get-Service -Name $ServiceName
if ($svc.Status -eq "Running") {
    Write-Host ""
    Write-Host "سرویس چاپ‌یار با موفقیت نصب و اجرا شد!" -ForegroundColor Green
    $ips = Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' }
    Write-Host "آدرس‌های دسترسی:" -ForegroundColor Cyan
    Write-Host "  - http://localhost:$Port"
    foreach ($ip in $ips) {
        Write-Host "  - http://$($ip.IPAddress):$Port ($($ip.InterfaceAlias))"
    }
} else {
    Write-Warning "سرویس نصب شد اما وضعیت فعلی آن: $($svc.Status). Event Viewer را بررسی کنید."
}
