#Requires -RunAsAdministrator
param(
    [string]$ServiceName = "ChapYarPrintServer",
    [int]$Port = 5150
)

Write-Host "=== حذف سرویس ویندوز چاپ‌یار ===" -ForegroundColor Yellow

$existing = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
if ($existing) {
    if ($existing.Status -ne "Stopped") {
        Write-Host "در حال توقف سرویس..."
        Stop-Service -Name $ServiceName -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
    }
    sc.exe delete $ServiceName | Out-Null
    Write-Host "سرویس $ServiceName با موفقیت حذف شد." -ForegroundColor Green
} else {
    Write-Host "سرویس $ServiceName نصب نیست." -ForegroundColor Gray
}

$ruleName = "ChapYar Print Server (TCP $Port)"
$rule = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
if ($rule) {
    Remove-NetFirewallRule -DisplayName $ruleName
    Write-Host "قانون فایروال پورت $Port حذف شد." -ForegroundColor Green
}
